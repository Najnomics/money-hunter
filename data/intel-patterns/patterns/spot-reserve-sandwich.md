# Spot-reserve reads are sandwichable

Family: `spot-reserve-sandwich`

A helper that sizes a swap, gas buy, or conversion from **current** AMM
reserves (`getAmountsIn` / `getReserves` / spot `balanceOf` of a pair)
without a TWAP, committed quote, or user min/max is sandwichable. Dust
balances at a CREATE2 pair address can also fake “the pool exists” and
force a path that is not a pair.

Probe:

- move reserves between quote and swap in one bundle
- donate dust of both tokens to the predicted pair address and show the
  path selector flips
- leftover of the quote asset making a post-swap `balanceOf >= needed`
  check pass without this hop producing the quote asset
