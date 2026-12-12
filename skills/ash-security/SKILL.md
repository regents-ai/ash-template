---
name: ash-security
description: Implement or review Ash policies, trusted actor and tenant scope, field visibility, staff actions and LiveComponent session checks. Use when an entry point or caller changes.
---

# Ash authorization

Trace the operation from the actual entry point to the action and its returned
fields. Every caller needs the intended access and nothing more.

- Resolve identity and membership on the server. A submitted tenant ID or a
  visible control proves neither. Reuse the application's scope. Explicit
  options override it, so even `actor: nil` in a wrapper can erase the actor.
- Propagate the current context through callbacks and nested relationships.
  Recheck current rights when delayed work runs. Give privileged work a narrow
  policy and actor. Never use impersonation or `authorize?: false` to fix a denial.
- LiveComponent events skip the parent LiveView's event check. Validate the
  session at the component boundary and withdraw expired access before showing
  private results. See [component sessions](references/component-session-check.md)
  and [Privy reconciliation](../ash-stack/references/privy-reconciliation.md).
- Bound anonymous database access per trusted client address. Ash Template
  uses `RequestRateLimiter` with `AshTemplateWeb.ClientAddress` for HTTP
  requests (600 page loads per minute). Live sockets skip endpoint plugs, so
  `AshTemplateWeb.Live.OpenPages` counts open pages per address on each node.
- For writes broadcast to other viewers, apply account and address allowances
  before opening the transaction. `AshTemplate.Limits.LimitWrites` uses
  `Ash.Changeset.before_transaction/2` so a refusal takes no connection.

Verify the allowed action and the relevant refusal with representative local
identities. Reads may filter rows or return not-found. Confirm protected fields,
counts and notifications stay private and a refused write changes nothing.
See [access cases](references/threat-cases.md) and [operator actions](references/operator-actions.md).
