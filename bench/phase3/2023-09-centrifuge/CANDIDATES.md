# Blind candidates (improved methodology) — 2023-09-centrifuge

Pin `0048f73a0561`. Extra hunts: satellite pause, leftover escrow, packed
gateway messages, empty-pool. Published report not read. Executed: none.

## C-01 `deposit`

- mechanism: `access_control`
- root cause: `deposit`/`mint` omit `withApproval`; anyone can collect
  another user's fulfilled epoch. Mint's owner check is commented out.

## C-02 `convertToShares`

- mechanism: `oracle_price`
- root cause: Converts use last Centrifuge price with no `lastPriceUpdate`
  staleness/sequencer gate.

## C-03 `requestRedeem`

- mechanism: `delayed_optionality`
- root cause: `decreaseRedeemRequest` after the epoch price is public can
  shrink a committed redeem.

## C-04 `requestDeposit`

- mechanism: `accounting_conservation`
- root cause: Locked escrow currency can sit in NAV while converters run
  (reclaimable receipt).

## C-05 `handleTransfer`

- mechanism: `accounting_conservation`
- root cause: Gateway `handleTransfer` credits `amount` of `currency` from
  a packed message without binding to a leftover escrow pull. A forged or
  replayed message (if onlyGateway is weaker than assumed) mints leftover.

## C-06 `requestDepositWithPermit`

- mechanism: `access_control`
- root cause: No `withApproval`; permit spender is `investmentManager`.
  Anyone who sees a permit can lock the owner's currency into a deposit
  they did not intend (satellite of the pool while the owner is not in
  the tx).
