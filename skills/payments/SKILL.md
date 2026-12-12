---
name: payments
description: Integrate or review RegentPayments offers, wallet balances and Base USDC payments over x402. Use for pay buttons, HTTP and MCP purchases, paired-agent authority, recovery and fee forwarding.
---

# Payments

For a `RegentPayments` purchase, the payer signs the offered terms, USDC moves
from their wallet to the named wallet at most once, and the product applies the
paid effect once. This library uses Base mainnet and an x402 facilitator.
Preserve a product's separate settlement integrations.

“USDC Balance” means the connected account wallet's live Base USDC from
`RegentPayments.Balance.usdc_balance_atomic/1`. Keep contract commitments such as
Patchbay Offers escrow separate. Regents holds no prepaid balance. Do not add
Credits, top-ups or withdrawals. See `/showcase/funds` and the disabled sample
payment at `/showcase/payments`.

## Define the offer

Register one `RegentPayments.Offer` module per paid action. In `freeze/2` resolve
an authorized target and freeze its identity, amount in atomic units, destination
and customer-facing effect. Read these from the stored intent on every later
call. No page or agent can replace the terms. `AshTemplate.Payments.NotePin`
shows a paired agent paying 1 USDC for one specific note.

Run `carry_out/4` under the intent row lock. Write through the same repository
with a unique index on the effect's intent ID. Keep the effect safe to resume.
Insert durable Oban work in that transaction so it runs only after commit.
Otherwise defer external effects until after commit.

## Take the payment

- **Page.** Follow [wallet buttons](../onchain-buttons/SKILL.md). Resolve the
  account's `wallet_address` and `wallet_addresses` from its session.
  `RegentPayments.WalletPayment.pay/4` returns `{:review, intent, review}` with
  a single `RegentChain.Review` signature step for an active linked wallet.
  Submit `review_id` and signature to the same call. For
  `{:wallet_unavailable, id}` name the linked wallets to open. Every press
  reaches the wallet. Repeats sign the same authorization with one nonce per
  intent and wallet.
- **HTTP.** Use `RegentPayments.Purchase.prepare/3` then `execute/3`.
  For `{:payment_required, intent}` send `Purchase.terms/3` as the HTTP 402
  body. The signed `payment-signature` settles it. Use `on_offer/3` to find
  an existing purchase when a request repeats.
- **Hosted MCP.** Use `Purchase` with `RegentPayments.MCP`. The payment from
  `_meta` via `MCP.payment/1` must match `MCP.wallet/1`. A money-moving action
  without a payment needs `RegentPayments.WalletProof`.

Distinguish paid, still settling, expired, refused and unavailable in customer
language. For [WebMCP](../ash-webmcp/SKILL.md) preserve the tool's refusal shape.
**Never retry an uncertain settlement.** Keep facilitator retries off and leave
a timeout in `settlement_pending` for human reconciliation against the chain.
Checking status must never initiate a second payment.

## Protect paired agents

Verify SIWA and resolve the current pairing and canonical beneficiary before any
agent purchase, including hosted MCP. Use a server-resolved `role: :agent` actor
with `id` and `acting_agent_id` equal to the agent profile UUID,
`beneficiary_profile_id` set to the owner's profile UUID, `human_account_id`
set to the canonical positive integer account ID, verified `privy_user_id`,
lowercase `wallet_address` and original `pairing_id`. Never substitute the owner
or take authority from tool arguments.

Freeze authority with the terms. Lock the original active pairing at preparation
and initial settlement. Verify with the facilitator outside the transaction,
then recheck authority under lock. Revocation or re-pairing cannot authorize a
new settlement on the old pairing. Keep `__regent_payments_agent_authority` and
the full intent payload private, including during recovery.

Once authorized, the paid effect receives a `RegentPayments.CompletionActor`.
Check `AgentAuthority.completion_for?(actor, intent, expected_kind)` and bind the
action to that exact stored target. Preserve the original beneficiary and pairing.
This actor grants no owner access, private reads, new purchases or unrelated actions.

After unpairing, authenticate the original agent signer and use
`Purchase.complete(actor, intent_id)` only to finish an authorized purchase.
Accept no payment signature here. Return only intent ID, status and receipt.
Refuse legacy pending intents without a frozen wallet or receipt. For a person's
settled or applied intent, the original account must link the receipt's payer.
Never infer missing ownership or retry settlement.

## Configure the library

Check the pinned `elixir-utils/ash_components/payments` module docs against the
consuming app. Pin `regent_chain` from the same Git revision with `override: true`
to replace the sibling path. Start `RegentPayments.Supervisor` after the repo.

```elixir
# mix.exs
{:regent_payments, git: @elixir_utils, ref: @elixir_utils_ref, sparse: "ash_components/payments"}

# Application and runtime config
config :regent_payments,
  repo: MySite.Repo,
  ash_domains: [RegentPayments],
  site: "mysite",
  offers: [MySite.Payments.Tip],
  base_rpc_url: System.get_env("BASE_RPC_URL"),
  payment_chain: %{name: "Base", rpc_url: "https://mainnet.base.org"},
  wallet_proof: [name: "MySite", version: "1", endpoint: MySiteWeb.Endpoint]

config :regent_payments, RegentPayments.Facilitator,
  url: X402.Facilitator.Auth.CDP.facilitator_url(),
  auth: {X402.Facilitator.Auth.CDP, api_key_id: id, api_key_secret: secret}
```

Keep CDP credentials in deployment secrets. Never log them or provider URLs
that may contain keys. Scope rows in the shared `regent_payments` schema by
`site`. Shared migrations run separately from deploys via `bin/migrate-shared`
and `RegentPayments.Migrator.up/1` with explicit founder authority. Preserve
the protected `payment_intents` and `payment_receipts` records.

## Forward fees and verify

For a paid fix, `RegentPayments.FeeForward` moves the operator wallet's fee to
REGENT revenue staking through an exact-amount approval then a deposit, both
operator-signed. Lock the site's forward record to prevent duplicate forwarding.
On `:deposit_unknown` reconcile on chain before any further attempt.

Run `make check-required-fixes` for the template pin. Check repeated requests,
changed terms, revoked pairing, recovery and timeout handling with representative
local data. Confirm a single receipt and effect for a completed intent. Before
release a person verifies small real payments with Privy and an extension wallet.
Report any unverified cases. Real signing, money movement and staking require
explicit authorization.
