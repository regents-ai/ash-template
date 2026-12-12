# Listing a page's wallet journeys

Identify each distinct on-chain action and its visible result. Cover shared wallet
states once, then focus on what differs between controls.

## 1. The page's controls

List every real control on the page: buttons, inputs, toggles, links that change state.
Mark which ones open the wallet and which transactions each one sends.

Example, Regents Stake: 9 controls; 4 open the wallet and send 6 kinds of transaction
(approve, stake, unstake, claim USDC, claim REGENT, claim and restake).

## 2. Wallet situations, written once

Use the relevant situations to verify each wallet flow without making live transfers.

| Group | Situation |
| --- | --- |
| Who is pressing | Signed out |
| | A wallet the signed-in account does not link is open (ignored: no switch note) |
| | No wallet is active in this tab |
| | The person switches to a second wallet linked to the same account (the figures move to it) |
| What the wallet does | A repeat press while the wallet is open |
| | Wrong network: switched, added, the switch declined, or the switch failed |
| | Declined |
| | No ETH for fees |
| | Sped up or cancelled in the wallet (the hash is replaced) |
| Wallet kind | Browser extension |
| | Hardware wallet behind an extension |
| | Phone wallet: the tab sleeps and the page reconnects; typed values come back, values held only on the server do not |
| | Smart wallet (Base app, Coinbase Smart Wallet): the transaction's sender is not the signer |
| | Safe: answers with a Safe transaction id, not a chain hash |
| After sending | Waiting, then done, and the figures on the page refresh |
| | A slow chain, then "Check again" |
| | A reload forgets the page's list of sent steps |
| | Sign-out while a step is on its way |

## 3. Per control, only what changes the outcome

For each control that opens the wallet, list only the cases that change what happens:

- typed values at their edges (empty, zero, more than the balance, too many decimals);
- approval states (none, too small, enough);
- contract states (paused, full, nothing to claim);
- who owns the result (staking or buying for someone else).

## 4. Beyond the buttons

- A screen reader reaches every control and hears every outcome.
- The page works at phone width.
- An agent can read the page's figures.
- An agent can take the same actions, from the same server-built steps.

## 5. Mark every row

| Mark | Meaning | Evidence |
| --- | --- | --- |
| Works | Seen working | The lab chain run that showed it |
| Not tried | The code reads right, not yet run | The file and line |
| Gap | Wrong or missing | What happens instead |

## Cases worth checking

Compare the [hook pattern](hook-pattern.md) and installed chain library with current
behavior before reporting a gap. Verify the active linked wallet is used. Check
smart-wallet and Safe transaction identity, fee refusals with different wording,
reverts with a known cause, and hashes the wallet replaces or cancels. Use local
examples. Never replay a pending transaction to test recovery.
