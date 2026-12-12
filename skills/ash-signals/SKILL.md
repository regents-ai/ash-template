---
name: ash-signals
description: Connect Ash actions to independent reactions with signals, inline listeners and AshOban deliveries. Use when choosing transaction boundaries, listener policies or retry behavior.
---

# Ash signals

An emitter describes what happened. The resource that owns the result decides
how to react. Use a direct domain call if the emitter needs an answer. Use
`Ash.Notifier.PubSub` for open pages, and a transactional event log when readers
must see every event in order. See [integration choices](../ash-backend/references/integrations.md).

## Delivery

| Requirement | Mechanism | Ash Template example |
| --- | --- | --- |
| A failed reaction must roll back the change | Default inline delivery inside the emitter's transaction | `Rooms.Message` posts, `Activity.Notification` handles mentions |
| Slow work, shared budget lock or retries | `:after_action` with `AshOban.Signals` on the same Repo so the job commits with the change | `Notes.Note` saves, `Notes.Decision` queues `:request_label` |
| Observe a successful commit | `:after_transaction` on both declaration and emit, with `[:ash, :signal, :emitted]` telemetry | `Notes.Signals` declares `:note_committed` for the visit log |

Check the installed signal DSL. Ash Template uses Ash 3.38.1, AshOban 0.10.3
and Oban 2.24.2. Its `mix.exs` prepends `[:ash_signals, :phoenix_live_view]`
to `Mix.compilers()` and includes both in the endpoint's development
`reloadable_compilers`.

## Listener contract

Declare typed arguments in the domain's `Ash.Signals` module. Pass IDs and
only fields the listener needs to decide whether to read. For example, the
room post supplies the body so a post without mentions can skip the lookup.

```elixir
# Rooms.Message, inside :post
emit AshTemplate.Rooms.Signals, :message_posted, fields: [message_id: :id, body: :body]

# Activity.Notification
signals_in do
  from AshTemplate.Rooms.Signals do
    on :message_posted, :notify_mentions
  end
end
```

- Give the receiving action a typed `:signal` argument and its own policy.
  Inline delivery inherits the actor and authorization settings. Restrict
  bookkeeping to `authorize_if signal_in(AshTemplate.Rooms.Signals, :message_posted)`.
  For work on a person's behalf carry `Ash.Context.to_opts(context)` forward.
- Keep inline work bounded to indexed reads and short writes. If a bulk write
  needs row notices, use `notify?: true` and let Ash deliver them after commit.
- For jobs configure the queue, `max_attempts` and an `AshOban.PersistActor`
  implementation via `actor_persister:`. Restore current authority at execution.
  The template sets `unique: false` for distinct saves. Key repeatable effects
  on a business identifier, such as a pairing ID, since each emit gets a fresh
  `signal_id`. Drain queued deliveries or supply an `upgrader` before incompatible
  changes. Never enqueue a person's wallet press.

Check the reaction and its absence on refusal or rollback. For example, one
mention produces one notification, a self-mention produces none, and a rolled-back
save leaves no job. Retry a representative delivery locally to verify its effect
occurs only as often as intended.
