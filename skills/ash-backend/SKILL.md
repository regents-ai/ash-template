---
name: ash-backend
description: Build or review Ash resources, actions, relationships, calculations and domain interfaces. Use when deciding between a built-in, custom change, manual action or external effect.
---

# Ash backend

Give each business operation a named action that enforces the same rules for
every caller. Accept only the intended attributes and arguments. Derive ownership
from the trusted actor and tenant. Keep pure computation in ordinary Elixir.

- Prefer a built-in that expresses the rule, then a custom change. Use a manual
  action when it needs control of persistence. See the [decision guide](references/decision-guide.md)
  for relationships, calculations, aggregates and bounded keyset reads.
- Expose a domain interface or action-bound form. Before removing a wrapper,
  check its callers, callbacks, actor propagation and error handling.
- Use a direct domain call when the outcome depends on the answer. For independent
  reactions use [signals](../ash-signals/SKILL.md). Put durable follow-up work in
  Oban or AshOban, with a stable operation key and no network calls inside the
  transaction. See [integrations](references/integrations.md).
- For a bulk UI operation, check partial failures and notify after commit. When
  viewers only need one refresh, suppress per-row notifications and publish once
  to the affected audience, as in `AshTemplate.Activity.mark_all_read/1`.
- Keep wallet sends outside job and deduplication logic. Resolve the active signer
  against the verified session's linked wallets. Every distinct press reaches
  the wallet.

Exercise the action through its caller. Verify persisted values, scoped errors
and expected notifications. A rejected or rolled-back operation must leave no
unintended writes, jobs or notices.
