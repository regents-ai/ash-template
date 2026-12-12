---
name: chain-events
description: Index contract logs with Oban and Ash, handle chain reorganizations and concurrent cursors, and keep LiveView figures current without reading the chain per page.
---

# Chain events

Preserve the first observation of each transaction, advance only through blocks
that were fully read and show readers when data is behind. This is Regent's
historical record. A later chain read can disagree with it. Keep any separate
settlement rules that require `safe` or `finalized`.

## Read and commit

The [watcher example](references/watcher.md) covers the Req client, Ash resources,
cursor, scanner and Oban worker. Each chain and contract has its own cursor.

1. Check the node's chain ID before reading. Cancel a mismatched job. Read the
   head at `latest` without waiting for confirmations. Store the first unread
   block, observed head and observation time on the cursor.
2. Read bounded ranges up to that head, at most 10,000 blocks at a time.
   Overlap recent history by one minute. Halve a refused range down to a
   single block. If a block remains unreadable or a tracked event cannot be
   decoded, stop before committing that range. Retry it without skipping logs.
3. Compare by transaction across the overlap and all previously saved rows for
   returned transactions. Save every tracked log of a new transaction together.
   For a known transaction, keep its original rows even if it moved, vanished,
   changed block hash or returned different logs. Never append replacement logs,
   edit or delete those rows. Warn once with contract and transaction after the
   commit that moves the original block out of the overlap.
4. In one transaction, insert new events and advance only if the cursor still
   matches the starting position. A competing advance rolls back this range.
   Publish nothing on rollback. Keep RPC calls outside the transaction.

Use a database identity on `[:chain_id, :transaction_hash, :log_index]` with a
no-op upsert. Store raw token amounts as `:decimal`, pattern-checked lowercase
`0x` addresses and hashes, and block number and hash on every row. Order by
`block_number` then `log_index`. Display time from the block's second-resolution
`timestamp`. It can repeat and millisecond fields can be missing. Format on the
page with `RegentFormat.short_address/1` and `short_hash/1`.

Size block windows from the chain's measured cadence. Regent's Base settings
use 200 ms per block, giving 300 blocks per minute, 3,000 in ten minutes and
432,000 per day. Check current chain limits for steps near the block gas limit.
Regent production schema changes require explicit founder approval.

## Schedule shared reads

Use one unique Oban job per chain and contract on the chain queue. Snooze for
300 seconds after a pass. A provider outage gets one warning and `{:snooze, 60}`.
Retry other transient failures after a minute. A five-minute Oban cron watch
ensures each contract has its job.

Cache figures such as balances and market snapshots in rows or `SharedReading`.
Read every five minutes, or hourly for a figure no feature depends on. Use
`Regent.Primitives.last_read` for the timestamp and refresh control. A manual
refresh or confirmed press (`OnchainSteps.checked/3`) calls `ChainRefresh.request/1`.
Space early reads at least ten seconds apart, never postponing an earlier read.

- For a recurring job bring the next run forward with `Oban.update_job/2`.
- For one-off reads use uniqueness in `[:available, :scheduled]` so a request
  during execution can schedule one follow-up.
- For a supervised head reader like `AshTemplate.ChainHead`, wake each machine
  through `Phoenix.PubSub`. Refreshes may coalesce. [Wallet presses](../onchain-buttons/SKILL.md)
  always remain independent.

## Verify what readers see

Collect `Ash.Notifier.PubSub` notices with `return_notifications?: true` and
call `Ash.Notifier.notify/1` after commit. Subscribe only on
[connected pages](../ash-frontend/references/forms-and-liveview.md#useful-liveview-design-choices).
A notice prompts a reread with the viewer as actor, at most once per second.
Use one producer for [public figures](../ash-frontend/references/public-figures.md).
Show “Catching up” if the last head read is over 420 seconds old or lag exceeds
ten minutes. Emit `[:<site>, :indexer, :lag]` with `blocks` (head minus last
read block), fixed `indexer` and `chain_id` for `health_indexer_lag_blocks`
and `health_indexer_passes_total`.

Exercise a duplicate range, changed transaction, failed block and competing
cursor. Check that no rows are lost or doubled, warnings follow commit, the
cursor resumes at the gap and open pages converge without extra RPC calls.
For examples in Regents see `platform/lib/regents/` under
`autolaunch/covered_calls/sales.ex`, `patchbay/offers/scanner.ex` and
`keyfleet/chain/`. The [historical reader notes](references/sites-today.md)
describe older layouts.
