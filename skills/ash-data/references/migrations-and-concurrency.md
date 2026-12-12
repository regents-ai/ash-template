# Migration and concurrency decisions

## Expand, backfill, contract when compatibility matters

For a populated table or rolling deployment, separate introducing a compatible field,
backfilling existing data in bounded resumable batches, switching readers/writers, and
removing the old representation. A small local-only project may need a simpler change;
choose based on real deployment constraints. Do not manufacture a multi-release
migration for an unused table, or assume production tables are empty.

For a new required/unique value, inspect existing nulls/duplicates before adding the
constraint. Define normalization and null semantics. For a rename, preserve data and
references instead of accepting a generated destructive replacement. For a removed
resource, verify code generation does not accidentally drop a table still in use.

### A new required value on a large table

One migration that adds a column, fills it and checks it holds an `ACCESS EXCLUSIVE`
lock on the table for the whole fill. On a bluegreen release the old machine keeps
writing rows without the new value, so a check added in the same release turns its
writes into errors. On a large table that is not pruned (sessions, events, ledgers):

1. Release 1: add the column with no check, and make every write set it.
2. Fill existing rows in bounded batches outside the DDL transaction
   (`@disable_ddl_transaction true`, or a release task), each batch its own commit.
3. Add the check as `NOT VALID`: new and updated rows must pass, existing rows are not
   scanned, and the lock is brief.
4. Release 2: `VALIDATE CONSTRAINT`, which scans under a lock that lets reads and writes
   carry on.

The template's 30-day sign-in change (935fc63) did all of this in one migration because
its sign-in table is small and pruned; a site copying it onto a large table splits it.

### Dropping a column

On a bluegreen release the outgoing machines keep running the old code until the new
ones are healthy, and Ash selects every attribute a resource declares. A migration that
drops a column the old code still declares makes every read on the old machines fail.

1. Release 1: remove the attribute from the resource and every use of it. No migration
   when the column already accepts a row that leaves it out (nullable, or it has a
   database default). A required column with no database default needs release 1 to
   carry the generated migration that makes it optional, or the new code's inserts
   fail: generate it with the attribute set `allow_nil? true`, then remove the
   attribute and generate again, keeping the drop migration for release 2. The
   template's ENS `lookup_state` (v266, then v267) did it this way.
2. Release 2, once release 1 is the only code running: the migration that drops the
   column.

### An index on a busy table

Every filter or sort that runs on a growing table has an index declared in
`custom_indexes`, including the filters of pruners, policies, budgets and listeners,
not only page reads. A library's table in the site's own schema that the site's pruner
filters (ErrorTracker's) gets its index in the site's own migration, and prunes use
`return_records?: false`.

A plain `CREATE INDEX` blocks every write to the table until it finishes. On the shared
database that stalls the site, and the serving login's 5-second lock limit then fails
its writes. Build the index concurrently:

1. **Measure first.** Run the read with `EXPLAIN (ANALYZE, BUFFERS)` against rows
   shaped like production's (`ANALYZE` runs the statement, so only ever a read) to
   choose the index's columns, and run it again afterwards to see the index used. Ash's
   keyset "older than" filter is an `OR` of the sort's columns, which no column order
   turns into a range: an index on the first sort column serves it by skipping the rows
   before the cursor, so a page costs what the reader has already scrolled past.
2. **Declare it on the resource** with `concurrently: true` (AshPostgres
   `custom_indexes`). The template's unread-notifications index
   (`AshTemplate.Activity.Notification`) is the example:

   ```elixir
   custom_indexes do
     index([:human_account_id],
       name: "notifications_unread_index",
       where: "read_at IS NULL",
       concurrently: true
     )
   end
   ```

3. **Keep the generated migration as it is.** `mix ash.codegen` puts a run's concurrent
   indexes in a migration of their own that starts with `@disable_ddl_transaction true` and
   `@disable_migration_lock true`: PostgreSQL refuses `CREATE INDEX CONCURRENTLY` inside
   a transaction, and Ecto's migration lock would hold one open. Add nothing else to
   that file. The template's is `20261019044403_unread_and_linked_account_indexes.exs`.
4. **If the build fails** (a unique index meeting a duplicate, a cancelled release) it
   can leave an invalid index that is kept up on every write but never read. Find it with
   `SELECT indexrelid::regclass FROM pg_index WHERE NOT indisvalid`, verify the cause
   and ownership, and plan any authorized `DROP INDEX CONCURRENTLY` before retrying.

A concurrent build lets reads and writes carry on, but reads the table twice and waits
for older transactions: first those open on the table, then every transaction anywhere
in the database with an older snapshot, whatever table it uses. Unrelated long
transactions can delay a build on a shared database.

Use the owning migration ledger. Ash Template uses `ash_template_app`.
For Regents, product indexes follow the owning product schema. Oban and
ErrorTracker share `regents_app`. Library-owned schemas such as
`regent_identity`, `regent_agents`, `regent_points` and `regent_payments`
use the owning library's migrations, applied once per database by the
authorized operator. See `AshTemplate.Release.migrate_shared/0`.

Constraint validation has its own steps: `NOT VALID`, then `VALIDATE CONSTRAINT`
(above).

## Raw SQL names its schema

Use the schema the release actually migrates. Ash Template uses
`AshTemplate.Repo.default_prefix/0`. Ecto's `table/2` and `index/2` pick up the
migration prefix, but raw SQL in `execute/1` needs qualified names.
For example, `execute("UPDATE \"#{MyApp.Repo.default_prefix()}\".assist_runs SET ...")`
uses a trusted application prefix. A plain `mix ecto.migrate` can leave
`prefix()` nil. In apps with multiple schemas, use the owning schema explicitly.

Inspect generated `references(...)` for an unintended `prefix: "public"`.
If the target belongs to the migration's own schema let it inherit the prefix.
Retain intentional cross-schema references.

## Extensions on the shared database

Check the extension's real schema, database permissions and availability before
the dependent migration. Ash Template declares `pg_trgm` in
`installed_extensions` and uses `public.gin_trgm_ops` because the release
login's search path may omit `public`. A database-wide extension is installed
once. `CREATE EXTENSION IF NOT EXISTS` still needs appropriate privileges if
the extension is missing. Installing one in production requires explicit authority.

## Protected production tables

Production changes require explicit authority. Preserve identity, financial,
user content and deduplication records. Where `regent_guard.protected_tables`
is in use, protected tables reject truncation and drops and restrict row deletes.
Prefer additive migrations. Never disable protections, alter the guard or use
production to rehearse. Use a fresh isolated database for local verification.

## Connections to a shared PostgreSQL database

When multiple services share a managed PostgreSQL instance with a fixed connection
budget, remember that during a rolling release old and new machines are connected at
once, briefly doubling connections per app.

- **Know how your pooler allocates backend connections.** Some hosted poolers keep a
  minimum number of real backend connections open per login per pooler process — which can
  exceed a small Ecto `pool_size` on direct connections. Measure actual `pg_stat_activity`
  counts before enabling a pooler.
- **Serving connections:** Size `pool_size` explicitly (never rely on Ecto's default of 10
  blindly), set `application_name`, and configure startup guardrails
  (`statement_timeout: "15000"`, `lock_timeout: "5000"`,
  `idle_in_transaction_session_timeout: "15000"`) so one runaway query cannot stall the
  cluster (`AshTemplate.DatabaseConfig`). Spread connection recycling with
  `max_lifetime: 540_000..600_000` to stay ahead of managed proxy restarts. Share one
  pool across pages, Oban, and health checks; run health checks with `queue: false` so a
  busy pool does not trigger false machine restarts.
- **Listening: one connection per machine.** Open one `Postgrex.Notifications` connection
  outside the pool (`AshTemplate.DatabaseConfig.notifications_config!/1`) and share it
  across listeners under a `:rest_for_one` supervisor.
  (`AshTemplate.SharedChanges`). Never open a second listening connection, and never
  listen through the repository.
- **Release commands: the release login.** Migrations run with the release login on
  `DATABASE_DIRECT_URL`, which has none of the serving limits, two connections for as
  long as the command runs (`Ecto.Migrator.with_repo/2`).
- Oban's notices go over Erlang (`Oban.Notifiers.PG`), so Oban needs no listening
  connection of its own.
- Ash Template's serving configuration reads `DATABASE_POOLED_URL` with
  `DATABASE_URL` as fallback. Its default pool size is five. Release commands
  use `DATABASE_DIRECT_URL` with `DATABASE_URL` as fallback. Inspect the target
  application's database configuration before applying these defaults elsewhere.

## Snapshots are generator state

Commit snapshots with their migrations where the project does so.
Let the generator update them. Resolve parallel-branch conflicts by reconciling the
resource model and the real migration history, then regenerating intentionally.
Do not delete snapshots or run snapshots-only generation merely to obtain a green
check. An intentional baseline for an existing schema is a separate reviewed task.

## Four distinct concurrency questions

**Lost update:** two callers read a counter and write the same incremented value.
Use an atomic database expression or an appropriate explicit conflict strategy.

**Duplicate create:** two callers pass a pre-check then both insert. Enforce the
intended identity in the database; return or reconcile the conflicting result.

**Stale transition:** an action uses a status observed before another actor changed
it. Check the relevant current state in the operation itself, using the documented
atomic/filter/locking mechanism appropriate to the invariant.

**Cross-row limit:** individually valid writes exceed a shared capacity or aggregate
constraint. Decide on serialization/locking/constraint design. A per-row atomic
update or ordinary transaction is not by itself proof of this invariant.

**A limit or once-only rule on an update goes in the SQL as an atomic validation**,
never as `change filter(expr(...))`. Ash 3.33.11 drops that filter when a single
record's update runs atomically (`UPDATE ... WHERE id = $1`, reproduced 2026-09-27;
check the SQL generated by the installed version), so a stale second call still writes. Write a
validation whose `atomic/3` returns the failing condition and its error:

```elixir
@impl true
def atomic(_changeset, _opts, _context) do
  {:atomic, [:free_mints_used, :snapshot_total], expr(free_mints_used >= snapshot_total),
   expr(error(Ash.Error.Changes.InvalidAttribute,
     %{field: :free_mints_used, value: free_mints_used, message: "no free claims are left"}))}
end
```

It runs inside the `UPDATE`, so the second of two racing calls gets the error and
nothing is written. `validate compare(...)` is not a substitute: it checks the record
as it was read. A once-only transition can also rest on a unique index. Prove it by
updating the same stale record twice: the first succeeds, the second errors, and the
row changes once.

Do not disable atomicity globally. A targeted non-atomic action needs a specific
reason; some relationship workflows require one, while row-local arithmetic usually
does not. Check the actual accepted outcome, not simply that no exception occurred.

## External side effects

The database and an HTTP service do not share a transaction. Define the crash windows:
before enqueue, after commit, after remote success but before acknowledgement, and
before persisting completion. Existing transactional job/outbox infrastructure plus
idempotency can address these windows. Do not promise exactly-once delivery from a
retry loop; design for duplicate/unknown outcomes and reconciliation.

Sources: [index](../../ash-stack/references/source-index.md), S13, S15, S30, S31,
S43, S46-S48. Deployment sequencing and idempotency requirements are pack design
recommendations rather than automatic framework guarantees.
