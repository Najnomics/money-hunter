# Depth-validate aggregate — Centrifuge + Notional + Thorchain + ENS

Held-out slice: Phase 3 **final-test** contests scored under `bench/RUBRIC.md`
(same function **and** same mechanism class). Depth used the **current default**
workflow (`docs/DEPTH.md`) with no methodology edits between contests.

Candidates were committed **before** published catalogs on every contest.

Shallow = Phase 3 improved methodology (unexecuted queue).
Depth = MAP → per-mutator table → forge tests on the pre-audit pin → candidates
→ then score.

## Headline table

| Contest | n (H+M) | Shallow match | Depth match | Shallow FP | Depth FP | Shallow executed-confirmed | Depth executed-confirmed |
|---|---:|---:|---:|---:|---:|---:|---:|
| 2023-09-centrifuge | 8 | 1 | 1 | 5 | 7 | 0 | 1 |
| 2025-06-notional-exponent | 37 | 1 | 0 | 4 | 2 | 0 | 0 |
| 2024-06-thorchain | 4 | 0 | 0 | 5 | 5 | 0 | 0 |
| 2023-10-ens | 1 | 0 | 0 | 4 | 2 | 0 | 0 |
| **total** | **50** | **2** | **1** | **18** | **16** | **0** | **1** |

Recall: shallow **2/50 (0.040)** → depth **1/50 (0.020)**.

Executed-confirmed (matched finding whose pin test is the **same root cause**):
**0 → 1** (Centrifuge M-04 only).

## Distinguishing tests (diagnostic, not the headline)

Depth ran pin tests on every contest. Passing rows that did **not** match the
catalog still count as FP, not as recall:

| Contest | Distinguishing tests that passed | Catalog match |
|---|---:|---|
| Centrifuge | several (deposit leftover, pause, permit twins, leftover `handleTransfer`, …) | 1 (M-04) |
| Notional | leftover router shares on `liquidate`; tokenize round-down | 0 |
| Thorchain | `transferOutV5` / `batchTransferOutV5` ETH drain; empty-code `transferOut`; failed-agg `transferOutAndCallV5` | 0 |
| ENS | packed-stride 1155 vs CREATE2 proxy; truncated-id `assert` brick | 0 |

## Per-contest notes

- **Centrifuge:** recall flat at 1/8. Depth **executed** the same `deposit` ×
  `access_control` match Phase 3 had as an untested queue row. FP rose 5 → 7
  because every passing mutator row was committed.
- **Notional:** Phase 3 counted M-4 as `liquidate` × `liquidation`. Depth’s
  executed leftover-share test is the **same function, different class**
  (catalog is 1-share repay **frontrun** / `reentrancy_ordering`). Honesty
  drops the shallow match. No other finding of the 37 was recovered.
- **Thorchain:** 0/4 both ways. Executed bugs were on **adjacent wrappers**
  (`batchTransferOutV5` vs catalog `batchTransferOutAndCallV5` `msg.value`
  replay; empty-code vs bounce `.send`; failed aggregator vs fee-on-transfer).
- **ENS:** 0/1 both ways. Packed-stride is executed and real; M-01 is
  false-returning `transferFrom` on a non-reverting `ERC20Votes`. FP 4 → 2
  only because depth omitted untested queue rows.

## Verdict

**Depth does not improve held-out finding-level recall** on this four-contest
slice. The headline moves **2/50 → 1/50**. What depth *does* change:

1. It turns one already-known Centrifuge match into an executed confirmation.
2. It **fails** the Notional Phase 3 match once the class is scored honestly.
3. It surfaces extra executed bugs that the rubric scores as FP (wrong
   wrapper, wrong family, or Low-only catalog).
4. FP count is mixed (18 → 16): fewer untested queue rows on Notional/ENS,
   more passing tests on Centrifuge.

The cartesian (named mutator × mechanism class) is the bottleneck, not
wall-clock on the pin. Adjacent-wrapper and token-quirk bugs (rebase, FoT,
`transferFrom` returns `false`, 1-share Morpho frontrun) need those exact
fixtures; more time on the default checklist did not produce them.

No methodology was tuned on this slice.
