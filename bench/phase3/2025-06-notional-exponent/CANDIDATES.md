# Blind candidates (improved methodology) — 2025-06-notional-exponent

Pin `82c87105f6b3`. Lending router enter/exit/liquidate + leftover shares.
Published report not read. Executed: none.

## C-01 `liquidate`

- mechanism: `liquidation`
- root cause: If `sharesToLiquidator == balanceBefore` the position is
  cleared even when leftover debt remains on the lending market. Comments
  admit new positions can inherit old debt. Partial liquidations that take
  all shares can orphan debt onto the next `enterPosition`.

## C-02 `enterPosition`

- mechanism: `cross_function_state`
- root cause: `CannotEnterPosition` only checks native `balanceOf`. After
  a full-share liquidation that left market debt, a new enter on the same
  router can attach to leftover borrow.

## C-03 `forceWithdraw`

- mechanism: `access_control`
- root cause: Anyone may `forceWithdraw` when `borrowed > maxBorrow`. That
  is intended for liquidators, but it is not bound to a subsequent
  `liquidate` in the same tx, so a third party can start a withdraw and
  change optionality of the queued exit (delayed-order family).

## C-04 `migratePosition`

- mechanism: `accounting_conservation`
- root cause: Borrow amount is `healthFactor` of the old router, deposit
  asset amount is 0. Flash-borrow enter can mint leftover inventory if the
  old router's debt token ≠ vault asset.

## C-05 `claimRewards`

- mechanism: `fee_conservation`
- root cause: Rewards are claimed against `balanceOfCollateral`. A
  liquidator who received native shares can claim the victim's accrued
  rewards if `claimAccountRewards` keys off current collateral only.
