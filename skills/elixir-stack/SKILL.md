---
name: elixir-stack
description: Choose standard Elixir, Phoenix, Ecto, Oban and OTP tools for implementation and review. Use for durable work, concurrency, schedules, webhooks, process state, PubSub and HTTP.
---

# Elixir stack

## Design check

Before building or reviewing, identify what persists, runs later, retries, calls
out or must stay ordered. Name the standard tool for each moving part. If a
suggested design recreates a queue, lease, worker pool, polling loop or retry
timer, use the existing mechanism. Reserve custom code for an uncovered need.

| Need | Standard tool |
| --- | --- |
| Durable work, schedules and retries | Oban, or AshOban for resource triggers |
| Ordered events that must survive a crash | Event log or outbox in the business transaction |
| Notify open pages after commit | `Phoenix.PubSub` or Ash's PubSub notifier |
| Data, constraints and locks | AshPostgres actions and database constraints, Ecto for migrations and justified queries |
| Bounded HTTP calls | Req with timeouts and safe retry settings |
| Short concurrent work within a request | `Task.async_stream` or `Task.Supervisor` |
| Process-owned state | Supervised GenServer or Agent with Registry |
| Read-heavy lookups | ETS, or `:persistent_term` for rarely changing data |
| Measurements | `:telemetry` |

The application owns supervision, tables and jobs. Shared libraries can provide
protocols, parsing and reusable clients. See [OTP, Phoenix and Ecto](references/otp-phoenix-ecto.md)
for locks, HTTP and telemetry.

## Durable work

- Match the Oban configuration and migration prefix. Ash Template uses
  `ash_template_app`. On Oban 2.24 use top-level `pruner:`, `lifeline:` and
  `cron:`. Separate queue limits by dependency so slow external calls leave
  database capacity for requests.
- Enqueue required work in the transaction that changes state using an Ash
  action, `run_oban_trigger` or `Ecto.Multi`. A refresh shared by several
  commits needs special handling. See [Oban recipes](references/oban.md)
  for coalescing, queue sizing, webhooks and ordered delivery.
- Read, release the database connection, call out, then persist the outcome.
  Recheck authority at execution. Retries and Lifeline can repeat an effect.
  Use a stable operation key and conditional writes even with unique jobs.
- Choose `max_attempts` and an exhaustion outcome. Return `:ok` for completion,
  `{:error, reason}` to retry, `{:cancel, reason}` for a permanent stop or
  `{:snooze, seconds}` to wait. Keep user wallet presses outside all queues,
  retries and deduplication.

## Live updates

Publish streamed chunks as they arrive. Persist the initial and completed records
through their actions. PubSub alone cannot recover a missed event.

Ash Template shares [public readings](../ash-frontend/references/public-figures.md)
through `AshTemplate.SharedReading`. Its supervised `ChainHead` replaces a missed
reading on the next slow tick, with bounded Req calls and `retry: false`.
`Rooms.Activity` coalesces notices to one reread per second. An Oban schedule
heals missed notices each minute. Page timers can display known deadlines
without repeatedly querying the database.

Verify rollback leaves no job, a retry preserves the intended result, and
a reconnect recovers durable state. For performance changes measure queue
age, database waits or service latency under representative load.
