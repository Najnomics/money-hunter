# Phase 3 tune-test baseline (full review)

Candidates were committed in `4dc6697` before this fetch. Metric is
`bench/RUBRIC.md` (same function and same mechanism). Executed-confirmed is 0.

| Contest | Matched / n | FP | Executed |
|---|---:|---:|---:|
| 2024-08-superposition | 0/19 | 5 | 0 |
| 2023-07-lens | 0/11 | 4 | 0 |
| 2023-05-juicebox | 0/3 | 4 | 0 |
| 2025-05-dodo-cross-chain-dex | 0/17 | 5 | 0 |
| 2024-02-wise-lending | 0/22 | 5 | 0 |
| **tune-test total** | **0/72 (0.000)** | **23** | **0** |

## Near misses (same function, wrong class or hashed name)

These are **not** counted. They show reasoning/taxonomy gaps, not hidden credit.

- Superposition M-01 names `_onTransferReceived`; candidate C-01 used
  `access_control` while the report text classified as `cross_function_state`
  (“does not work as intended”).
- Superposition H-07 names `swapOut`; candidate used `swapOut5E08A399`.
- Lens M-02 names `tryMigrate`; candidate C-01 used `cross_function_state`
  while the report body hit `reentrancy_ordering`.
- Lens M-04 is unfollow-via-FollowNFT while paused; candidate C-03 named
  `removeFollower` and the title named the contract, not the function.
- Dodo M-3 names `onCall` with no mechanism class on the title; candidate
  C-03 was `accounting_conservation`.

## Miss themes (reasoning gaps)

1. **Cross-chain leftover inventory** — deposit token / credited `amount`
   not bound to router `fromToken` / `fromTokenAmount`; leftover ZRC20 drain.
2. **Satellite pause bypass** — a helper NFT/module mutates graph state
   while the hub is paused.
3. **Hashed Stylus/Solidity wrappers** — human names (`swapOut`) vs selector
   suffixes; fee-growth underflow allowed vs Solidity checked math.
4. **ERC-721 leftover approval / inverted callback** — taxonomy split
   between access-control and “does not work as intended”.
5. **EIP-712 / packed metadata / publication ids** — encoding and re-org
   identity, not in the six vault families.
6. **Share ±1 and first depositor** — empty-pool and dust conversion; farm
   wrappers, not only the main `calculateLendingShares` entry.
7. **Oracle round history / sequencer** — heartbeat window is not enough.
8. **Liquidation bonus conservation across two tokens** — named a function
   but missed the actual steal (`receive` hook, bad-debt brick).

No contest identifiers were added to harness code.
