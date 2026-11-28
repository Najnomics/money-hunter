# Blind candidates — 2023-05-juicebox

Pin `d4db5c245008`. Scope: `JBXBuybackDelegate.sol` only. Methodology-v0
families + four gates. Published report not read.

Executed: none (contest tests exist; no distinguishing test was added and run).

## C-01 `payParams`

- mechanism: `cross_function_state`
- root cause: `mintedAmount` and `reservedRate` are contract-wide mutexes.
  `payParams` is permissionless and writes them. A second `payParams` (nested
  call, or a later `didPay` after a standalone poke) makes `didPay` mint or
  account reserved tokens from another payer's quote.
- gates: G1 named; G2 mapped; G3 not executed; G4 not killed.

## C-02 `payParams`

- mechanism: `rounding`
- root cause: `_quote - (_quote * _slippage / SLIPPAGE_DENOMINATOR)` underflows
  when `_slippage > 10000`, reverting `pay`. A user-supplied slippage field
  can freeze the swap path for that call; at `== 10000` the min-out is 0 so
  the comparison always prefers swap with no protection.

## C-03 `_swap`

- mechanism: `accounting_conservation`
- root cause: After sending `_nonReservedToken` of the swapped project token
  to the beneficiary, `_swap` burns leftover, then `mintTokensOf` with
  `_tokenCount = _amountReceived` and `_useReservedRate = true`. If the
  controller treats `_tokenCount` as the beneficiary amount and mints extra
  reserved on top, reserved supply and this contract's burn loop do not
  conserve the swapped inventory.

## C-04 `uniswapV3SwapCallback`

- mechanism: `rounding`
- root cause: Input/output deltas are cast with `uint256(...)` / `uint256(-...)`.
  A zero-for-one mismatch or exact-output style callback with the opposite
  sign reverts or wraps, and slippage is checked on the decoded “received”
  side before WETH is deposited, so a malicious pool (if `pool` were ever
  mis-set) can force the wrap amount.
