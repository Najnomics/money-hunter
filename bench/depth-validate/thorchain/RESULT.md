# Depth-validate result — 2024-06-thorchain (final-test)

Candidates committed in `43510dd` **before** this fetch. Scoring: `bench/RUBRIC.md`.
Published: C4 report, **2 High + 2 Medium = 4** (same `n` as Phase 3).

## Phase 3 vs depth

| | Matched / n | Recall | FP | Executed-confirmed |
|---|---:|---:|---:|---:|
| Phase 3 improved | 0 / 4 | 0.000 | 5 | 0 |
| Depth-validate | **0 / 4** | **0.000** | **5** | **0** |

Executed tests demonstrated real router bugs (ETH drain on `transferOutV5`,
empty-code `transferOut`, failed-agg leftover on `transferOutAndCallV5`).
None share **both** the catalog’s named mutator **and** class.

## Matches

None.

## False positives (5)

| Candidate | Pair | Why FP |
|---|---|---|
| C-T01 | `transferOutV5` × `accounting_conservation` | Router ETH drain via `_transferOutV5` `payload.amount`. M-02 is `batchTransferOutAndCallV5` **`msg.value` replay in a loop**. Wrong function. |
| C-T02 | `batchTransferOutV5` × `accounting_conservation` | Same helper as C-T01. Catalog names `batchTransferOutAndCallV5`, not this wrapper. |
| C-T03 | `transferOut` × `accounting_conservation` | Empty-code transfer still burns allowance. H-02 is **bounce-back ETH with a lying TransferOut event**. |
| C-T04 | `depositWithExpiry` × `accounting_conservation` | ETH uses `msg.value` not `amount` (documented). H-01 is rebasing AMPL vs allowance. |
| C-T05 | `transferOutAndCallV5` × `accounting_conservation` | Failed aggregator keeps tokens; event still emits. M-01 is **fee-on-transfer** amount vs aggregator `swapOutV5` (title names `_transferOutAndCallV5`). |

## Misses (4)

- **H-01** `transferAllowance`/`transferOut` × `accounting_conservation`: rebasing token vs stored allowance. Need a rebase token in the deposit/churn cartesian.
- **H-02** `transferOut` × `cross_function_state`: `.send` fail still emits success `to`. Test bounce, not empty-code.
- **M-01** `_transferOutAndCallV5` × `accounting_conservation`: fee-on-transfer `fromAmount` vs aggregator balance.
- **M-02** `batchTransferOutAndCallV5` × `accounting_conservation`: `msg.value` reused per loop iteration. **Own row** vs `batchTransferOutV5` / `transferOutV5`.
