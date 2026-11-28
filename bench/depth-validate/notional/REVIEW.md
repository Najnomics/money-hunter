# Per-mutator review — 2025-06-notional-exponent (pin `82c87105f6b3`)

Checklist per `docs/DEPTH.md`. Shared helpers get **one row per public
caller**. Blind.

## MorphoLendingRouter / AbstractLendingRouter

| Mutator | Shared helper | Notes | Verdict |
|---|---|---|---|
| `enterPosition` | `_enterPosition` | Pulls asset from **msg.sender**. Reverts if native `balanceOf(onBehalf)>0`. Flash path leftover on router if mint uses less than `assets+deposit`. | **H** accounting_conservation leftover flash inventory |
| `allocateAndEnterPosition` | `_allocate` then `enterPosition` | **Own row.** `payable`; `msg.value == sum(feeAmount)`. Unbound `msg.value` if check skipped on empty alloc. | **H** native-value-binding |
| `migratePosition` | `_enterPosition` | Borrow amount from `healthFactor`. Own row vs enter. | **H** leftover if migrateFrom repay ≠ flash |
| `allocateAndMigratePosition` | `_allocate` + migrate | Own row. | **H** native-value-binding |
| `exitPosition` | `_exitWithRepay` / `_redeemShares` | Cooldown. Receiver can be migrate router. Profit to receiver. | **H** leftover on router after repay callback |
| `liquidate` | `_liquidate` → Morpho | Liquidator cannot have a position. `preLiquidation` allow-transfer of `sharesToLiquidate`. Morpho may seize **≠** requested. `postLiquidation` moves `sharesToLiquidator`. Position cleared only if `sharesToLiquidator == balanceBefore`. Leftover collateral/debt on Morpho or shares stuck on router. | **H** liquidation leftover |
| `initiateWithdraw` | `_initiateWithdraw` | Authorized. Entire collateral. | N if full-balance enforced |
| `forceWithdraw` | `_initiateWithdraw` | **Anyone** if `borrowed > maxBorrow`. Own row. Intended keeper. | N (auth by HF) |
| `claimRewards` | vault claim | msg.sender collateral. | N |
| `setApproval` | — | Cannot approve self. | N |
| `initializeMarket` | — | upgradeAdmin; slot-empty irm/lltv. | N |
| `onMorphoFlashLoan` | `_enterOrMigrate` | `only Morpho`. Approves flash amount. Leftover deposit+borrow on router if mint shorter. | **H** accounting_conservation (supports enter) |
| `onMorphoRepay` | `_redeemShares` | If `assetsWithdrawn < assetToRepay` reverts **after** redeem. If migrate, pulls from receiver. | **H** ordering |
| `onMorphoLiquidate` | — | `safeTransferFrom(liquidator, this, repaidAssets)`. USDT empty return via OZ SafeERC20. | N token-return if SafeERC20 used |

## AbstractYieldStrategy

| Mutator | Notes | Verdict |
|---|---|---|
| `mintShares` | onlyLendingRouter. Pending withdraw blocks. Transfers shares to router via allow-transfer. | N |
| `burnShares` | Sends **all** withdrawn assets to router. | leftover if extra asset on vault |
| `allowTransfer` | Sets transients; `setCurrentAccount`. Reuse if not cleared. | **H** cross_function_state |
| `preLiquidation` / `postLiquidation` | Own rows. post transfers `sharesToLiquidator` from router to liquidator; leftover stays on router. | **H** liquidation |
| `redeemNative` | Full native burn; no current-account. | N |
| `initiateWithdraw` | Router; `_withdraw` entire `sharesHeld`. | N |
| `initiateWithdrawNative` | **Own row.** Entire native balance. | N |
| `collectFees` | Public. | N (pays feeReceiver) |
| `clearCurrentAccount` | onlyLendingRouter. | N |
| `price(address)` | **Unauthenticated write** of `t_CurrentAccount` around `convertToAssets` (staking uses it for pending-withdraw value). Restored after. Oracle callback reentrancy could observe foreign account. | **H** reentrancy_ordering / oracle_price |
| `price()` view | convertToAssets * scale; TradingModule. | **H** oracle_price stale if TM freshness bypassed |
| ERC-20 `transfer*` | `_update` requires allow-transfer for non-mint/burn. Native shares frozen. | N |

## Registry / proxy

| Mutator | Notes | Verdict |
|---|---|---|
| `setPosition` / `clearPosition` | only lending router; whitelist vault; cannot switch router. | N |
| `setLendingRouter` / `setWhitelistedVault` | upgradeAdmin. | N |
| `executeUpgrade` | upgradeAdmin **and** delay. Calldata post-hook. | N if delay holds |
| `pause` / `unpause` / `whitelistSelectors` | pauseAdmin. Implementation not paused — satellite if users call impl. | **H** cross_function_state if impl usable |
| admin transfers | two-step. | N |

## WRM / tokenize / cooldown

| Mutator | Notes | Verdict |
|---|---|---|
| `initiateWithdraw` | Slot-empty: reverts ExistingWithdrawRequest. | N |
| `tokenizeWithdrawRequest` | Partial: `yield = yield * shares / sharesAmount` **down**. Dust stays with `_from`. `_to` cannot override different requestId. | **H** rounding |
| `finalizeAndRedeemWithdrawRequest` | Partial withdraw scales tokens; require exact yield on full. | **H** rounding |
| `finalizeRequestManual` | Anyone; does not transfer tokens (held until vault). | N |
| `stakeTokens` | leftover yield on WRM if mint > expected. | **H** accounting_conservation |
| `rescueTokens` | onlyOwner. | N |
| holder `start/stop/finalizeCooldown` | onlyManager. | N |

## Oracles / LP / rewards / Pendle

| Mutator | Notes | Verdict |
|---|---|---|
| LP `_calculateLPTokenValue` (via oracle latestRoundData) | Spot vs oracle band — sandwich blocked if band tight. Spot still used for claims after check. | N if band live |
| `PendlePTOracle` | TWAP duration; constructor requires cardinality. `latestAnswer` **skips sequencer check** (`_calculateBaseToQuote` only); `latestRoundData` checks sequencer. | **H** oracle_price |
| `PendlePT._mintYieldTokens` | Trades via TM then Pendle. Slippage minPurchase. Expired PT blocked. | N |
| `checkReentrancyContext` | LP. | N |
| `claimRewardTokens` / `migrateRewardPool` | admin/user. Escrowed shares + rewards: mixin `sharesInEscrow`. | **H** if escrowed still indexed |

## Plausible to execute (local, no mainnet Morpho)

1. `liquidate` leftover shares on router when Morpho-returned amount < pulled.
2. Native share `transfer` reverts without allow-transfer.
3. `enterPosition` blocked if native balance (I1).
4. Proxy `pause` vs implementation.
5. `executeUpgrade` before delay.
6. `tokenizeWithdrawRequest` round-down (if WRM mock).
7. `price(address)` sets/restores current account (control + reentrancy note).
8. `allocateAndEnterPosition` msg.value mismatch.

Do not skip `allocateAndEnterPosition` because `enterPosition` was already reviewed.
