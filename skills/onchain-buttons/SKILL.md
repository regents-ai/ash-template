---
name: onchain-buttons
description: Implement or review Phoenix LiveView controls that ask Privy wallets for transactions or typed signatures. Covers repeat presses, linked wallets, network switching, approvals, reconnects and receipt checks.
---

# On-chain buttons

Every eligible press reaches the wallet independently, including a second press
while the first is pending. The server builds and verifies a step for the displayed
record, chain and authenticated signer. The wallet decides whether to sign. A
duplicate, rejection or revert is a possible outcome to show.

## Choose the wallet

Derive linked wallets on the server with `AccessContext.linked_wallets/1` from
`wallet_address` and `wallet_addresses`. Treat the browser's active address as
a selection only. See [wallet selection](references/hook-pattern.md#which-wallet-sends).

| Session | Display and press |
| --- | --- |
| Signed out (`nil` links) | Show the active wallet's figures. First press opens Privy sign-in. |
| Signed in, linked wallet active | Show its figures and build the review for it. |
| Signed in, no eligible wallet active | Show the session wallet immediately. Ignore unrelated wallets. Send nothing and name the account's wallets to open. Avoid sign-in, connect or switch-wallet prompts. |

On sign-out disconnect every Privy wallet. Agents sign with their own keys.
[Value transfer](../ash-stack/references/regent-integration.md#wallet-actions)
must be user-signed, operator-signed or contract-defined.

## Prepare the review

[Build steps on the server](references/hook-pattern.md#the-server-builds-the-steps),
including calldata, `from`, recipient, owner or payer, and any signing domain.
Refresh the review when inputs, signer or chain change and before deadlines
expire. For a batch, check each item's state at `latest`, omit only items certain
to revert the call and say which were omitted and why.

**Disable a transaction only when the server's read at `latest` proves it will fail.**
Keep the button visible with a short reason such as “144/144 Keys sold” or
“Approve first”. Restore it when the state changes. Pending status, repeated
presses and possible reverts never qualify.

Use a separate [approval](references/hook-pattern.md#approvals) for exactly the
required amount. Show the next action as soon as approval is sent. Apply the
same chain-state rule to it. Size both buttons alike. A confirmed Approve turns
grey with a green border and stays pressable.

## Handle each press

- Use a [hook click listener](references/hook-pattern.md#markup) on
  `data-onchain-step` outside `phx-submit` forms.
  `phx-click` can drop repeats and forms disable buttons in flight. Mark progress
  with `data-awaiting-wallet` and CSS. Animate only `data-press-label`. Never
  hide, debounce, queue, serialize or merge presses or block pointer events.
- Use the held review immediately. For a step requiring current form values,
  send `prepare_and_send` with the marked inputs and active wallet per press.
  The browser never encodes the call.
- On the wrong network, ask Privy's `switchChain` on [each press](references/hook-pattern.md#a-press).
  Configure `defaultChain` and `supportedChains` in `privy_bridge.tsx`. On success submit
  the original step to the active wallet with its `chainId` or typed-data domain.
  Do not recheck the chain or signer in the browser or rewrite the addresses
  after switching. A declined switch (`switch_declined`) or other failure
  (`network_mismatch`) sends nothing. Explain how to retry.
- Report the wallet's hash, signature or reason against the originating review.
  Match DOM ids in `handleEvent` because all hooks hear `push_event`.
  [From `disconnected` until `reconnected`](references/hook-pattern.md#a-stale-page),
  held steps still reach the wallet but their answers cannot be reported. A step needing
  the server sends nothing. Show the appropriate notice, discard stale reviews
  on rejoin and report the active wallet again. Never replay a press or answer.

## Verify the result

Use `OnchainSteps` for bounded receipt reads at `latest` every 250 ms. Verify
sender, target and calldata against the review. For signatures verify the
server's typed data. Keep pending, confirmed and reverted outcomes distinct.
After the read limit offer “Check again”. Use [customer wording](references/hook-pattern.md#outcomes-and-words)
and keep errors visible. Never persist or restore pending transactions.
Use [chain events](../chain-events/SKILL.md) for history and
[payments](../payments/SKILL.md) for USDC settlement.

Exercise the page's [wallet journeys](references/journeys.md) on a lab chain
using the [workshop](references/hook-pattern.md#checks) at `/showcase/onchain`.
Confirm two rapid presses make two wallet requests. Include unlinked wallets,
switch refusal, stale pages and reloads. Record observed results and gaps by
control. Real Privy and extension-wallet checks require a person before release.
Report these separately and never sign or move funds without explicit authority.
[Earlier implementations](references/sites-today.md) may differ from these rules.
