# Bench results (honest)

Headline is **finding-level recall** (same function and same mechanism).
Surface/queue overlap is not reported as the score. `executed_confirmed` is 0
everywhere: no distinguishing test was compiled against a contest pre-audit
commit.

Original `Sir-Shaedy/apex-core` / `Najnomics/shaedy-apex-core` were not
cloneable (GitHub 404). **Baseline** is `scan_root(mode=baseline)` in this
repo. **Final** is the cleaned harness after the train loop in `ITERATIONS.md`.
Both columns use the same rubric in `RUBRIC.md`.

Cantina is not in the set: no public cloneable pre-audit repo plus published
High/Medium markdown. Plether is excluded.

## Summary

| Split | Baseline recall | Baseline FP | Final recall | Final FP |
|---|---:|---:|---:|---:|
| train | 73/529 (0.138) | 924 | 77/529 (0.146) | 1002 |
| validation | 8/95 (0.084) | 221 | 6/95 (0.063) | 213 |
| held-out test | 3/158 (0.019) | 271 | 3/158 (0.019) | 296 |

Held-out was run **once** after the train loop. Baseline and final are tied
at 3/158. Final has more false positives. On validation, baseline (8/95)
beats final (6/95); family templates did not generalize.

## Generic changes kept (see ITERATIONS.md)

1. Title whole-word ABI mutators; `foo(` in the finding body; mechanism class
   fallback from function/var tokens; broader access-control phrasing.
2. Queue 3 vars/function and top 120; extra HIGH_EV verbs (no contest names).
3. 4,000-character body window for named mutators.

`tests/test_no_leakage.py` fails if a bench contest id, pin, or Plether token
appears in harness code/prompts.

## Validation (per contest)

| Contest | baseline matched/n | baseline FP | final matched/n | final FP |
|---|---:|---:|---:|---:|
| 2023-12-revolutionprotocol | 2/18 | 50 | 2/18 | 54 |
| 2023-06-lybra | 4/31 | 58 | 3/31 | 47 |
| 2025-04-burve | 0/15 | 0 | 0/15 | 0 |
| 2023-08-goodentry | 1/14 | 48 | 0/14 | 48 |
| 2023-10-nextgen | 1/17 | 65 | 1/17 | 64 |

## Held-out test (per contest)

| Contest | baseline matched/n | baseline FP | final matched/n | final FP |
|---|---:|---:|---:|---:|
| 2025-05-dodo-cross-chain-dex | 0/17 | 13 | 0/17 | 22 |
| 2024-08-superposition | 0/19 | 13 | 0/19 | 25 |
| 2025-06-notional-exponent | 1/37 | 43 | 1/37 | 43 |
| 2023-07-lens | 0/11 | 41 | 0/11 | 49 |
| 2023-05-juicebox | 0/3 | 4 | 0/3 | 4 |
| 2024-06-thorchain | 1/4 | 21 | 1/4 | 21 |
| 2024-02-wise-lending | 1/22 | 60 | 1/22 | 60 |
| 2023-10-ens | 0/1 | 4 | 0/1 | 4 |
| 2023-07-pooltogether | 0/36 | 0 | 0/36 | 0 |
| 2023-09-centrifuge | 0/8 | 72 | 0/8 | 68 |

## Held-out final harness — matched/missed ids

- findings: 158
- matched: 3
- missed: 155
- finding-level recall: 0.0190
- false positives: 296
- executed_confirmed: 0

- **2025-05-dodo-cross-chain-dex** (dex): matched 0/17, missed 17, FP 22, executed_confirmed 0
  - missed: H-1, H-2, H-3, H-4, H-5, M-1, M-2, M-3, M-4, M-5, M-6, M-7, M-8, M-9, M-10, M-11, M-12

- **2024-08-superposition** (dex): matched 0/19, missed 19, FP 25, executed_confirmed 0
  - missed: H-01, H-02, H-03, H-04, H-05, H-06, H-07, M-01, M-02, M-03, M-04, M-05, M-06, M-07, M-08, M-09, M-10, M-11, M-12

- **2025-06-notional-exponent** (lending): matched 1/37, missed 36, FP 43, executed_confirmed 0
  - matched: M-4
  - missed: H-1, H-2, H-3, H-4, H-5, H-6, H-7, H-8, H-9, H-10, H-11, M-1, M-2, M-3, M-5, M-6, M-7, M-8, M-9, M-10, M-11, M-12, M-13, M-14, M-15, M-16, M-17, M-18, M-19, M-20, M-21, M-22, M-23, M-24, M-25, M-26

- **2023-07-lens** (social): matched 0/11, missed 11, FP 49, executed_confirmed 0
  - missed: M-01, M-02, M-03, M-04, M-05, M-06, M-07, M-08, M-09, M-10, M-11

- **2023-05-juicebox** (dao): matched 0/3, missed 3, FP 4, executed_confirmed 0
  - missed: M-01, M-02, M-03

- **2024-06-thorchain** (crosschain): matched 1/4, missed 3, FP 21, executed_confirmed 0
  - matched: M-01
  - missed: H-01, H-02, M-02

- **2024-02-wise-lending** (lending): matched 1/22, missed 21, FP 60, executed_confirmed 0
  - matched: M-04
  - missed: H-01, H-02, H-03, H-04, H-05, M-01, M-02, M-03, M-05, M-06, M-07, M-08, M-09, M-10, M-11, M-12, M-13, M-14, M-15, M-16, M-17

- **2023-10-ens** (identity): matched 0/1, missed 1, FP 4, executed_confirmed 0
  - missed: M-01

- **2023-07-pooltogether** (lottery): matched 0/36, missed 36, FP 0, executed_confirmed 0
  - missed: H-01, H-02, H-03, H-04, H-05, H-06, H-07, H-08, H-09, M-01, M-02, M-03, M-04, M-05, M-06, M-07, M-08, M-09, M-10, M-11, M-12, M-13, M-14, M-15, M-16, M-17, M-18, M-19, M-20, M-21, M-22, M-23, M-24, M-25, M-26, M-27

- **2023-09-centrifuge** (rwa): matched 0/8, missed 8, FP 68, executed_confirmed 0
  - missed: M-01, M-02, M-03, M-04, M-05, M-06, M-07, M-08


## Held-out baseline — matched/missed ids

- findings: 158
- matched: 3
- missed: 155
- finding-level recall: 0.0190
- false positives: 271
- executed_confirmed: 0

- **2025-05-dodo-cross-chain-dex** (dex): matched 0/17, missed 17, FP 13, executed_confirmed 0
  - missed: H-1, H-2, H-3, H-4, H-5, M-1, M-2, M-3, M-4, M-5, M-6, M-7, M-8, M-9, M-10, M-11, M-12

- **2024-08-superposition** (dex): matched 0/19, missed 19, FP 13, executed_confirmed 0
  - missed: H-01, H-02, H-03, H-04, H-05, H-06, H-07, M-01, M-02, M-03, M-04, M-05, M-06, M-07, M-08, M-09, M-10, M-11, M-12

- **2025-06-notional-exponent** (lending): matched 1/37, missed 36, FP 43, executed_confirmed 0
  - matched: M-4
  - missed: H-1, H-2, H-3, H-4, H-5, H-6, H-7, H-8, H-9, H-10, H-11, M-1, M-2, M-3, M-5, M-6, M-7, M-8, M-9, M-10, M-11, M-12, M-13, M-14, M-15, M-16, M-17, M-18, M-19, M-20, M-21, M-22, M-23, M-24, M-25, M-26

- **2023-07-lens** (social): matched 0/11, missed 11, FP 41, executed_confirmed 0
  - missed: M-01, M-02, M-03, M-04, M-05, M-06, M-07, M-08, M-09, M-10, M-11

- **2023-05-juicebox** (dao): matched 0/3, missed 3, FP 4, executed_confirmed 0
  - missed: M-01, M-02, M-03

- **2024-06-thorchain** (crosschain): matched 1/4, missed 3, FP 21, executed_confirmed 0
  - matched: M-01
  - missed: H-01, H-02, M-02

- **2024-02-wise-lending** (lending): matched 1/22, missed 21, FP 60, executed_confirmed 0
  - matched: M-04
  - missed: H-01, H-02, H-03, H-04, H-05, M-01, M-02, M-03, M-05, M-06, M-07, M-08, M-09, M-10, M-11, M-12, M-13, M-14, M-15, M-16, M-17

- **2023-10-ens** (identity): matched 0/1, missed 1, FP 4, executed_confirmed 0
  - missed: M-01

- **2023-07-pooltogether** (lottery): matched 0/36, missed 36, FP 0, executed_confirmed 0
  - missed: H-01, H-02, H-03, H-04, H-05, H-06, H-07, H-08, H-09, M-01, M-02, M-03, M-04, M-05, M-06, M-07, M-08, M-09, M-10, M-11, M-12, M-13, M-14, M-15, M-16, M-17, M-18, M-19, M-20, M-21, M-22, M-23, M-24, M-25, M-26, M-27

- **2023-09-centrifuge** (rwa): matched 0/8, missed 8, FP 72, executed_confirmed 0
  - missed: M-01, M-02, M-03, M-04, M-05, M-06, M-07, M-08


## Validation final harness — matched/missed ids

- findings: 95
- matched: 6
- missed: 89
- finding-level recall: 0.0632
- false positives: 213
- executed_confirmed: 0

- **2023-12-revolutionprotocol** (dao): matched 2/18, missed 16, FP 54, executed_confirmed 0
  - matched: M-12, M-13
  - missed: H-01, H-02, H-03, H-04, M-01, M-02, M-03, M-04, M-05, M-06, M-07, M-08, M-09, M-10, M-11, M-14

- **2023-06-lybra** (lst): matched 3/31, missed 28, FP 47, executed_confirmed 0
  - matched: H-02, M-20, M-21
  - missed: H-01, H-03, H-04, H-05, H-06, H-07, H-08, M-01, M-02, M-03, M-04, M-05, M-06, M-07, M-08, M-09, M-10, M-11, M-12, M-13, M-14, M-15, M-16, M-17, M-18, M-19, M-22, M-23

- **2025-04-burve** (dex): matched 0/15, missed 15, FP 0, executed_confirmed 0
  - missed: H-1, H-2, H-3, H-4, H-5, H-6, H-7, H-8, H-9, M-1, M-2, M-3, M-4, M-5, M-6

- **2023-08-goodentry** (perps): matched 0/14, missed 14, FP 48, executed_confirmed 0
  - missed: H-01, H-02, H-03, H-04, H-05, H-06, M-01, M-02, M-03, M-04, M-05, M-06, M-07, M-08

- **2023-10-nextgen** (nft): matched 1/17, missed 16, FP 64, executed_confirmed 0
  - matched: M-02
  - missed: H-01, H-02, H-03, H-04, H-05, M-01, M-03, M-04, M-05, M-06, M-07, M-08, M-09, M-10, M-11, M-12


## Validation baseline — matched/missed ids

- findings: 95
- matched: 8
- missed: 87
- finding-level recall: 0.0842
- false positives: 221
- executed_confirmed: 0

- **2023-12-revolutionprotocol** (dao): matched 2/18, missed 16, FP 50, executed_confirmed 0
  - matched: M-12, M-13
  - missed: H-01, H-02, H-03, H-04, M-01, M-02, M-03, M-04, M-05, M-06, M-07, M-08, M-09, M-10, M-11, M-14

- **2023-06-lybra** (lst): matched 4/31, missed 27, FP 58, executed_confirmed 0
  - matched: H-02, M-13, M-20, M-21
  - missed: H-01, H-03, H-04, H-05, H-06, H-07, H-08, M-01, M-02, M-03, M-04, M-05, M-06, M-07, M-08, M-09, M-10, M-11, M-12, M-14, M-15, M-16, M-17, M-18, M-19, M-22, M-23

- **2025-04-burve** (dex): matched 0/15, missed 15, FP 0, executed_confirmed 0
  - missed: H-1, H-2, H-3, H-4, H-5, H-6, H-7, H-8, H-9, M-1, M-2, M-3, M-4, M-5, M-6

- **2023-08-goodentry** (perps): matched 1/14, missed 13, FP 48, executed_confirmed 0
  - matched: M-02
  - missed: H-01, H-02, H-03, H-04, H-05, H-06, M-01, M-03, M-04, M-05, M-06, M-07, M-08

- **2023-10-nextgen** (nft): matched 1/17, missed 16, FP 65, executed_confirmed 0
  - matched: M-02
  - missed: H-01, H-02, H-03, H-04, H-05, M-01, M-03, M-04, M-05, M-06, M-07, M-08, M-09, M-10, M-11, M-12

