---
name: ash-stack
description: Design or review an Ash application across resources, policies, persistence and Phoenix entry points. Use to decide where a rule belongs and find the relevant Ash specialist.
---

# Ash stack

Trace the requested behavior from a real caller to the action, its data and
any effects. Identify what should change on success and what must stay untouched
on refusal. A review reports findings without implementing them.

## Design decisions

- Match the API to the app's lockfile and installed source. When examples or
  assumptions disagree with the code, investigate the difference and use the
  simplest approach that still delivers the requested result.
  [Documentation lookup](references/docs-workflow.md) covers `mix usage_rules.docs`
  and search. The [inventory helper](scripts/inventory.py) finds Mix projects
  without executing them. Keep private code and secrets out of external searches.
- Use named Ash actions for business operations, with explicit inputs and
  policies. Domain interfaces serve callers. AshPhoenix forms bind directly to
  actions. Keep presentation and transport code thin.
- Resolve actor and tenant through verified identity and membership. Carry that
  scope through nested actions and jobs. Never bypass authorization to make a
  request work.
- Keep existing Ecto resources where appropriate. Use Repo for migrations,
  diagnostics and justified data-layer work. Account for policies, tenancy,
  validation, notifications and transactions before going around an Ash action.
- Choose the standard tool for each moving part. Reuse existing infrastructure.
  If one approach fails, try another within scope. Preserve the requested
  outcome and complete independent work while a dependency is blocked.
  Ask before substituting a different result.

## Further guidance

| Decision | Skill |
| --- | --- |
| Resources, actions, domain interfaces, external effects | [ash-backend](../ash-backend/SKILL.md) |
| Migrations, queries, constraints and concurrency | [ash-data](../ash-data/SKILL.md) |
| Forms, LiveView state and shared readings | [ash-frontend](../ash-frontend/SKILL.md) |
| Policies, actor, tenant, fields and sessions | [ash-security](../ash-security/SKILL.md) |
| Reactions across resources | [ash-signals](../ash-signals/SKILL.md) |
| Browser tools, agent access and discovery | [ash-webmcp](../ash-webmcp/SKILL.md) |
| Jobs, HTTP, supervision and PubSub | [elixir-stack](../elixir-stack/SKILL.md) |

For Regent integrations see [ownership and wallet rules](references/regent-integration.md)
and [Privy sessions](references/privy-reconciliation.md).

## Verification

Use the project's checks and a representative flow. Verify the persisted result,
visible response and relevant failure case separately. Distinguish validation,
denial, conflict and transport failure. An accepted request alone cannot prove
an external effect. Use the [review questions](references/review-checklist.md)
for risks the change touches and identify any unverified outcome.
