# Blind candidates (methodology-v0) — 2023-09-centrifuge

Pin `0048f73a0561`. LiquidityPool + InvestmentManager. Old six families.
Published report not read. Executed: none.

## C-01 `deposit`

- mechanism: `access_control`
- root cause: `deposit` / `mint` have no `withApproval`. Anyone can call
  `processDeposit(receiver, assets)` and collect another user's epoch
  fulfillment (or mint into an arbitrary receiver). The mint path even has
  the owner check commented out.

## C-02 `convertToShares`

- mechanism: `oracle_price`
- root cause: Preview and convert use `latestPrice` / last epoch from
  Centrifuge with no on-chain staleness gate on `lastPriceUpdate`. A stale
  watermark prices requests that settle later.

## C-03 `requestRedeem`

- mechanism: `delayed_optionality`
- root cause: Shares lock in escrow at request. `decreaseRedeemRequest`
  after the epoch price is public can shrink a filled order (family 4:
  cancel/decrease after the print).

## C-04 `requestDeposit`

- mechanism: `accounting_conservation`
- root cause: Currency is locked in escrow at request while `totalAssets`
  / share price still move with later NAV messages. A reclaimable locked
  deposit sits in the NAV path used by unrelated converters (family 1).
