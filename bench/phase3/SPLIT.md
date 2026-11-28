# Phase 3 split of held-out contests

Seed: `money-hunter-phase3-v1`. Each contest id is hashed with
`sha256(f"{seed}:{id}")`. The 10 `split=test` rows in `bench/manifest.json`
are sorted by that digest. First five are **tune-test**. Last five are
**final-test** and stay unread until their candidate files are committed.

| Role | Contest | Kind | Pin |
|---|---|---|---|
| tune-test | 2024-08-superposition | dex | d913ae022558 |
| tune-test | 2023-07-lens | social | ca1c693f56cf |
| tune-test | 2023-05-juicebox | dao | d4db5c245008 |
| tune-test | 2025-05-dodo-cross-chain-dex | dex | d4834a468f7d |
| tune-test | 2024-02-wise-lending | lending | 958f754da50a |
| final-test | 2024-06-thorchain | crosschain | dc7c9db42848 |
| final-test | 2023-09-centrifuge | rwa | 0048f73a0561 |
| final-test | 2025-06-notional-exponent | lending | 82c87105f6b3 |
| final-test | 2023-07-pooltogether | lottery | e5aac05184d0 |
| final-test | 2023-10-ens | identity | ae8aea85f1b0 |

Published High/Medium reports for **tune-test** are fetched only after
`bench/phase3/<contest>/CANDIDATES.md` is committed. **final-test** reports
stay unfetched until both the old-method (2 contests) and improved-method
(5 contests) candidate files are committed.

This is a full-review eval, not `scan_root` queue recall.
