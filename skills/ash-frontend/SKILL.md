---
name: ash-frontend
description: Build or review AshPhoenix forms and LiveView pages. Use for validation, nested forms, reconnects, stale reads, shared figures, UI states and accessibility.
---

# Ash frontend

Keep the page accurate for the current viewer, including after navigation,
reconnect or a failed request. Components present data. Ash actions enforce
business rules and authorization.

## Forms and reads

- Bind [AshPhoenix forms](references/forms-and-liveview.md) to resource actions.
  Check generated signatures against the installed dependency. Keep the returned
  form on failure so input, nested edits and field errors survive.
- Scope every read by its account, wallet or route. In Ash Template use
  `AshTemplateWeb.Read.now/4` for fast local reads and `Read.start/4` for slow
  ones. Clear on owner change and discard late generations in `Read.settle/3`.
  Killing a query with `cancel_async` can drop its database connection.
- Distinguish loading, ready, empty and failed. A failed refresh can keep the
  same owner's last good value marked stale with its timestamp. Never present
  failure as zero. See [async state](references/async-state.md).
- For [public figures](references/public-figures.md), publish the row's public
  fields or share a bounded reading with `AshTemplate.SharedReading`. Keep
  private data scoped. Stream growing lists and retain the cursor.

## Ash Template UI

Use the app's shell and shared components. In Ash Template, account-menu pages
use `ShellLive` in `live_session :product_shell`. `AshTemplateWeb.Components.Reading`
renders the same authored documents served to machine readers.

- Follow Regent UI's `STYLE.md` layer and radius tokens, shared window shell,
  `Regent.Icons.icon` and address primitives. Keep the full address copyable
  and link to the correct chain explorer. Give the primary action visual priority.
- For [wallet buttons](../onchain-buttons/SKILL.md), signed-out presses open
  sign-in. Keep approval and its follow-up the same size. Every distinct
  press reaches the wallet, including while a previous request is pending.
- See [UI review](references/ui-review.md) for focus, navigation and responsive
  layout, and [guided tour](references/guided-tour.md) for tour steps.

Try the main interaction on phone and desktop widths with keyboard and pointer.
Submit invalid input, recover, and check the saved result after reconnecting.
For slow reads, switch owners before completion and confirm no stale data crosses
the boundary.
