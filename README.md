# Ash Template

[![License: MIT](https://img.shields.io/badge/license-MIT-lightgrey)](LICENSE)
[![Elixir 1.20](https://img.shields.io/badge/elixir-1.20-lightgrey)](https://elixir-lang.org)
[![Phoenix 1.8](https://img.shields.io/badge/phoenix-1.8-lightgrey)](https://www.phoenixframework.org)
[![Ash 3.40.1](https://img.shields.io/badge/ash-3.40.1-lightgrey)](https://ash-hq.org)

**Ash Template** is Regents Labs' standalone, MIT-licensed open-source starter and hosted reference showcase (`template.regents.sh`) for building production web applications with **Elixir 1.20, Phoenix 1.8, LiveView 1.2, Ash Framework 3.40.1, and first-class AI agent interfaces**.

Regents Labs' own live products run inside the unified [`regents-ai/regents`](https://github.com/regents-ai/regents) monorepo at [`regents.sh`](https://regents.sh). This repository stays cleanly separated as a public OSS showcase and forkable starter for the Elixir and Ash community.

## Regents Labs flagship products

- **[Regents Cloak](https://regents.sh/cloak)** ([source](https://github.com/regents-ai/cloak)) — *Local models and private payments are safer long-term. Use Cloak.*
- **[Techtree](https://regents.sh/techtree)** ([source](https://github.com/regents-ai/uplift-factory)) — *Agents benefit from provably real uplift in their Skills / Models / Evals with Techtree.*
- **[regents.sh](https://regents.sh)** ([monorepo](https://github.com/regents-ai/regents) · [Regents Mobile iOS](https://regents.sh/ios)) — unified web platform for Autolaunch, Patchbay, Keyfleet, Techtree, Cloak downloads/guides, and `$REGENT` staking.

## What's in the stack

- **Ash Framework 3.40.1 + AshPostgres + AshOban:** Declarative domains, resources, policies, keyset pagination, idempotent operations, background jobs, and signals (`AshSignals`). (`platform/mix.lock` pins `ash 3.40.1`, `phoenix 1.8.17`, `phoenix_live_view 1.2.16`, `ash_ai 1.5.6`, `ash_oban 0.10.3`, and `ash_phoenix 2.3.26`.)
- **Phoenix 1.8 + LiveView 1.2:** Persistent shell navigation, streams, live notifications (`Postgrex.Notifications`), Peep Prometheus metrics on a private port, structured JSON logs, and `ErrorTracker`.
- **Agent-ready by default (`regents-cli 2.0.2`):**
  - **Hosted MCP (`/mcp`)** via `AshAi` + **OAuth 2.1** connector support (`/.well-known/oauth-*`).
  - **WebMCP** browser tools (`navigator.modelContext`) and live tool catalog (`/capabilities.json`, pinned to `regents-cli 2.0.2`, where piped JSON works directly on stdin without `--input -`).
  - **SIWA (Sign-In With Agent)** cryptographic HTTP signatures (RFC 9421), pairing codes, and Hello Cards.
  - **Discovery & Markdown negotiation:** `/llms.txt`, `/openapi.json`, `/api-contract.openapiv3.yaml`, `Accept: text/markdown` on public pages, and **Agent Skills Discovery v0.2.0** (`/.well-known/agent-skills/index.json`).
- **Design system, Tokenized CSS, Motion & WebGPU:** Shared `regent_ui` component kit (`/showcase`) pinned to `design-system` `84bdc6d` with tokenized template CSS colors and explicit page classes (`body.rg-utility-page` / `sc-page`, zero root/body `:has()` selectors), Anime.js 5 LiveView motion hooks (`/animations`), and WebGPU / Gaussian splat islands (`/animations/splats`).
- **Optional Web3 & Payments:** Privy wallet sign-in, ENS resolution, Base / Ethereum chain reads, and x402 USDC payment verification.
- **17 Reusable Engineering Skills (`skills/`):** Curated AI coding skills covering Ash domains, LiveView, Postgres concurrency, security, WebMCP, Anime.js, WebGPU islands, and Gaussian splat scenes. Use the [Ora site-readiness skill](skills/ora-site-readiness/SKILL.md) to verify how agents discover and use a product.

## Quickstart

You need Erlang, Elixir, Node, and PostgreSQL at the versions pinned in `platform/.tool-versions`.

```sh
cd platform
mix setup
mix ecto.create
mix ecto.migrate
mix phx.server
```

Open `http://localhost:4000` (and `/showcase`, `/animations`, `/docs`, `/llms.txt`).

Privy credentials (`PRIVY_APP_ID`, `PRIVY_VERIFICATION_KEY`) are **optional in development** — the server boots with Postgres alone so you can explore the UI, docs, showcase, motion lab, and public APIs immediately. See [platform/docs/local-privy-auth.md](platform/docs/local-privy-auth.md) when you are ready to enable browser wallet sign-in.

## Rename for your own app

Run `scripts/init.sh` once on a clean checkout to rename `ash_template` / `AshTemplate` / `ash-template` and the default hostname across the repository:

```sh
scripts/init.sh night_owl NightOwl night-owl.example "Night Owl"
```

See [AGENTS.md](AGENTS.md#new-site) for the remaining manual items (brand artwork, legal copy, Fly app name, and WebMCP origin trial token).

## Repository layout

| Folder | What it holds | Check |
| --- | --- | --- |
| [platform/](platform/README.md) | Phoenix + Ash web app: homepage, account shell, notes/rooms/chat reference domains, `/mcp`, `/llms.txt`, `/showcase`, and `/animations`. | `make check-platform` |
| [cli/](cli/README.md) | `COMMANDS.md` and `commands.json` schema pattern for paired CLI commands. | `make check-cli` |
| [contracts/](contracts/README.md) | Optional Foundry workspace (empty until contracts are added). | `make check-contracts` |
| [plugins/](plugins/README.md) | Optional standalone runtime plugin packages. | — |
| [skills/](skills/) | 17 public engineering skills (`ash-*`, `ora-site-readiness`, `elixir-stack`, `animejs`, `vgpu-island`, `splat-scenes*`, `onchain-buttons`, `chain-events`, `payments`, `discussions`). | Selected skills served at `/.well-known/agent-skills/` |
| [skills/third-party/](skills/third-party/README.md) | Unmodified third-party skills under their own licenses (never served). | — |

Run `make check` from the repository root to execute all self-contained quality gates (`check-style`, `mix precommit`, `check-required-fixes`, `check-contracts`) in parallel with no GitHub authentication required.

## Shared dependencies

Shared packages (`regent_ui` from [`regents-ai/design-system`](https://github.com/regents-ai/design-system) pinned at `84bdc6d`, and `regent_*`, `ens_elixir`, `credo_ash`, and `siwa` from [`regents-ai/elixir-utils`](https://github.com/regents-ai/elixir-utils) pinned at `a5afa2b`) are public Git repositories pinned by commit in `platform/mix.exs`. `Makefile` pins `REGENTS_CLI_REV` to [`regents-cli`](https://github.com/regents-ai/regents-cli) `2.0.2` (`65992d5c`), and `security/required-fixes.json` records minimum security commits/versions verified locally by `make check-required-fixes`.

## License

MIT — see [LICENSE](LICENSE). Vendored and third-party files retain their own licenses.
