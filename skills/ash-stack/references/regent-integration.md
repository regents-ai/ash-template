# Regent integration

Ash Template is a standalone public starter. Its schema is `ash_template_app`.
Use the application's own code and dependency pins for integration decisions.

## Product boundaries

The Regents web products share one Phoenix application and one `Regents.Repo`.
Core Regents, Cloak, Patchbay, Techtree, Autolaunch and Keyfleet live in the
Regents repository. Shared platform work belongs there. Use `regent_ui` for
presentation primitives and `elixir-utils` for equivalent library consumers.

- `Regents.Products.migration_areas/0` identifies product schemas and migration
  ledgers. Use explicit product prefixes for resources, Repo queries and SQL.
  One Oban instance and ErrorTracker share `regents_app`. Check the configured
  pool budget before changing concurrency.
- Components own no authorization, wallet state or database access. Keep business
  operations in product actions and expose them consistently through the
  [shared agent surfaces](../../ash-webmcp/references/regents.md).

## Wallet actions

See [onchain-buttons](../../onchain-buttons/SKILL.md) for the button pattern.

- Generic outbox, idempotency, locking, retry and duplicate-operation guidance never
  authorises admission state for a user-signed transaction. Nothing blocks, defers,
  queues, serialises or deduplicates a second press. A literal double-fire of one
  browser click is not a second press.
- No recovery inbox, no restore or replay of pending transactions. State refreshes
  from verified receipts, canonical events and chain reads.
- Match the record and the chain as well as the signer.
- Privy login and logout coordination ([Privy reconciliation](privy-reconciliation.md))
  must never become wallet-transaction serialisation.

## Claims and retirement

Historical regent.eth claims must survive in Fly Postgres through Ash before their sole
source or its dependencies retire. Preserve every source column, including fields an
old resource never mapped; compare actual row identities and values, never an old
approximate count. Keep related allowance evidence until reconciled. Preservation does not
authorize new claims, payments or retirement of a source.
Keep raw user data out of reports and evaluation fixtures.

## Verification

- Use the checkout's own database, port and pinned dependencies. Never share
  destructive fixtures with another checkout. A verification command must not format
  files or change a lockfile.
- A domain code interface is not wrapper waste. Remove a wrapper only after checking
  its callbacks, external callers, error semantics, actor propagation and any
  computation it does.
- Reproduce relationship problems on real SQL (ETS hides SQL behaviour), as a minimal
  failing and passing pair before adding forms or other relationships.
- Only one action per type is primary. For many-to-many changes, confirm the locked
  version's `manage_relationship` input shape and join attributes; never copy an old
  example's field names.
