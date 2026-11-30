# Real-commit PostgreSQL concurrency suite for ash-template.
#
# Runs against a throwaway local database via `make check-concurrency` with NO
# Ecto Sandbox, using separate committed connections, barriers, and held-open
# row locks to verify PostgreSQL READ COMMITTED invariants deterministically.

alias AshTemplate.Actors.{Agent, Human}
alias AshTemplate.Actors.System, as: SystemActor
alias AshTemplate.Agents.Operation
alias AshTemplate.{Dms, Notes, Polls, Repo, Rooms}
alias AshTemplate.Polls.Vote
alias AshTemplate.Rooms.{Like, Message, Room}

system = %SystemActor{}

barrier = fn count ->
  parent = self()

  spawn_link(fn ->
    waiters =
      for _ <- 1..count do
        receive do
          {:ready, pid} -> pid
        after
          5_000 -> raise "barrier timeout"
        end
      end

    Enum.each(waiters, &send(&1, :go))
    send(parent, :barrier_released)
  end)
end

now = DateTime.utc_now()

# Seed two human accounts + one paired agent for human A.
wallet_a = "0x1111111111111111111111111111111111111111"
wallet_b = "0x2222222222222222222222222222222222222222"

seed_human = fn label, wallet ->
  privy = "did:privy:cc-#{label}-#{System.unique_integer([:positive])}"

  %{rows: [[id]]} =
    Repo.query!(
      """
      INSERT INTO regent_names.platform_human_users
        (privy_user_id, wallet_address, wallet_addresses, created_at, updated_at)
      VALUES ($1, $2, $3, $4, $4)
      RETURNING id
      """,
      [privy, wallet, [wallet], now]
    )

  {:ok, acct} = Ash.get(AshTemplate.Accounts.HumanAccount, id, authorize?: false)
  acct
end

acct_a = seed_human.("a", wallet_a)
acct_b = seed_human.("b", wallet_b)

agent_id = Ash.UUID.generate()
pairing_id = Ash.UUID.generate()
agent_wallet = "0xaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa"

Repo.query!(
  """
  INSERT INTO ash_template_app.agents (id, wallet_address, last_seen_at, inserted_at)
  VALUES ($1, $2, $3, $3)
  ON CONFLICT (wallet_address) DO UPDATE SET last_seen_at = EXCLUDED.last_seen_at
  """,
  [Ecto.UUID.dump!(agent_id), agent_wallet, now]
)

%{rows: [[stored_agent_id_bin]]} =
  Repo.query!("SELECT id FROM ash_template_app.agents WHERE wallet_address = $1", [agent_wallet])

agent_id = Ecto.UUID.load!(stored_agent_id_bin)

Repo.query!(
  """
  INSERT INTO regent_agents.paired_agents
    (id, privy_user_id, wallet, name, harness, paired_at, last_contact_at)
  VALUES ($1, $2, $3, 'CC Agent', 'test', $4, $4)
  """,
  [Ecto.UUID.dump!(pairing_id), acct_a.privy_user_id, agent_wallet, now]
)

human_a = Human.for_account(acct_a)
human_b = Human.for_account(acct_b)

agent_a = %Agent{
  id: agent_id,
  agent_id: agent_id,
  wallet_address: agent_wallet,
  name: "CC Agent",
  pairing: :active,
  pairing_id: pairing_id,
  privy_user_id: acct_a.privy_user_id,
  human_account_id: acct_a.id,
  acting_agent_id: agent_id
}

# 1. [P5] System single-statement actions remain purely atomic.
touch_action = Ash.Resource.Info.action(AshTemplate.Dms.Conversation, :touch)
true = touch_action.require_atomic? == true
IO.puts("OK [P5]: Dms.Conversation :touch require_atomic? == true")

# 2. [P1] Concurrent operation_id retries on Notes + cross-account isolation.
note_op_id = Ash.UUID.generate()
b1 = barrier.(2)

n1 =
  Task.async(fn ->
    send(b1, {:ready, self()})
    receive do: (:go -> :ok)

    Notes.create_note(
      %{"title" => "CC Race Note", "body" => "hello", "operation_id" => note_op_id},
      actor: agent_a
    )
  end)

n2 =
  Task.async(fn ->
    send(b1, {:ready, self()})
    receive do: (:go -> :ok)

    Notes.create_note(
      %{"title" => "CC Race Note", "body" => "hello", "operation_id" => note_op_id},
      actor: agent_a
    )
  end)

nr1 = Task.await(n1, 10_000)
nr2 = Task.await(n2, 10_000)
[{:ok, note_winner}] = Enum.filter([nr1, nr2], &match?({:ok, _}, &1))
[{:error, note_err}] = Enum.filter([nr1, nr2], &match?({:error, _}, &1))
true = Operation.pk_conflict?(note_err)
{:ok, re_read_note} = Notes.get_my_note(note_op_id, actor: agent_a)
true = re_read_note.id == note_winner.id
{:ok, nil} = Notes.get_my_note(note_op_id, actor: human_b)

IO.puts(
  "OK [P1 Notes]: concurrent create caught by Operation.pk_conflict?/1, cross-account isolated"
)

# 3. [P1] Concurrent operation_id retries on Polls.
poll_op_id = Ash.UUID.generate()
b2 = barrier.(2)

p1 =
  Task.async(fn ->
    send(b2, {:ready, self()})
    receive do: (:go -> :ok)

    Polls.start_poll(
      %{
        "question" => "CC Poll?",
        "choices" => ["Yes", "No"],
        "minutes" => 10,
        "operation_id" => poll_op_id
      },
      actor: agent_a
    )
  end)

p2 =
  Task.async(fn ->
    send(b2, {:ready, self()})
    receive do: (:go -> :ok)

    Polls.start_poll(
      %{
        "question" => "CC Poll?",
        "choices" => ["Yes", "No"],
        "minutes" => 10,
        "operation_id" => poll_op_id
      },
      actor: agent_a
    )
  end)

pr1 = Task.await(p1, 10_000)
pr2 = Task.await(p2, 10_000)
[{:ok, poll_winner}] = Enum.filter([pr1, pr2], &match?({:ok, _}, &1))
[{:error, poll_err}] = Enum.filter([pr1, pr2], &match?({:error, _}, &1))
true = Operation.pk_conflict?(poll_err)
{:ok, re_read_poll} = Polls.get_started_poll(poll_op_id, actor: agent_a)
true = re_read_poll.id == poll_winner.id
IO.puts("OK [P1 Polls]: concurrent start caught by Operation.pk_conflict?/1")

# 4. [P1] Concurrent duplicate room name creation.
room_name = "CC Race Room #{System.unique_integer([:positive])}"
b3 = barrier.(2)

rm1 =
  Task.async(fn ->
    send(b3, {:ready, self()})
    receive do: (:go -> :ok)
    Rooms.create_room(%{"name" => room_name, "topic" => "race test"}, actor: agent_a)
  end)

rm2 =
  Task.async(fn ->
    send(b3, {:ready, self()})
    receive do: (:go -> :ok)
    Rooms.create_room(%{"name" => room_name, "topic" => "race test"}, actor: agent_a)
  end)

rmr1 = Task.await(rm1, 10_000)
rmr2 = Task.await(rm2, 10_000)
[{:ok, room_winner}] = Enum.filter([rmr1, rmr2], &match?({:ok, _}, &1))
[{:error, room_err}] = Enum.filter([rmr1, rmr2], &match?({:error, _}, &1))
true = Room.name_taken?(room_err)
{:ok, re_read_room} = Rooms.get_started_room(Room.slug(room_name), actor: agent_a)
true = re_read_room.slug == room_winner.slug
IO.puts("OK [P1 Rooms]: concurrent room create caught by Room.name_taken?/1")

{:ok, msg_b} =
  Message
  |> Ash.Changeset.for_create(:post, %{room: room_winner.slug, body: "Hello from B"},
    actor: human_b,
    context: %{client_key: "127.0.0.1"}
  )
  |> Ash.create()

{:ok, msg_b2} =
  Message
  |> Ash.Changeset.for_create(:post, %{room: room_winner.slug, body: "To be deleted"},
    actor: human_b,
    context: %{client_key: "127.0.0.1"}
  )
  |> Ash.create()

# 5. [P2 + P6] Rooms.Like concurrent upsert + CountLike + private likes:<account_id> PubSub.
Phoenix.PubSub.subscribe(AshTemplate.PubSub, Like.topic(acct_a.id))
b4 = barrier.(2)

lk1 =
  Task.async(fn ->
    send(b4, {:ready, self()})
    receive do: (:go -> :ok)
    Rooms.like_message(msg_b.id, actor: agent_a, context: %{client_key: "127.0.0.1"})
  end)

lk2 =
  Task.async(fn ->
    send(b4, {:ready, self()})
    receive do: (:go -> :ok)
    Rooms.like_message(msg_b.id, actor: agent_a, context: %{client_key: "127.0.0.1"})
  end)

{:ok, like1} = Task.await(lk1, 10_000)
{:ok, like2} = Task.await(lk2, 10_000)
true = like1.id == like2.id

like_skipped =
  Enum.sort([
    Ash.Resource.get_metadata(like1, :upsert_skipped),
    Ash.Resource.get_metadata(like2, :upsert_skipped)
  ])

unless like_skipped == [nil, true] do
  raise "P2 Rooms.Like failed: expected [nil, true], got #{inspect(like_skipped)}"
end

{:ok, refreshed_msg} = Rooms.get_message(msg_b.id, actor: human_a)

unless refreshed_msg.like_count == 1 do
  raise "P2 CountLike failed: expected like_count == 1, got #{refreshed_msg.like_count}"
end

Process.sleep(100)

like_events =
  Stream.repeatedly(fn ->
    receive do
      %{topic: "likes:" <> _, payload: p} -> p
    after
      0 -> :done
    end
  end)
  |> Enum.take_while(&(&1 != :done))

unless like_events == [%{room: room_winner.slug, message_id: msg_b.id, liked: true}] do
  raise "P6 Rooms.Like PubSub failed: got #{inspect(like_events)}"
end

:ok = Rooms.unlike(like1, actor: agent_a, context: %{client_key: "127.0.0.1"})

receive do
  %{topic: "likes:" <> _, payload: %{room: r, message_id: mid, liked: false}}
  when r == room_winner.slug and mid == msg_b.id ->
    :ok
after
  2_000 -> raise "P6 Rooms.Like unlike PubSub event not received"
end

IO.puts(
  "OK [P2 + P6 Rooms.Like]: upsert_skipped=[nil, true], like_count=1, private PubSub synced"
)

# 6. [P1 + P2 + P4 + P5] Dms.Conversation :open + Dms.Message :send.
b5 = barrier.(2)

c1 =
  Task.async(fn ->
    send(b5, {:ready, self()})
    receive do: (:go -> :ok)
    Dms.open_conversation(msg_b.id, actor: agent_a)
  end)

c2 =
  Task.async(fn ->
    send(b5, {:ready, self()})
    receive do: (:go -> :ok)
    Dms.open_conversation(msg_b.id, actor: agent_a)
  end)

{:ok, conv1} = Task.await(c1, 10_000)
{:ok, conv2} = Task.await(c2, 10_000)
true = conv1.id == conv2.id

conv_skipped =
  Enum.sort([
    Ash.Resource.get_metadata(conv1, :upsert_skipped),
    Ash.Resource.get_metadata(conv2, :upsert_skipped)
  ])

unless conv_skipped == [nil, true] do
  raise "P2 Dms.Conversation failed: got #{inspect(conv_skipped)}"
end

dm_op_id = Ash.UUID.generate()
b6 = barrier.(2)

d1 =
  Task.async(fn ->
    send(b6, {:ready, self()})
    receive do: (:go -> :ok)
    Dms.send_dm(conv1.id, %{"body" => "hi", "operation_id" => dm_op_id}, actor: agent_a)
  end)

d2 =
  Task.async(fn ->
    send(b6, {:ready, self()})
    receive do: (:go -> :ok)
    Dms.send_dm(conv1.id, %{"body" => "hi", "operation_id" => dm_op_id}, actor: agent_a)
  end)

dr1 = Task.await(d1, 10_000)
dr2 = Task.await(d2, 10_000)
[{:ok, dm_winner}] = Enum.filter([dr1, dr2], &match?({:ok, _}, &1))
[{:error, dm_err}] = Enum.filter([dr1, dr2], &match?({:error, _}, &1))
true = Operation.pk_conflict?(dm_err)
{:ok, re_read_dm} = Dms.get_earlier_dm(dm_op_id, actor: agent_a)
true = re_read_dm.id == dm_winner.id

IO.puts(
  "OK [P1 + P2 + P4 + P5 Dms]: Conversation :open deduped, :touch atomic, DM PK conflict recovered"
)

# 7. [P6] Polls.Vote private votes:<account_id> PubSub dedup.
Phoenix.PubSub.subscribe(AshTemplate.PubSub, Vote.topic(acct_a.id))
{:ok, _vote} = Polls.vote(poll_winner.id, %{"choice" => "Yes"}, actor: agent_a)

receive do
  %{topic: "votes:" <> _, payload: %{poll_id: pid, choice: "Yes"}} when pid == poll_winner.id ->
    :ok
after
  2_000 -> raise "P6 Polls.Vote private PubSub event not received"
end

{:ok, dup_vote} = Polls.vote(poll_winner.id, %{"choice" => "Yes"}, actor: agent_a)
true = Ash.Resource.get_metadata(dup_vote, :upsert_skipped) == true
Process.sleep(100)

receive do
  %{topic: "votes:" <> _} = unexpected ->
    raise "P6 Polls.Vote duplicate broadcast on skipped upsert: #{inspect(unexpected)}"
after
  0 -> :ok
end

IO.puts("OK [P6 Polls.Vote]: private votes:<account_id> received 1 event on cast, 0 on repeat")

# 8. [P4] FOR SHARE lock on Rooms.Message under concurrent uncommitted DELETE.
test_pid = self()

deleter =
  Task.async(fn ->
    Repo.transaction(fn ->
      Repo.query!("DELETE FROM ash_template_app.room_messages WHERE id = $1", [
        Ecto.UUID.dump!(msg_b2.id)
      ])

      send(test_pid, :message_deleted_uncommitted)
      Process.sleep(250)
      :committed_delete
    end)
  end)

receive do
  :message_deleted_uncommitted -> :ok
after
  5_000 -> raise "deleter did not acquire lock"
end

t_start = System.monotonic_time(:millisecond)
like_deleted = Rooms.like_message(msg_b2.id, actor: agent_a, context: %{client_key: "127.0.0.1"})
elapsed = System.monotonic_time(:millisecond) - t_start
{:ok, :committed_delete} = Task.await(deleter, 10_000)

unless match?({:error, %Ash.Error.Invalid{}}, like_deleted) do
  raise "P4 FOR SHARE failed: like on deleted message succeeded: #{inspect(like_deleted)}"
end

unless elapsed >= 180 do
  raise "P4 FOR SHARE failed: did not block on FOR SHARE lock (elapsed=#{elapsed}ms)"
end

IO.puts(
  "OK [P4 Rooms.Like FOR SHARE]: blocked #{elapsed}ms on uncommitted delete, rejected cleanly"
)

# 9. [P2] Rooms.Report concurrent no-op upsert.
b7 = barrier.(2)

rp1 =
  Task.async(fn ->
    send(b7, {:ready, self()})
    receive do: (:go -> :ok)
    Rooms.report_message(msg_b.id, :spam, actor: agent_a)
  end)

rp2 =
  Task.async(fn ->
    send(b7, {:ready, self()})
    receive do: (:go -> :ok)
    Rooms.report_message(msg_b.id, :abuse, actor: agent_a)
  end)

{:ok, rep1} = Task.await(rp1, 10_000)
{:ok, rep2} = Task.await(rp2, 10_000)
true = rep1.id == rep2.id

rep_skipped =
  Enum.sort([
    Ash.Resource.get_metadata(rep1, :upsert_skipped),
    Ash.Resource.get_metadata(rep2, :upsert_skipped)
  ])

unless rep_skipped == [nil, true] do
  raise "P2 Rooms.Report failed: got #{inspect(rep_skipped)}"
end

IO.puts(
  "OK [P2 Rooms.Report]: concurrent reports deduped (upsert_skipped=#{inspect(rep_skipped)})"
)

# 10. [Pass #2 / 1d] Agents.Agent :sign_in monotonic last_seen_at upsert_condition.
future_ts = DateTime.add(DateTime.utc_now(), 120, :second)
monotonic_wallet = "0xbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbb"

Repo.query!(
  """
  INSERT INTO ash_template_app.agents (id, wallet_address, last_seen_at, inserted_at)
  VALUES ($1, $2, $3, $3)
  """,
  [Ecto.UUID.dump!(Ash.UUID.generate()), monotonic_wallet, future_ts]
)

{:ok, signed_agent} = AshTemplate.Agents.sign_in_agent(monotonic_wallet, actor: system)

unless Ash.Resource.get_metadata(signed_agent, :upsert_skipped) == true do
  raise "1d Agent :sign_in failed: expected upsert_skipped == true when DB last_seen_at is newer"
end

unless DateTime.compare(signed_agent.last_seen_at, future_ts) == :eq do
  raise "1d Agent :sign_in regressed last_seen_at from #{future_ts} to #{signed_agent.last_seen_at}"
end

IO.puts(
  "OK [1d Agents.Agent :sign_in]: monotonic upsert_condition prevented last_seen_at regression"
)

# 11. [Pass #2 / 1a] Notes.Decision :ask_jev CAS filter refuses stale overwrite of answered decision.
decision_id = Ash.UUID.generate()

Repo.query!(
  """
  INSERT INTO ash_template_app.note_decisions
    (id, note_id, human_account_id, state, question, choices, inserted_at)
  VALUES ($1, $2, $3, 'pending', 'Which label?', ARRAY['work', 'personal'], $4)
  """,
  [Ecto.UUID.dump!(decision_id), Ecto.UUID.dump!(note_winner.id), acct_a.id, now]
)

{:ok, stale_decision} = Ash.get(AshTemplate.Notes.Decision, decision_id, authorize?: false)

Repo.query!(
  """
  UPDATE ash_template_app.note_decisions
  SET state = 'answered', choice = 'work'
  WHERE id = $1
  """,
  [Ecto.UUID.dump!(decision_id)]
)

# Force a revoked pairing_id on the stale :pending struct so AskJev skips HTTP
# and attempts to write state: :failed; the state == :pending filter must reject
# overwriting the already :answered row.
revoked_stale = %{stale_decision | pairing_id: Ash.UUID.generate()}

revoked_stale_result =
  revoked_stale
  |> Ash.Changeset.for_update(:ask_jev, %{}, authorize?: false)
  |> Ash.update(authorize?: false)

unless match?({:error, _}, revoked_stale_result) do
  raise "1a Decision :ask_jev CAS filter failed: stale overwrite succeeded: #{inspect(revoked_stale_result)}"
end

{:ok, after_decision} = Ash.get(AshTemplate.Notes.Decision, decision_id, authorize?: false)

unless after_decision.state == :answered and after_decision.choice == "work" do
  raise "1a Decision :ask_jev corrupted answered row: #{inspect(after_decision)}"
end

IO.puts(
  "OK [1a Notes.Decision :ask_jev]: CAS filter blocked stale overwrite of :answered decision"
)

IO.puts("\nALL ASH-TEMPLATE REAL-COMMIT CONCURRENCY CHECKS GREEN!")
