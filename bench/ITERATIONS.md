# Train loop log

Keep a change only if train finding-level recall rises **and** validation
recall does not fall. Executed confirmation is recorded separately and is
expected to stay 0 unless a contest-repo test actually runs.

| Iter | Change | Train recall | Train FP | Val recall | Val FP | Keep? |
|---|---|---:|---:|---:|---:|---|
| 0 | Baseline cartesian (`scan_root` mode=baseline) | _pending_ | | | | n/a |
| 0 | Cleaned harness (families + templates) | _pending_ | | | | n/a |
