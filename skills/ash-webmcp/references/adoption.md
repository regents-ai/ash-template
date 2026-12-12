# Adding agent access to an existing application

Find the operation in the app's router, controller or LiveView and Ash domain.
Identify public reads, signed calls, owner-only operations and wallet steps from
their real effects. Preserve existing contracts and resolve missing capabilities
where the request calls for them.

## Ash Template source map

Paths below are relative to `platform/` unless marked otherwise.

| Concern | Source |
| --- | --- |
| Route, format, policy and public document selection | `lib/ash_template_web/router.ex`, `endpoint.ex`, `public_documents.ex` |
| Browser tool list, scope, typed input and authentication | `priv/tool_manifest.json` |
| Registration and signed transport | `assets/js/app.ts`, `assets/js/public_tools.ts`, `regent_agent_access` |
| Signed HTTP and hosted MCP identities | `lib/ash_template_web/plugs/agent_wallet.ex`, `lib/ash_template_web/plugs/mcp_agent.ex` |
| Capability checks | `lib/ash_template_web/capabilities.ex`, `priv/capabilities.json`, `priv/public/openapi.json`, `../cli/commands.json` |
| User-facing descriptions and gaps | `priv/public/llms.md`, `../docs/agent-parity.md` |

Keep browser tools aligned with the server action, including error, permission
and payment behavior. Some operations exist only on hosted MCP. Verify each
surface separately. For public pages see [HTTP and discovery](../../ash-stack/references/agent-readiness.md).

## Agent Message

`AshTemplateWeb.Components.AgentMessage` generates CLI, hosted MCP and WebMCP
instructions from the command catalog and tool manifest. Use `texts/1` for docs.
A page that accepts private feedback can render a button and a matching dialog.

```heex
<AgentMessage.button id="app-message-button" dialog="app-message" />
<AgentMessage.dialog
  id="app-message"
  topic="app"
  account={@account}
  lease={@session_lease}
  client_key={@client_key}
/>
```

Give each pair unique IDs. Use a topic of up to 40 lowercase letters or digits
in words separated by single hyphens. Mount the LiveView with
`{AshTemplateWeb.Live.Session, :load_human}` and pass the current account or nil,
session lease and client key. Keep the dialog outside prose styles. Signed-out
visitors see only instructions. `AgentMessage.Form` rechecks the session when
a signed-in person submits.

Agent calls use `AshTemplate.Messages.Message` action `:agent_leave` through
`messages leave <topic>`, `POST /api/v1/messages/{topic}` or `messages_leave`.
Retain the operation ID across retries. Only authorized admins read the
messages at `/admin/messages`. Verify the signed-out presentation, session
expiry and private receipt with local data.
