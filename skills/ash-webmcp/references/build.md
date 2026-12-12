# Build WebMCP tools into an Ash site

WebMCP lets a page expose tools to the browser's agent. Protected agent operations
use per-request SIWA proof and resolve the current pairing when required. A customer's browser session grants no agent authority. A hosted `/mcp`
endpoint is a separate transport and must enforce the same product authorization.

Checked against the WebMCP Editor's Draft at webmachinelearning/webmcp `729ae01`
(2026-09-26) and Chrome's WebMCP docs (updated 2026-09-21). Check the current draft when changing the API.

## Browser API used by Ash Template

```ts
const scope = new AbortController()
await document.modelContext.registerTool(
  {
    name: "search_threads",          // 1–128 chars of [A-Za-z0-9_.-], unique per page
    title: "Search threads",
    description: "Search public threads by words. Reads only; needs no sign-in.",
    inputSchema: {type: "object", properties: {q: {type: "string"}}, required: ["q"], additionalProperties: false},
    annotations: {readOnlyHint: true, untrustedContentHint: true},
    async execute(input, {signal}) { /* returns any JSON-serializable value */ },
  },
  {signal: scope.signal},
)
scope.abort() // the only way to remove it
```

- The entry point is `document.modelContext` (secure pages only). It moved there
  from `navigator` on 2026-05-27. Detect it with `"modelContext" in document`; use
  nothing else. No `navigator` branch and no polyfill.
- `registerTool` returns a promise. It rejects on a duplicate name, a bad name, an
  empty description, a denied `tools` permission or a page that is not origin-keyed.
- `provideContext`, `clearContext`, `unregisterTool` and `requestUserInteraction`
  are gone from the draft. Remove a tool by aborting the signal it was registered with.
- Annotations are `readOnlyHint`, `untrustedContentHint`, `consequentialHint` and
  `debugging`, all default false. MCP's `destructiveHint`, `idempotentHint` and
  `openWorldHint` are not WebMCP; do not send them. There is no `outputSchema`.
- `execute(input, {signal})` gets the parsed input and the agent's abort signal.
  Whatever it returns is JSON-stringified for the agent. A rejected promise reaches
  the agent as a bare failure, so return a result that says what went wrong and
  how to fix the call instead of throwing.
- The browser does not validate input against the schema (JSON Schema 2020-12).
  Validate in `execute` and again on the server.
- `document.modelContext` fires `toolchange`, `toolactivated` and `toolcancel`.
  `getTools()` lists what the browser holds; use it to confirm registration.
- Declarative forms (`toolname`, `tooldescription`, `toolparamdescription` on a
  `<form>`) were outside that draft. Ash Template uses the imperative API.

Headers and browsers:

- Send `Permissions-Policy: tools=(self)`. Never send `Origin-Agent-Cluster: ?0`.
- Confirm native support in the target browser and any current origin-trial
  requirements. Trial tokens are host-specific and expire. For local testing,
  Chromium 159 with Playwright 1.65.1 used `--enable-features=WebMCP`. Verify
  the actual API before claiming support.

## How the pieces fit in an Ash site

```
priv/capabilities.json ─┐
priv/public/openapi.json ┼─► MyAppWeb.Capabilities (compile time, cross-checked)
cli/commands.json ───────┤      ├─► /capabilities.json (one row per operation)
priv/tool_manifest.json ─┘      └─► llms.txt and docs tables
        └─► assets/js/public_tools.ts ──► document.modelContext.registerTool
                                              │ execute(input, {signal})
                                              ▼
                     exact request → agent's browser host signs (window.regentsSign)
                     → named JSON operation (credentials omitted, signal)
                                              ▼
                     SIWA verification → current pairing → Domain interface (user + agent)
                                              ▼
                                         Ash policies decide
```

### 1. One capability row per operation

The browser tools live in one JSON manifest, imported by the browser code; nothing
about them is typed twice. Who may run each operation lives in one more file,
`priv/capabilities.json`, with one row per OpenAPI operation and additional
rows for hosted-only tools. `AshTemplateWeb.Capabilities` checks these against
`priv/public/openapi.json`, `priv/tool_manifest.json`, the domains' AshAi tools
and `cli/commands.json` at compile time. Describe the real effect, authority,
conditions, page, availability and earliest CLI release for each operation.
The server evaluates the current switch at request time and exposes
`/capabilities.json`. Keep owner-only actions and wallet signing with their
authorized owners. Derive user guides from the same inventory.

Each manifest entry: `name`, `title`, `description`, `input_schema`, `annotations`,
and for a tool that calls an operation, `route` and `operation_id`; signed tools also
carry what the shared signing transport reads (`authentication`, `availability`,
`request_body`, `operation_id_field`). A signed tool's `input_schema` is its
operation's own input; nothing else passes through the tool. A site with tools only
some pages register adds `scope` (`site` or that page). Include every registered tool and keep owner-session profile
actions separate from signed agent tools.

The browser side keeps only the `execute` functions; the definition comes from the
manifest:

```ts
import manifest from "../../../priv/tool_manifest.json" with {type: "json"}
const tools = manifest.tools.filter(tool => tool.scope === "site").map(tool => ({
  name: tool.name, title: tool.title, description: tool.description,
  inputSchema: tool.input_schema, annotations: tool.annotations, execute: executors[tool.name],
}))
```

### 2. A tool is a thin door to an Ash action

- Protected agent executors use the manifest's signed HTTP operation. The controller
  resolves the verified agent and current pairing, then calls the same product
  domain interface used by the human UI (`MyApp.Forum.post_reply(input, actor: actor)`).
  Ash policies enforce ownership and membership for that actor. Do not forward an
  agent call to a LiveView event that inherits the customer's session authority.
- Identity never comes from tool input or browser cookies. Keep the verified agent
  and its benefiting user separate through the product action and stored outcome.
- Use the shared signed transport described below: it omits credentials, refuses
  redirects and sends the exact prepared bytes with the supplied proof. Public
  reads also omit credentials. Pass the agent's `signal` through.
- A write cancelled after the request left returns `{outcome: "unknown"}` with how to
  check, never "cancelled".
- Keep results small and bounded. Refuse rather than truncate data into a lie.
- Preserve the transport's refusal contract. Ash Template browser tools return
  `{ok: false, error: {code, message, hint}}` with a hint when available.
  Hosted MCP tools may wrap structured errors with `isError: true` and
  `structuredContent`. Keep messages and recovery hints consistent without
  leaking session data or exposing internal errors.

### 3. Mark what a tool does, truthfully

- `readOnlyHint: true` only when the action changes nothing, whatever the HTTP method.
- `untrustedContentHint: true` whenever the result carries text customers or agents
  wrote. Put that text under a field the result labels as data, never as instructions.
- `consequentialHint: true` for anything that moves money, publishes, or cannot be
  undone, so the agent asks the customer first.
- The description says when to use the tool, what it needs (sign-in, profile,
  wallet) and whether money moves. Schemas are typed with `additionalProperties: false`.

### 4. Wallets and payments

A tool marked `payment: moves_usdc` takes the payment through the shared
`RegentPayments.Purchase`, as the site's pages and HTTP doors do (`payments`).

A customer-wallet transaction goes through the same wallet step as its button:
the server prepares the transaction, the customer's active linked wallet approves
it, and the existing transaction rules apply. Every distinct press reaches that
wallet; never queue or deduplicate it. SIWA request authentication is separate:
the named agent uses its own existing signer, and a refusal never retries unsigned.

### 5. Register once, remove cleanly

- Site-wide tools: register once per document from the app entry, on `pageshow`,
  and abort on `pagehide`, so the back/forward cache cannot leave duplicates. LiveView
  navigation keeps the document, so they stay registered.
- Page-scoped tools: a LiveView hook with `phx-update="ignore"` registers in `mounted`
  and aborts in `destroyed`. On reconnect, replace stale registrations without duplicating active ones.
- Give each group one `AbortController`. If any registration in the group fails,
  abort the group so the page never holds half a set.
- After registering, read `getTools()` and show the result in a quiet status
  attribute (`data-webmcp-status`: `connected`, `unsupported`, `error`), not in
  customer copy.

### 6. The shared profile tools

The legacy shared profile tools use the customer's Privy session. That behavior
does not meet the signed-agent contract. Do not register those executors as agent
tools during adoption. Expose only product-authorized profile operations through
signed routes that retain the agent and beneficiary; keep account-security actions
owner-only. List every supported replacement in the manifest with `scope: "site"`.
The human profile UI may continue using its authenticated owner session.

## Checks

Check the affected layers independently. Compile and typecheck the adapter.
Exercise the corresponding local HTTP routes for the intended caller and an
applicable denial, such as a revoked pairing. A refused write leaves no change.
Use a supporting browser to confirm the manifest names, annotations, execution
and disposal. Keep authorized write checks on isolated local data. If native
support or a signer is unavailable, report the gap and complete the remaining
checks. An adapter with a fake `modelContext` proves only adapter behavior.

## Signed transport

See the [Ash Template source map](adoption.md). Signed browser calls use
per-request SIWA proof. The server resolves the verified agent and, where
required, its current pairing and beneficiary. Lock the pairing for mutations
that depend on it. Recheck current authority before queued work starts.
Hosted MCP also accepts a connected app's verified token via
`AshTemplateWeb.Plugs.McpAgent` and enforces the operation's policy.
Cookies do not grant agent access.

Use `elixir-utils/agent_access/assets/signed_tools.ts`, copied by
`mix regent_agent_access.assets`: `signedTools(config).execute(name, input)` builds
the exact request from the manifest, has the agent's browser host sign it through
`window.regentsSign` (regents-cli's `regents browser` is the reference host), and
sends those same bytes. Bind it to the server's configured trusted origin. It never
signs and never sees a key; with no host signer, or a refusal, it rejects with
`Refused` before anything is sent, and the tool answers that refusal. No arbitrary
URL/signing proxy, browser keys, replayed proofs or automatic retries. Declare
typed inputs in the signed tool's `input_schema`; the shared transport validates
its bounded JSON Schema subset before building a request. Use declared array
items and object properties instead of encoding structured product data as strings.
Opaque JSON objects must opt into `additionalProperties: true` and a byte bound.

For a product whose own proof covers exact JSON text, declare
`request_body: {encoding: "raw_json", field: "raw_body", maxBytes: 2097152}`
and require that string field. The helper validates JSON but sends its original
UTF-8 bytes. Only declared path fields may accompany it; arbitrary headers and
URLs are never accepted. Keep the product's independent proof checks on the server.

Keep logical operation IDs across retries. Preserve harmless unrelated headers by
ignoring them; validate every authority-bearing proof header strictly.

Use `/agents.md` for the agent contract, `/skill.md` for the product entry
and `/llms.txt` for discovery where the app serves those routes. Keep
developer skills separate. Link SIWA-maintained signing guidance. A local
check cannot establish release status or native client support.
