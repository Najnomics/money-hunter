# Train loop log

Keep a change only if train finding-level recall rises **and** validation
recall does not fall. Executed confirmation is recorded separately and is
expected to stay 0 unless a contest-repo test actually runs.

Original `Sir-Shaedy/apex-core` and `Najnomics/shaedy-apex-core` returned
GitHub 404, so **baseline** is `scan_root(..., mode="baseline")` in this
repo (HIGH_EV mutators, no family templates).

| Iter | Change | Train recall | Train FP | Val recall | Val FP | Keep? |
|---|---|---|---:|---|---:|---|
| 0 | Baseline cartesian (`mode=baseline`) | 23/529 (0.043) | 775 | 1/95 (0.011) | 148 | n/a |
| 0 | Cleaned harness (families + templates) | 23/529 (0.043) | 917 | 1/95 (0.011) | 165 | n/a |

Notes from iter 0:

- Finding-level recall is tied between baseline and cleaned. Cleaned emits more
  `(function, mechanism)` pairs, so FP is higher.
- Train miss breakdown (cleaned): 330 findings name no ABI mutator under the
  rubric; 67 name a function but no mechanism class; 109 name both but no
  queued candidate has that pair.
- `executed_confirmed` is 0 (no contest-repo distinguishing tests run).
- HydraDX train scan found 0 Solidity mutators (runtime is not `.sol`).
- Cantina is absent from the manifest: no cloneable pre-audit repo plus
  published High/Medium markdown.

| Iter | Change | Train recall | Train FP | Val recall | Val FP | Keep? |
|---|---|---|---:|---|---:|---|
| 1 | Generic scorer: title token ∩ ABI mutator; body `foo(`; mechanism fallback from function/var tokens; broader access-control phrasing | 49/529 (0.093) | 912 | 3/95 (0.032) | 161 | yes |
| 2 | Deeper queue (3 vars/fn, top 120) and more HIGH_EV verbs (`notify`, `checkpoint`, `migrate`, `slash`, `wrap`/`unwrap`, `skim`, `vest`, `rescue`/`recover`, `donate`, `permit`). Dropped `sync` because it matched `_syncIndex`. | 52/529 (0.098) | 1015 | 4/95 (0.042) | 215 | yes |
| 3 | Read 4,000 chars of finding body for named mutators (was 1,200). | 77/529 (0.146) | 1002 | 6/95 (0.063) | 213 | yes |

Final shared-rubric comparison (not used as a keep/drop gate during the loop):

| Split | Baseline | Final |
|---|---|---|
| train | 73/529 (0.138), FP 924 | 77/529 (0.146), FP 1002 |
| validation | 8/95 (0.084), FP 221 | 6/95 (0.063), FP 213 |
| held-out | 3/158 (0.019), FP 271 | 3/158 (0.019), FP 296 |

Validation recall is higher on baseline than on the family-template harness.
Held-out is tied. Families did not buy finding-level recall.
