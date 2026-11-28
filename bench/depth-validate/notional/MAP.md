# MAP — 2025-06-notional-exponent (pin `82c87105f6b3`)

Blind. Leveraged yield vaults: borrow via Morpho, collateral is vault
shares. Strategies: staking (Pendle PT, etc.) and single-sided LP
(Curve/Convex). Async withdraw managers for cooldown tokens.

## Modules

| Contract | Role |
|---|---|
| `AbstractYieldStrategy` | ERC-20 vault shares; mint/burn via lending router; fees; transients `t_CurrentAccount`, `t_AllowTransfer_*`; Morpho oracle `price()`. |
| `MorphoLendingRouter` / `AbstractLendingRouter` | enter/exit/migrate/liquidate/withdraw/forceWithdraw; Morpho flash/repay/liquidate callbacks. |
| `AddressRegistry` | upgrade/pause/fee admins; lending routers; whitelisted vaults; per-account `VaultPosition`. |
| `TimelockUpgradeableProxy` | 7-day upgrade; pause + selector whitelist. |
| `AbstractStakingStrategy` / `PendlePT*` | Stake borrowed asset to PT; convertToAssets uses pending-withdraw value when `t_CurrentAccount` set. |
| `AbstractSingleSidedLP` / `CurveConvex2Token` | LP join/exit; LP lib delegatecall; spot vs oracle band. |
| `AbstractWithdrawRequestManager` + Ethena/EtherFi/Dinero/Origin/Generic* | Initiate/finalize/tokenize withdraws; cloned cooldown holders. |
| `AbstractRewardManager` / `ConvexRewardManager` / `RewardManagerMixin` | Emissions; claim; post-liquidation reward index. |
| `AbstractCustomOracle` / `PendlePTOracle` / `Curve2TokenOracle` | TradingModule-priced oracles; sequencer grace; LP spot-vs-oracle. |
| `TokenUtils` | USDT-style empty return = success. |

## Roles

- `upgradeAdmin`: routers, vault whitelist, WRM, reward tokens, proxy upgrades after delay.
- `pauseAdmin`: pause/unpause/whitelistSelectors. Must not skip timelock.
- `feeReceiver`: `collectFees`.
- Whitelisted lending routers: mint/burn/allowTransfer/initiateWithdraw.
- Operators: `setApproval` on router (`msg.sender != onBehalf`).
- Liquidator: no existing `VaultPosition` on that vault.

## State

- `accountPositions[account][vault]`: lendingRouter, lastEntryTime (5-min exit cooldown).
- Vault: `s_escrowedShares`, `s_accruedFeesInYieldToken`, share ERC-20.
- Morpho market params per vault (irm/lltv immutable once set).
- WRM: `s_accountWithdrawRequest[vault][account]`, tokenized request totals.
- Transients must be cleared after each router action (Q&A).

## Value flows

1. **Enter.** Pull margin from `msg.sender` (not `onBehalf`). Flash-borrow asset, `mintShares` (shares minted to user then transferred to router, supplied as Morpho collateral), Morpho `borrow` to repay flash.
2. **Exit.** Cooldown. Repay via Morpho callback; redeem shares; profit to `receiver`.
3. **Migrate.** Health-factor borrow amount; `_enterPosition` with `migrateFrom`; repay from new router.
4. **Liquidate.** `preLiquidation` allow-transfer → Morpho.liquidate → `postLiquidation` native shares to liquidator. Clear position only if `sharesToLiquidator == balanceBefore`.
5. **Withdraw request.** Entire balance escrowed; yield tokens to WRM; later finalize/redeem; tokenize on liquidation.
6. **Fees.** Exponential decay on user-held yield; `collectFees` public to feeReceiver.

## Invariants

- I1: Native share balance XOR one lending-router position.
- I2: Withdraw request is full balance; cannot increase after.
- I3: Escrowed shares do not accrue fees/rewards.
- I4: Share transfers only via `t_AllowTransfer_*` (whitelisted router).
- I5: Transients cleared after each router action.
- I6: Morpho leftover (shares or debt) after liquidate/exit cannot sit on the router for the next user.
- I7: `msg.value` on allocate paths equals allocator fees.
- I8: Packed/tokenized withdraw: write stride vs share/yield split; slot-empty on `_to` request id.
- I9: Token returns: empty vs false (USDT in scope).
- I10: LP spot reserves sandwichable unless band-checked (oracle vs spot).
- I11: Each public mutator that shares `_enterPosition` / `_liquidate` / `_initiateWithdraw` is its own row.

## Public/external mutators (review rows)

**Router:** `setApproval`, `enterPosition`, `migratePosition`, `allocateAndEnterPosition`, `allocateAndMigratePosition`, `exitPosition`, `liquidate`, `initiateWithdraw`, `forceWithdraw`, `claimRewards`, `initializeMarket`, `onMorphoFlashLoan`, `onMorphoRepay`, `onMorphoLiquidate`.

**Vault:** `collectFees`, `clearCurrentAccount`, `mintShares`, `burnShares`, `allowTransfer`, `preLiquidation`, `postLiquidation`, `redeemNative`, `initiateWithdraw`, `initiateWithdrawNative`, `price(address)`, `transfer`/`transferFrom`/`approve` (ERC-20), `initialize`.

**Registry:** `transfer*`/`accept*` admins, `setWithdrawRequestManager`, `setWhitelistedVault`, `setLendingRouter`, `setPosition`, `clearPosition`, `initialize`.

**Proxy:** `initiateUpgrade`, `executeUpgrade`, `pause`, `unpause`, `whitelistSelectors`.

**WRM:** `setApprovedVault`, `stakeTokens`, `initiateWithdraw`, `finalizeAndRedeemWithdrawRequest`, `finalizeRequestManual`, `tokenizeWithdrawRequest`, `rescueTokens`.

**Cooldown holder:** `rescueTokens`, `startCooldown`, `stopCooldown`, `finalizeCooldown`.

**Rewards:** `migrateRewardPool`, `claimRewardTokens`.

**LP:** `checkReentrancyContext`, `initialApproveTokens`, `transferYieldTokenToOwner`.
