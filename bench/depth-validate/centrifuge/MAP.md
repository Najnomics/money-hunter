# MAP — 2023-09-centrifuge (pin `0048f73a0561`)

Blind. No published findings. Async ERC-4626 liquidity pools for Centrifuge
RWA tranches: lock on request, home-chain epoch, then collect.

## Modules

| Contract | Role |
|---|---|
| `LiquidityPool` | User-facing ERC-4626-shaped vault. Forwards share ERC-20 via ERC-2771. Holds `latestPrice` / `lastPriceUpdate`. |
| `InvestmentManager` | Orderbook, escrow locks, process deposit/mint/withdraw/redeem, gateway collect/decrease messages. |
| `PoolManager` | Pool/tranche/currency registry, LP deploy, inbound `handleTransfer*`, outbound burns. |
| `Gateway` | Message parse/dispatch. Incoming `onlyIncomingRouter`. Incoming+outgoing `pauseable` on `Root.paused()`. |
| `Root` | Instant pause; delayed `scheduleRely` / public `executeScheduledRely`; `relyContract`/`denyContract`. |
| `Escrow` | Pooled token bag. Wards `approve` spenders. |
| `UserEscrow` | Per-`(token,destination)` balances. `transferOut` only to destination or infinite allowance. |
| `RestrictionManager` | ERC-1404: `members[user] = validUntil`. Checks **destination** only. |
| `TrancheToken` | Restricted ERC-20; LPs are trusted forwarders. |
| `ERC20` | Currency + share base; permit; mint/burn auth. |
| `PauseAdmin` / `DelayedAdmin` | Pauser set vs ward pause/unpause/schedule. |
| `AxelarRouter` | Incoming `execute` after Axelar validate; outgoing `send`. |
| Factories | Deterministic tranche token + LP deploy. |

## Roles

- `wards` (Auth): file, mint/burn shares, escrow approve, admin pause, gateway router set.
- `Root` is a ward on deployed cores. `relyContract` is god-mode after delay.
- `onlyGateway` on IM/PM inbound handlers.
- `LiquidityPool.withApproval(owner)`: **`msg.sender == owner` only** (not ERC-20 allowance).
- `PauseAdmin.pausers` vs `DelayedAdmin` wards.
- Investors: restriction members until `validUntil`.

## State

- `InvestmentManager.orderbook[user][liquidityPool]`: `maxDeposit`, `maxMint`, `maxWithdraw`, `maxRedeem`.
- `LiquidityPool.latestPrice`, `lastPriceUpdate` (timestamp written, **not read** by converters).
- `UserEscrow.destinations[token][destination]`.
- `RestrictionManager.members[user]`.
- `Gateway.incomingRouters`, `outgoingRouter`.
- `Root.paused`, `schedule[target]`, `delay`.
- `PoolManager` pool/tranche maps, `currencyIdToAddress`.

## Value flows

1. **Invest.** `requestDeposit` / `requestDepositWithPermit` → `transferFrom` currency user → escrow → `increaseInvestOrder`. After epoch: `handleExecutedCollectInvest` credits orderbook and **mints shares to escrow**. `deposit`/`mint`/`collectDeposit` move shares escrow → user.
2. **Redeem.** `requestRedeem` locks shares in escrow. Collect burns escrow shares, `transferIn` currency to UserEscrow for user. `withdraw`/`redeem` `transferOut` to receiver.
3. **Decrease.** Gateway messages; payout from escrow / share transfer back.
4. **Cross-domain.** `PoolManager.transfer*` lock/burn then gateway send. Inbound `handleTransfer` pulls **escrow** to recipient; `handleTransferTrancheTokens` **mints**.
5. **Pause.** Gateway in/out blocked. LP `deposit`/`mint`/`withdraw`/`redeem`/`transfer*` do **not** read `Root.paused`.

## Invariants (falsifiable)

- I1: Only the owner (or a ward — not implemented as ERC-20 spender) may request or decrease orders for `owner`.
- I2: Collecting fulfilled invest/redeem credits **that user’s** orderbook; payout tokens cannot be redirected to an unprivileged caller.
- I3: Converters that expose a price must refuse stale `latestPrice` if `lastPriceUpdate` is the freshness signal.
- I4: Pause stops user value movement, not only the message bus.
- I5: Escrow outflows bind to a locked receipt, not an arbitrary leftover balance.
- I6: Packed messages: write stride equals read width; 20-byte addresses vs 32-byte slots.
- I7: Mapping writes keyed by external ids only into empty slots (pool/tranche/currency).
- I8: Token `transferFrom`/`transfer` honor empty vs false return data.
- I9: Permit paths have the same owner binding as the non-permit twins.
- I10: Each public mutator that shares a helper is its own row (deposit vs mint vs collectDeposit).

## Public/external mutators (every one is a review row)

### LiquidityPool

`file`, `deposit`, `mint` (shares,receiver), `withdraw`, `redeem`, `requestDeposit`, `requestDepositWithPermit`, `requestRedeem`, `requestRedeemWithPermit`, `decreaseDepositRequest`, `decreaseRedeemRequest`, `collectDeposit`, `collectRedeem`, `transferFrom`, `transfer`, `approve`, `mint` (auth to share), `burn`, `updatePrice`.

### InvestmentManager

`file`, `requestDeposit`, `requestRedeem`, `decreaseDepositRequest`, `decreaseRedeemRequest`, `collectDeposit`, `collectRedeem`, `updateTrancheTokenPrice`, `handleExecutedCollectInvest`, `handleExecutedCollectRedeem`, `handleExecutedDecreaseInvestOrder`, `handleExecutedDecreaseRedeemOrder`, `processDeposit`, `processMint`, `processRedeem`, `processWithdraw`.

### PoolManager

`file`, `transfer`, `transferTrancheTokensToCentrifuge`, `transferTrancheTokensToEVM`, `addPool`, `allowPoolCurrency`, `addTranche`, `updateTrancheTokenMetadata`, `updateMember`, `addCurrency`, `handleTransfer`, `handleTransferTrancheTokens`, `deployTranche`, `deployLiquidityPool`.

### Gateway

`file`, `addIncomingRouter`, `removeIncomingRouter`, `updateOutgoingRouter`, `transferTrancheTokensToCentrifuge`, `transferTrancheTokensToEVM`, `transfer`, `increaseInvestOrder`, `decreaseInvestOrder`, `increaseRedeemOrder`, `decreaseRedeemOrder`, `collectInvest`, `collectRedeem`, `cancelInvestOrder`, `cancelRedeemOrder`, `handle`.

### Root / admins / escrow / token / routers / factories

Root: `file`, `pause`, `unpause`, `scheduleRely`, `cancelRely`, `executeScheduledRely`, `relyContract`, `denyContract`.
PauseAdmin: `addPauser`, `removePauser`, `pause`.
DelayedAdmin: `pause`, `unpause`, `scheduleRely`, `cancelRely`.
Escrow: `approve`.
UserEscrow: `transferIn`, `transferOut`.
RestrictionManager: `updateMember`, `updateMembers`.
ERC20: `rely`/`deny`/`file`, `transfer`, `transferFrom`, `approve`, `increaseAllowance`, `decreaseAllowance`, `mint`, `burn`, `permit` (two overloads).
TrancheToken: `file`, `addLiquidityPool`, `removeLiquidityPool`, plus ERC20 overrides.
AxelarRouter: `file`, `execute`, `send`.
Factories: `newLiquidityPool`, `newTrancheToken`.
Auth: `rely`, `deny`.
