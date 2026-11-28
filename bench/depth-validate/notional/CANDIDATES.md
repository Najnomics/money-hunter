# Confirmed candidates — 2025-06-notional-exponent (depth-validate, blind)

Pin `82c87105f6b32bb362d7523356f235b5b07509f9`. Tests run on `/tmp/notional-contest/notional-v4`
with `forge test --match-contract DepthValidateTest --no-dynamic-test-linking`.
Local AddressRegistry + MockYieldStrategy (no mainnet Morpho fork). Published
findings not read.

**Rule:** only rows with a **passing** distinguishing test are confirmed.
Controls that show an invariant holds are omitted.

```
Ran 6 tests for tests/DepthValidate.t.sol:DepthValidateTest
[PASS] test_EnterBlockedWhenNativeBalance
[PASS] test_ExecuteUpgradeBeforeDelayReverts
[PASS] test_LiquidateLeavesSharesOnRouter
[PASS] test_NativeShareTransferUnauthorized
[PASS] test_ProxyPauseBlocksFallback
[PASS] test_TokenizeWithdrawRequestRoundsDown
Suite result: ok. 6 passed
```

`test_EnterBlockedWhenNativeBalance`, `test_NativeShareTransferUnauthorized`,
`test_ExecuteUpgradeBeforeDelayReverts`, and `test_ProxyPauseBlocksFallback`
are controls (I1 / allow-transfer / 7-day delay / pause whitelist).

## C-N01 `liquidate`

- mechanism: `liquidation`
- function: `liquidate` ( Morpho path via `preLiquidation` / `postLiquidation` )
- test: `test_LiquidateLeavesSharesOnRouter`
- status: **confirmed**
- root cause: `preLiquidation` allows a pull of `sharesToLiquidate`. Morpho
  (here simulated) may return a smaller `sharesToLiquidator`.
  `postLiquidation` forwards only that smaller amount. Remainder stays on the
  lending router. `clearPosition` runs only when `sharesToLiquidator ==
  balanceBefore`, so leftover inventory is not returned to the borrower.

## C-N02 `tokenizeWithdrawRequest`

- mechanism: `rounding`
- function: `tokenizeWithdrawRequest`
- test: `test_TokenizeWithdrawRequestRoundsDown`
- status: **confirmed**
- root cause: `yieldTokenAmount * sharesAmount / sharesAmount` truncates.
  Tokenizing 1 of 3 shares of 100 yield units credits 33 and leaves 67, not
  33.333. Dust stays with `_from` (or is stranded across tokenizations).
