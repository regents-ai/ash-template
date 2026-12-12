# Regents product integration

Regents serves its products from one Phoenix application at `regents.sh`.
This is an example for that application. Standalone Ash Template projects
use their own [capability sources](adoption.md).

## Shared surfaces

In the Regents repository, `docs/one-site-standard.md` describes the common
product contract. One `platform/priv/<product>/tool_manifest.json` supplies
the operation definitions used by these surfaces.

| Surface | Consumer |
| --- | --- |
| `GET /api/v1/<product>/capabilities` | `RegentsWeb.ProductCapabilitiesController` |
| Browser WebMCP | `platform/assets/js/product_webmcp.ts` |
| Hosted `POST /mcp` | `RegentsWeb.<Product>.AgentTools` |
| `GET /api/v1/site-tools` | `Regents.SiteTools` |

Check the product's actual routes, registered domains and permissions.
Use the shared paired-agent resolution and `Regents.Account.Actors.Agent`
where pairing applies. Keep product ownership and policy in the action.
A product tool never signs a wallet transaction.

## Discovery and verification

Trace `/<product>/skill.md`, `/<product>/agents.md`, `/<product>/llms.txt`
and `/docs/<product>` to the same capabilities. Compare operation names,
inputs, effects and refusals on the requested surfaces. Check the CLI
against its published commands before recommending an install.

Distinguish source, local behavior, deployed responses and actual browser
support. For an authorized external assessment, check the saved report's
canonical target, timestamp and profile. A cached result or preview score
cannot establish current behavior.
