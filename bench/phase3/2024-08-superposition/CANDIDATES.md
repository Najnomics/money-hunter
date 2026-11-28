# Blind candidates — 2024-08-superposition

Pin `d913ae022558`. In-scope Solidity + Stylus AMM. Methodology-v0.
Published report not read. Executed: none (Stylus; no local forge target).

## C-01 `_onTransferReceived`

- mechanism: `access_control`
- root cause: `safeTransferFrom` requires
  `data != IERC721TokenReceiver.onERC721Received.selector`. ERC-721 requires
  the opposite equality. Compliant receivers revert; non-compliant contracts
  that return a garbage selector accept the NFT. Positions can be pushed to
  a contract that cannot safely hold them, or safe-transfer to a wallet
  contract is DoS'd.

## C-02 `swapIn32502CA71`

- mechanism: `oracle_price`
- root cause: The Solidity wrapper calls `swap904369BE` with `zeroForOne=true`
  and `priceLimit = type(uint256).max`. The Stylus two-hop path uses
  `MIN_SQRT_RATIO + 1` for the same direction. A max limit on a
  zero-for-one swap is the wrong bound (price must fall), so the helper can
  revert for every swap-in or skip the AMM's intended limit check.

## C-03 `swapInPermit2CEAAB576`

- mechanism: `oracle_price`
- root cause: Same max `priceLimit` + `zeroForOne=true` as C-02, on the
  Permit2 entry. A signed swap-in inherits the broken bound.

## C-04 `_doMixSwap` (N/A)

Skipped — not in this repo.

## C-05 `swapOut5E08A399`

- mechanism: `rounding`
- root cause: `swapOut` passes `int256(amountIn)` as the AMM `amount` with
  `zeroForOne=false` but still names the argument `amountIn`. If the Stylus
  `swap` treats a positive amount as exact-in of token0/1 depending on
  direction, users who wanted exact-out of the shared asset can over-pay
  without a matching `minOut` on the input side (`minOut` is checked on
  `swapAmountOut` only, and not negated like `swapIn`).
