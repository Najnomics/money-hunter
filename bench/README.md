# Honest contest benchmark

- `manifest.json` — 40 public contests, deterministic split (25 train / 5 val / 10 test).
- `RUBRIC.md` — finding-level match = same function **and** same mechanism.
- Held-out finding bodies are **not fetched** until `RESULTS.md`.
- Plether is excluded. Reports already read in `EVAL-HELDOUT.md` are pinned to train.

Run train+validation:

```
PYTHONPATH=. python3 -m tools.bench_eval train --out /tmp/bench-out/train-cleaned.json
PYTHONPATH=. python3 -m tools.bench_eval validation --out /tmp/bench-out/val-cleaned.json
PYTHONPATH=. python3 -m tools.bench_eval train --baseline --out /tmp/bench-out/train-baseline.json
```

Held-out (once, final):

```
PYTHONPATH=. python3 -m tools.bench_eval test --allow-test --out /tmp/bench-out/test-final.json
```
