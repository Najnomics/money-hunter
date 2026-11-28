# Blind candidates — 2024-02-wise-lending

Pin `958f754da50a`. Lending, shares, liquidation, oracle hub. Methodology-v0.
Published report not read. Executed: none.

## C-01 `calculateLendingShares`

- mechanism: `rounding`
- root cause: `_calculateShares` does `_product / _pseudo - 1` when
  `_maxSharePrice` is false. If `_product < _pseudo` (tiny deposit, or
  `totalDepositShares == 0` first deposit), the subtraction underflows and
  the pool freezes. The `+ 1` branch on the other side systematically
  over-credits shares.

## C-02 `calculateBorrowShares`

- mechanism: `rounding`
- root cause: Same `- 1` / `+ 1` share conversion as C-01 on the borrow
  pseudo totals. A dust borrow or empty pool reverts; the rounding direction
  favors the user or the protocol depending on the `_maxSharePrice` flag
  chosen by the caller.

## C-03 `liquidatePartiallyFromTokens`

- mechanism: `liquidation`
- root cause: Payback token and receive token are independent. Incentive is
  `baseRewardLiquidation` plus ETH fee caps, not a conservation check that
  seized collateral value ≤ repaid debt × (1 + bonus). A liquidator can
  repay a cheap-share token and receive a different pool's collateral.

## C-04 `latestRoundData` (OracleHelper)

- mechanism: `oracle_price`
- root cause: Heartbeat checks sample recent round ids, but a feed can still
  be used from `latestRoundData` when sequencer uptime is not required on
  every pricing path. A stale round that is inside the stored heartbeat
  window after an L2 sequencer outage prices liquidations.

## C-05 `depositExactAmount`

- mechanism: `accounting_conservation`
- root cause: Share mint uses `calculateLendingShares` against
  `pseudoTotalPool`. If `pseudoTotalPool` includes unsettled fees or a
  donation to the token balance that is later skimmed, an unrelated depositor
  transacts at a wrong share price (refundable-receipt family).
