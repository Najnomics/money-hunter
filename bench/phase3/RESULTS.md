# Phase 3 results — full review (not scan_root)

Headline is finding-level recall (`bench/RUBRIC.md`). Executed-confirmed is 0
everywhere. Candidates were committed before published reports were fetched.

## Tune-test (methodology-v0, 5 contests)

| Contest | Matched / n | FP | Executed |
|---|---:|---:|---:|
| 2024-08-superposition | 0/19 | 5 | 0 |
| 2023-07-lens | 0/11 | 4 | 0 |
| 2023-05-juicebox | 0/3 | 4 | 0 |
| 2025-05-dodo-cross-chain-dex | 0/17 | 5 | 0 |
| 2024-02-wise-lending | 0/22 | 5 | 0 |
| **total** | **0/72 (0.000)** | **23** | **0** |

See `BASELINE.md` for miss themes.

## Final-test, old methodology (2 contests, before checklist edits)

| Contest | Matched / n | FP | Executed |
|---|---:|---:|---:|
| 2024-06-thorchain | 0/4 | 4 | 0 |
| 2023-09-centrifuge | 1/8 | 3 | 0 |
| **total** | **1/12 (0.083)** | **7** | **0** |

Match: Centrifuge M-04 via `deposit` / access_control.

## Final-test, improved methodology (5 contests)

| Contest | Matched / n | FP | Executed |
|---|---:|---:|---:|
| 2024-06-thorchain | 0/4 | 5 | 0 |
| 2023-09-centrifuge | 1/8 | 5 | 0 |
| 2025-06-notional-exponent | 1/37 | 4 | 0 |
| 2023-07-pooltogether | 0/36 | 0 | 0 |
| 2023-10-ens | 0/1 | 4 | 0 |
| **total** | **2/86 (0.023)** | **18** | **0** |

Same two-contest slice as old-method: **1/12**, FP 10 vs 7. Extra hunts
added false positives on Thorchain/Centrifuge and did not add matches.
PoolTogether clone had no `.sol` files (empty module dirs), so 0/36 is a
scope-clone miss, not a methodology miss.

Notional M-4 matched `liquidate` / liquidation (shares left / leftover debt).

## Generic changes

Listed in `CHANGES.md`: leftover router inventory, satellite pause, ERC-721
selector equality, selector-suffixed wrappers, typed hashes, empty-pool ±1,
sequencer/round history. `tests/test_no_leakage.py` still passes.

Honesty: the full review did not recover High/Medium catalogs. Family
checklists still miss encoding, TWAB, and most cross-chain inventory bugs
unless the candidate names the same function the report titles.
