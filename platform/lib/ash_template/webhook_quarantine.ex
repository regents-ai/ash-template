defmodule AshTemplate.WebhookQuarantine do
  @moduledoc """
  Two durable inbound-webhook safeguards built on PostgreSQL and Oban with zero
  extra dependencies (see `skills/elixir-stack/references/oban.md`, "Inbound
  webhook quarantine and dead-letter replay"):

  1. **Signature-failure quarantine (`quarantine/4`, `replay_quarantine/3`, `prune/1`):**
     When a provider's webhook signing secret rotates before the site's config
     updates, failed deliveries are captured verbatim (`raw_body`,
     `signature_header`, `received_at`) instead of silently vanishing after a
     `400`. Storage is strictly bounded (`max_bytes`, `max_pending` per source,
     SHA-256 deduplication, and 14-day pruning), and neither raw payloads nor
     signature headers are logged. Replay re-verifies each row against the new
     secret using its original `received_at` for the freshness window and hands
     verified payloads to the caller's idempotent recorder in the same
     transaction that stamps `replayed_at`.

  2. **Explicit dead-letter replay (`replay_dead_letters/2`):**
     Retries `discarded` (and optionally `cancelled`) Oban jobs scoped strictly
     to a named webhook worker via `Oban.retry_all_jobs/2`, with `dry_run: true`,
     `limit:`, and `since:` support.
  """

  import Ecto.Query

  @max_body_bytes 65_536
  @max_header_bytes 1_024
  @max_pending 500
  @default_limit 100
  @max_limit 1_000
  @prune_days 14

  @type quarantine_outcome :: :stored | :duplicate | :cap_reached | :ignored

  @doc """
  Stores a signature-failed inbound webhook payload when it carries a bounded
  body and a plausible signature header, and pending rows for `source` are below
  `max_pending`. Rescues transient database errors so the endpoint's HTTP 400
  response is never turned into a 500.

  Options:
  - `:repo` — Ecto repo module (default `AshTemplate.Repo`)
  - `:prefix` — PostgreSQL schema prefix (default `repo.default_prefix()`)
  - `:reason` — short failure tag (default `"signature_invalid"`)
  - `:max_bytes` — maximum raw body size to retain (default `65_536`)
  - `:max_pending` — pending row cap per source (default `500`)
  - `:well_formed?` — `fn header -> boolean` filter rejecting obvious scanner traffic
  """
  @spec quarantine(String.t(), binary() | nil, String.t() | [String.t()] | nil, keyword()) ::
          {:ok, quarantine_outcome()} | {:error, :unavailable}
  def quarantine(source, raw_body, signature_header, opts \\ [])

  def quarantine(source, raw_body, [signature_header], opts),
    do: quarantine(source, raw_body, signature_header, opts)

  def quarantine(source, raw_body, signature_header, opts)
      when is_binary(source) and is_binary(raw_body) and is_binary(signature_header) do
    max_bytes = Keyword.get(opts, :max_bytes, @max_body_bytes)
    well_formed? = Keyword.get(opts, :well_formed?, &default_well_formed?/1)

    if byte_size(raw_body) in 1..max_bytes and
         byte_size(signature_header) in 1..@max_header_bytes and
         well_formed?.(signature_header) do
      store_quarantined(source, raw_body, signature_header, opts)
    else
      {:ok, :ignored}
    end
  end

  def quarantine(source, _raw_body, _signature_header, _opts) when is_binary(source),
    do: {:ok, :ignored}

  defp store_quarantined(source, raw_body, signature_header, opts) do
    repo = Keyword.get(opts, :repo, AshTemplate.Repo)
    prefix = resolve_prefix(repo, opts)
    reason = Keyword.get(opts, :reason, "signature_invalid")
    max_pending = Keyword.get(opts, :max_pending, @max_pending)
    digest = :crypto.hash(:sha256, signature_header <> "\n" <> raw_body)
    now = DateTime.utc_now()

    row = %{
      id: Ecto.UUID.bingenerate(),
      source: source,
      body_sha256: digest,
      signature_header: signature_header,
      raw_body: raw_body,
      reason: reason,
      received_at: now
    }

    case repo.transaction(fn ->
           insert_within_cap(repo, prefix, source, digest, row, max_pending)
         end) do
      {:ok, outcome} -> {:ok, outcome}
      {:error, _reason} -> {:error, :unavailable}
    end
  rescue
    DBConnection.ConnectionError -> {:error, :unavailable}
    Postgrex.Error -> {:error, :unavailable}
  end

  defp insert_within_cap(repo, prefix, source, digest, row, max_pending) do
    pending =
      repo.aggregate(
        from(q in "webhook_quarantine", where: q.source == ^source and is_nil(q.replayed_at)),
        :count,
        prefix: prefix
      )

    exists? =
      repo.exists?(
        from(q in "webhook_quarantine", where: q.source == ^source and q.body_sha256 == ^digest),
        prefix: prefix
      )

    cond do
      exists? -> :duplicate
      pending >= max_pending -> :cap_reached
      true -> insert_row(repo, prefix, row)
    end
  end

  defp insert_row(repo, prefix, row) do
    case repo.insert_all("webhook_quarantine", [row], on_conflict: :nothing, prefix: prefix) do
      {1, _rows} -> :stored
      {0, _rows} -> :duplicate
    end
  end

  @doc """
  Re-verifies pending quarantined rows for `source` by calling
  `verify_and_record.(raw_body, signature_header, received_at, dry_run?)`.

  The callback should:
  1. Re-verify `raw_body` against `signature_header` using `received_at` as the
     reference clock for the provider's replay-tolerance window.
  2. Return `:invalid` when verification still fails (row stays pending).
  3. When `dry_run?` is `true`, return `:ok` without mutating state.
  4. When `dry_run?` is `false`, record the event idempotently inside the open
     transaction and return `{:ok, :recorded | :repeat | :ignored}` or `:ok`.
  """
  @spec replay_quarantine(
          String.t(),
          (binary(), String.t(), DateTime.t(), boolean() ->
             :ok | {:ok, atom()} | :invalid | {:error, term()}),
          keyword()
        ) ::
          {:ok,
           %{
             checked: non_neg_integer(),
             replayed: non_neg_integer(),
             still_invalid: non_neg_integer(),
             failed: non_neg_integer(),
             dry_run: boolean()
           }}
  def replay_quarantine(source, verify_and_record, opts \\ [])
      when is_binary(source) and is_function(verify_and_record, 4) do
    repo = Keyword.get(opts, :repo, AshTemplate.Repo)
    prefix = resolve_prefix(repo, opts)
    limit = clamp_limit(Keyword.get(opts, :limit, @default_limit))
    dry_run = Keyword.get(opts, :dry_run, false)

    rows =
      repo.all(
        from(q in "webhook_quarantine",
          where: q.source == ^source and is_nil(q.replayed_at),
          order_by: [asc: q.received_at, asc: q.id],
          limit: ^limit,
          select: %{
            id: q.id,
            signature_header: q.signature_header,
            raw_body: q.raw_body,
            received_at: q.received_at
          }
        ),
        prefix: prefix
      )

    init = %{checked: 0, replayed: 0, still_invalid: 0, failed: 0, dry_run: dry_run}

    summary =
      Enum.reduce(rows, init, fn row, acc ->
        acc = inc(acc, :checked)
        replay_one(repo, prefix, row, verify_and_record, dry_run, acc)
      end)

    {:ok, summary}
  end

  defp replay_one(_repo, _prefix, row, verify_and_record, true, acc) do
    case verify_and_record.(row.raw_body, row.signature_header, row.received_at, true) do
      :ok -> inc(acc, :replayed)
      {:ok, _outcome} -> inc(acc, :replayed)
      :invalid -> inc(acc, :still_invalid)
      {:error, _reason} -> inc(acc, :failed)
    end
  end

  defp replay_one(repo, prefix, row, verify_and_record, false, acc) do
    case repo.transaction(fn -> run_replay_tx(repo, prefix, row, verify_and_record) end) do
      {:ok, :replayed} -> inc(acc, :replayed)
      {:ok, :already_replayed} -> acc
      {:ok, :still_invalid} -> inc(acc, :still_invalid)
      {:error, _reason} -> inc(acc, :failed)
    end
  end

  defp run_replay_tx(repo, prefix, row, verify_and_record) do
    case verify_and_record.(row.raw_body, row.signature_header, row.received_at, false) do
      :ok -> stamp_replayed(repo, prefix, row.id)
      {:ok, _outcome} -> stamp_replayed(repo, prefix, row.id)
      :invalid -> :still_invalid
      {:error, reason} -> repo.rollback(reason)
    end
  end

  defp stamp_replayed(repo, prefix, id) do
    {updated, _rows} =
      repo.update_all(
        from(q in "webhook_quarantine", where: q.id == ^id and is_nil(q.replayed_at)),
        [set: [replayed_at: DateTime.utc_now()]],
        prefix: prefix
      )

    if updated == 1, do: :replayed, else: :already_replayed
  end

  @doc """
  Retries dead-lettered Oban jobs (`discarded`, and optionally `cancelled` when
  `include_cancelled: true`) scoped strictly to `worker` (module or full string
  name), bounded by `limit`.
  """
  @spec replay_dead_letters(module() | String.t(), keyword()) ::
          {:ok, %{matched: non_neg_integer(), retried: non_neg_integer(), dry_run: boolean()}}
  def replay_dead_letters(worker, opts \\ []) do
    worker_name = normalize_worker(worker)
    repo = Keyword.get(opts, :repo, AshTemplate.Repo)
    prefix = resolve_prefix(repo, opts)
    oban_name = Keyword.get(opts, :oban, Oban)
    limit = clamp_limit(Keyword.get(opts, :limit, @default_limit))
    dry_run = Keyword.get(opts, :dry_run, false)

    states =
      if Keyword.get(opts, :include_cancelled, false),
        do: ["discarded", "cancelled"],
        else: ["discarded"]

    base =
      from j in Oban.Job,
        where: j.worker == ^worker_name and j.state in ^states,
        order_by: [asc: j.id],
        limit: ^limit,
        select: j.id

    query =
      case Keyword.get(opts, :since) do
        %DateTime{} = since ->
          where(
            base,
            [j],
            coalesce(j.discarded_at, coalesce(j.cancelled_at, j.inserted_at)) >= ^since
          )

        _none ->
          base
      end

    ids = repo.all(query, prefix: prefix)

    if dry_run or ids == [] do
      {:ok, %{matched: length(ids), retried: 0, dry_run: dry_run}}
    else
      {:ok, retried} = Oban.retry_all_jobs(oban_name, where(Oban.Job, [j], j.id in ^ids))
      {:ok, %{matched: length(ids), retried: retried, dry_run: false}}
    end
  end

  @doc "Deletes quarantined webhook rows older than `:days` (default 14)."
  @spec prune(keyword()) :: {non_neg_integer(), nil}
  def prune(opts \\ []) do
    repo = Keyword.get(opts, :repo, AshTemplate.Repo)
    prefix = resolve_prefix(repo, opts)
    days = Keyword.get(opts, :days, @prune_days)
    cutoff = DateTime.add(DateTime.utc_now(), -days, :day)

    repo.delete_all(
      from(q in "webhook_quarantine", where: q.received_at < ^cutoff),
      prefix: prefix
    )
  end

  defp default_well_formed?(header), do: String.trim(header) != ""

  defp normalize_worker(worker) when is_atom(worker), do: inspect(worker)
  defp normalize_worker(worker) when is_binary(worker) and worker != "", do: worker

  defp resolve_prefix(repo, opts) do
    case Keyword.fetch(opts, :prefix) do
      {:ok, prefix} ->
        prefix

      :error ->
        if function_exported?(repo, :default_prefix, 0), do: repo.default_prefix(), else: "public"
    end
  end

  defp clamp_limit(limit) when is_integer(limit) and limit > 0, do: min(limit, @max_limit)
  defp clamp_limit(_other), do: @default_limit

  defp inc(map, key), do: Map.update!(map, key, &(&1 + 1))
end
