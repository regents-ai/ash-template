defmodule Mix.Tasks.Webhooks.Replay do
  @shortdoc "Replays dead-lettered Oban jobs for a named webhook worker"

  @moduledoc """
  Retries discarded Oban jobs for a named webhook worker
  (`AshTemplate.WebhookQuarantine.replay_dead_letters/2`), bounded by `--limit`
  (default 100, max 1,000). Starts only the repo and an idle Oban instance
  (no queues or plugins).

      mix webhooks.replay --worker AshTemplate.Workers.StripeNotice --dry-run
      mix webhooks.replay --worker AshTemplate.Workers.StripeNotice --limit 200 --include-cancelled

  On a deployment, run `AshTemplate.Release.replay_webhook_dead_letters/2` via `eval`.
  """

  use Mix.Task

  @switches [
    worker: :string,
    limit: :integer,
    dry_run: :boolean,
    include_cancelled: :boolean
  ]

  @impl Mix.Task
  def run(args) do
    {parsed, rest, invalid} = OptionParser.parse(args, strict: @switches)
    worker = Keyword.get(parsed, :worker)

    if invalid != [] or rest != [] or not is_binary(worker) or String.trim(worker) == "" do
      Mix.raise(
        "Usage: mix webhooks.replay --worker ModuleName [--limit N] [--dry-run] [--include-cancelled]"
      )
    end

    Mix.Task.run("app.config")

    {:ok, {:ok, summary}, _started} =
      Ecto.Migrator.with_repo(AshTemplate.Repo, fn repo ->
        with_idle_oban(repo, fn ->
          AshTemplate.WebhookQuarantine.replay_dead_letters(
            worker,
            Keyword.put(parsed, :repo, repo)
          )
        end)
      end)

    Mix.shell().info(inspect(summary))
  end

  defp with_idle_oban(repo, fun) do
    {:ok, _started} = Application.ensure_all_started(:oban)

    case Oban.Registry.whereis(Oban) do
      pid when is_pid(pid) ->
        fun.()

      nil ->
        oban_opts =
          :ash_template
          |> Application.fetch_env!(Oban)
          |> Keyword.drop([:cron, :pruner, :lifeline])
          |> Keyword.merge(repo: repo, queues: false, plugins: false)

        {:ok, pid} = Oban.start_link(oban_opts)

        try do
          fun.()
        after
          Supervisor.stop(pid)
        end
    end
  end
end
