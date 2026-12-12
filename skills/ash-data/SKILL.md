---
name: ash-data
description: Design or review AshPostgres migrations, snapshots, constraints, atomic updates, indexes, imports and connection settings. Use to diagnose races, deadlocks and slow SQL.
---

# Ash data

Identify the rule PostgreSQL must preserve under concurrent calls, retries and
overlapping releases. Check the owning Repo, schema and migration history before
choosing a change.

- Use the installed AshPostgres generator in a safe development environment.
  Inspect the migration and snapshots together for destructive replacements,
  schema prefixes and foreign keys. Preserve archived history. Qualify raw SQL.
- Back identities with database constraints. Use atomic validations for
  single-row limits and once-only updates. Ash 3.33.11 could drop a
  `change filter(expr(...))` on atomic updates. Inspect the SQL on the locked
  version. Cross-row limits need a constraint or serialization covering all rows.
- For growing tables, identify the index serving each filter and sort, including
  policies, jobs and listeners. Measure representative reads before and after.
  Declare indexes in `custom_indexes` and build busy-table indexes concurrently
  in the owning migration.
- For literal substring search, Ash Template's `Rooms.Message` uses `contains`
  with a `:ci_string` argument, a GIN index on `public.gin_trgm_ops` and
  `pg_trgm` in `installed_extensions`. This preserves escaped wildcards and
  avoids `lower(column)`. The template skips searches under three characters.
- Imports retain source columns, including unmapped values. Reconcile conflicts
  by identity and value. Repeating an identical import should change nothing.
- Keep network calls outside transactions. Database retries and locks never
  control a person's wallet presses.

Rehearse on isolated PostgreSQL data. Check existing and new rows, repeat the
stale or competing write, and compare resulting values and query plans.
Production changes require explicit authority.

[Migrations and concurrency](references/migrations-and-concurrency.md) covers
rolling releases, schema ownership, extensions, connection limits and SQL examples.
