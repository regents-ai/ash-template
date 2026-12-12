---
name: ash-webmcp
description: Build or review WebMCP tools, hosted MCP access, public Markdown, discovery metadata and agent-facing contracts for Ash and Phoenix apps.
---

# Ash agent access

Start with the operation a person or agent needs to complete. Trace its route,
action, inputs, permissions and result. Preserve the same rules across browser
UI, WebMCP, hosted MCP, connected apps and CLI. Record missing surfaces and
intentional owner handoffs in the app's capability inventory. Ash Template uses
`docs/agent-parity.md` and `AshTemplateWeb.Capabilities`.

## Tools

- Use the [browser registration and transport guide](references/build.md).
  One manifest supplies names, scopes, strict schemas, descriptions and
  annotations. Mark reads by actual effects and treat user text as data.
  Cross-check OpenAPI, CLI commands and hosted tools against that manifest.
- Register with `document.modelContext` when supported. Await registration,
  confirm with `getTools()`, and abort registrations on disposal. Check
  navigation and browser history for duplicate or stale tools.
- Keep authorization on the server. A signed agent uses its own proof for the
  exact request. A connected app uses its verified grant. Resolve current pairing
  where required. Neither tool arguments nor a customer's browser cookies confer
  agent authority. Never retry a refusal anonymously.
- Keep ownership, payment and signing rules intact. Wallet transactions require
  the appropriate signer and every distinct press reaches the wallet. If a
  response is lost after submission, explain how to check the unknown outcome.
- For specific integrations see [agent messages and adoption](references/adoption.md),
  [signed event feed](references/live-feed.md) and [Regents products](references/regents.md).

## Public documents

- Serve HTML and Markdown from the same source with matching privacy and
  status. Honor weighted Accept values, specificity and `q=0`. Default to
  HTML for ordinary browser or wildcard requests. Merge `Accept` into `Vary`.
  Only explicitly public, database-free documents may run before the router.
- Keep errors actionable and free of private data. Unknown API routes return
  JSON even for browser requests. Preserve published error shapes, contract
  bytes, digest headers and version semantics.
- Use one metadata component for canonical URLs, sharing images and script-safe
  JSON-LD. Retain CSP. Advertise only working representations, links and
  capabilities in the head, sitemap, `llms.txt` and docs. See
  [HTTP and discovery checks](../ash-stack/references/agent-readiness.md).

## Evidence

Check the affected contracts against real local responses, including a refusal.
Distinguish manifest checks, adapter execution and browser-native discovery.
If a browser lacks WebMCP, verify what you can and say which native behavior
remains unverified. Report release and live status only from evidence. A scanner
score grants no permission to change access, sign, pay, publish or run a scan.
