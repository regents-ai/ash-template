# Public HTTP and discovery checks

Trace the affected routes through the endpoint, pipelines and error views.
Use the app's actual public and private pages. Check rendered responses with
debug errors off locally so the development debugger cannot mask error pages.

## Content negotiation and recovery

Ash Template uses `RegentAgentAccess.Plug` for public negotiation and
`RegentAgentAccess.Recovery` for safe error bodies. Restrict early responses
to an allowlist of public, database-free documents. Keep dynamic data behind
the same actor, policy and launch checks as HTML.

| Request | Expected evidence |
| --- | --- |
| Browser or wildcard Accept | HTML by default, with the expected status |
| `Accept: text/markdown` on a supported page | Same content and visibility as HTML, with Markdown content type |
| Weighted Accept and explicit `q=0` | The selected representation respects quality and specificity |
| HEAD | Matching status and relevant headers, empty body |
| HTML-only page | No Markdown alternate advertised, unsupported requests follow the route's contract |
| Unknown page | Correct non-200 status with useful links in the requested supported format |
| Unknown API route, even with browser Accept | JSON error with the published status and shape |

Combine all `Vary` fields when checking for `Accept` and preserved dimensions.
MIME 2.0.7 already maps `text/markdown` to both `md` and `markdown`.
If using Phoenix error renderers, check `render_errors` includes the supported
formats. Keep credential, session, request body and exception details out of
recovery text. The template uses `%{error: %{code: code, message: message, hint: hint}}`.

## Documentation and metadata

- Check each documented read against the router and published OpenAPI.
  Verify unique operation IDs, typed inputs and responses, authentication,
  pagination, limits, and the documented error shape. Frozen contract digests
  come from the exact served bytes.
- Link developer docs, public help and legal pages from visible navigation.
  `llms.txt` should explain use cases, access requirements and working links.
  Keep public descriptions useful without inventing services or contact details.
- Render `Regent.AgentMetadata.head` once in the root layout. Pass the actual
  canonical URL, raster image dimensions, supported alternates and CSP nonce.
  Add `Regent.StructuredData` page facts only when the page shows them.
  In HEEx, use script-safe JSON encoding and EEx inside script bodies. Escape
  `<` before raw insertion and parse the rendered JSON-LD.
- Parse the sitemap and follow its link from `robots.txt`. Include only public
  canonical URLs. Bound and order dynamic reads through authorized actions.
  Use real modification times or omit them.
- Check affected pages at desktop and phone widths for readable headings,
  working navigation and overflow. Validate browser tools separately using
  [ash-webmcp](../../ash-webmcp/SKILL.md).
