# Depth-validate result — 2025-06-notional-exponent (final-test)

Candidates committed in `ed58c13` **before** this fetch. Scoring: `bench/RUBRIC.md`.
Published: Sherlock judging README, **11 High + 26 Medium = 37** (same `n` as Phase 3).

Local tests on the pin (no Morpho mainnet fork). Controls for native-XOR,
allow-transfer, upgrade delay, and pause are not candidates.

## Phase 3 vs depth

| | Matched / n | Recall | FP | Executed-confirmed |
|---|---:|---:|---:|---:|
| Phase 3 improved | 1 / 37 | 0.027 | 4 | 0 |
| Depth-validate | **0 / 37** | **0.000** | **2** | **0** |

Phase 3 counted M-4 as `liquidate` × `liquidation`. Under the rubric M-4 is a
**frontrun** of Morpho full-repay (`reentrancy_ordering`): the borrower exits
1 borrow share so Morpho’s full-debt liquidate overflows. Depth’s C-N01 is
leftover **shares on the router** after a smaller Morpho return — same
function, **different class**. Honesty: not a match. That drops the Phase 3
headline match; depth did not recover another of the 37.

## Matches

None.

## False positives (2)

| Candidate | Pair | Why FP |
|---|---|---|
| C-N01 | `liquidate` × `liquidation` | Leftover router shares. M-4 is 1-share repay frontrun (`reentrancy_ordering`). No published leftover-inventory liquidate. |
| C-N02 | `tokenizeWithdrawRequest` × `rounding` | Truncation on yield split. Named in passing in M-21/M-25 bodies, not as a High/Medium title mutator+class. |

## Misses (37) — generic steps (not a full catalog dump)

Highest-leverage misses vs the executed rows:

- **M-4** `liquidate` × `reentrancy_ordering`: cartesian Morpho full-debt liquidate vs a 1-unit `exitPosition`/`repay` in the same block.
- **H-1** WRM reentrancy / `stakeTokens` surplus mint: call a second approved vault during TM trade.
- **H-2 / H-4** Morpho oracle `price()` vs direct Morpho borrow: users bypassing the router.
- **H-10** `TradeType` in user `exchangeData` not bound to the vault’s intended swap.
- **M-13** USDT `approve` non-zero→zero (token-return / non-standard).
- **M-26** `initializeMarket` frontrun (slot-empty race).
- **M-7** `healthFactor` vs Morpho `repay` rounding on `migratePosition`.
- Pendle/Curve/ETH-native/Convex chain-id issues: per-adapter mutator rows with **that chain’s** token list, not a generic “LP is fine if band exists.”

No methodology change between contests.
