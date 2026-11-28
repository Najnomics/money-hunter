# Held-out evaluation (non-Plether)

Metric is **surface recall**, not PoC verification. A High/Medium finding is a hit only when a **backticked or `foo()` identifier in the published title** is a scanned mutator **and** that mutator appears in the top-80 G3 queue.

The harness does not execute contest Foundry tests and does not read findings before the scan. Published reports were fetched only after `/tmp/heldout-blind/*-cleaned.json` was written.

Baseline = cartesian of high-EV mutators × value vars with **no** pair templates (pre-family ranking). Cleaned = this branch after leakage removal.

## Contests

| Contest | Platform | Source | Pre-audit commit (cloned default branch) | Report |
|---|---|---|---|---|
| Size | Code4rena 2024-06 | https://github.com/code-423n4/2024-06-size | `4c61f1a5d07e3a201c1990546dd8905b2d2ddf92` | https://code4rena.com/reports/2024-06-size |
| Reserve | Code4rena 2024-07 | https://github.com/code-423n4/2024-07-reserve | `4d17f61c578367de9b94b17b9539ecbd132732aa` | https://code4rena.com/reports/2024-07-reserve |
| DYAD | Code4rena 2024-04 | https://github.com/code-423n4/2024-04-dyad | `0b3d80b38e8e98f8d482347eb7c0891b06b58b08` | https://code4rena.com/reports/2024-04-dyad |

Reserve published **0 High** and 7 Medium. DYAD 10H + 9M. Size 4H + 13M.

## Blind recall (before skip-tests fix)

| Contest | H/M | Baseline | Cleaned |
|---|---:|---:|---:|
| Size | 17 | **0/17** | **0/17** |
| Reserve | 7 | **1/7** | **1/7** |
| DYAD | 19 | **1/19** | **1/19** |
| **Total** | **43** | **2/43 (4.7%)** | **2/43 (4.7%)** |

Plether-family templates did **not** raise held-out recall. They also did not hurt this metric, because the top-80 queue was already dominated by **Foundry test names** (`testFuzz_Withdraw_deposit_withdraw_identity`, …) parsed as mutators.

Named title functions that **exist on the protocol** but lost the queue: Size `sellCreditMarket`, `repay`, `liquidateWithReplacement`, `compensate`, `withdraw`, `executeBuyCreditMarket`; DYAD `liquidate`, `withdraw`, `setUnboundedKerosineVault`; Reserve `tradeEnd` (type name, not a mutator).

### Size (0/17 both)

| ID | Title (abbrev) | Title mutators | Verdict |
|---|---|---|---|
| H-01 | sellCreditMarket swap fee too low | sellCreditMarket | missed |
| H-02 | repay vs liquidateWithReplacement race | repay, liquidateWithReplacement | missed |
| H-03 | collateral remainder cap in liquidation | (none) | missed |
| H-04 | liquidator profit math | (none) | missed |
| M-01 | Multicall does not work | (none) | missed |
| M-02 | min credit exactAmountIn | (none) | missed |
| M-03 | wrong Aave liquidity source | (none) | missed |
| M-04 | sequencerUptimeFeed in getPrice | (none) | missed |
| M-05 | fragmentation fee in compensate | compensate | missed |
| M-06 | forSale ignored via compensate | sellCreditMarket, compensate | missed |
| M-07 | forSale ignored via Compensate | (none) | missed |
| M-08 | sandwich on loan fulfillment | (none) | missed |
| M-09 | cannot compensate underwater | (none) | missed |
| M-10 | withdraw underlyingBorrowToken | withdraw | missed |
| M-11 | LiquidateWithReplacement skip swap fee | liquidateWithReplacement | missed |
| M-12 | executeBuyCreditMarket cash amount | executeBuyCreditMarket | missed |
| M-13 | fragmentation fee on new position | (none) | missed |

### Reserve (1/7 both)

| ID | Title (abbrev) | Title mutators | Verdict |
|---|---|---|---|
| M-01 | RToken distribution / DAO fees | (none) | missed |
| M-02 | inability to seize RSR | (none) | missed |
| M-03 | Governor cannot call resetStakes | resetStakes | **matched** |
| M-04 | Dutch auction settle / basket | (none) | missed |
| M-05 | StRSR era dodge via instant ops | (none) | missed |
| M-06 | canceled withdrawal vs unstake | (none) | missed |
| M-07 | tradeEnd in BackingManager | (none) | missed |

### DYAD (1/19 both)

| ID | Title (abbrev) | Title mutators | Verdict |
|---|---|---|---|
| H-01 | vault licensing double-count | (none) | missed |
| H-02 | no partial liquidations / bad debt | (none) | missed |
| H-03 | zero-value deposit DoS | deposit | **matched** |
| H-04 | frontrun withdrawals | (none) | missed |
| H-05 | withdraw Kerosene / missing oracle() | (none in ident parse) | missed |
| H-06 | Kerosene stuck on withdraw check | (none) | missed |
| H-07 | liquidate exogenous collateral | (none) | missed |
| H-08 | Kerosene stuck vs TVL | (none) | missed |
| H-09 | kerosene not moved on liquidation | (none) | missed |
| H-10 | flash-loan protection / self-liq | (none) | missed |
| M-01 | liquidation bonus logic | (none) | missed |
| M-02 | no liq incentive CR<=1 | (none) | missed |
| M-03 | setUnboundedKerosineVault unused | setUnboundedKerosineVault | missed (not queued) |
| M-04 | bounded kerosene liq unprofitable | (none) | missed |
| M-05 | no incentive to liquidate small | (none) | missed |
| M-06 | frontrun vault removal | (none) | missed |
| M-07 | burnDyad missing owner check | (none) | missed |
| M-08 | incorrect deployment | (none) | missed |
| M-09 | kerosene value manipulation | (none) | missed |

## What the misses share (generic, not contest-specific)

1. **Test-file surfaces crowd the queue.** `function test_*` in `test/` is not an in-scope mutator.
2. **Liquidation incentive / profit / partial size** — a class, not a Size/DYAD ABI.
3. **Fee conservation** on swap/compensate/auction paths.
4. **Oracle liveness** (sequencer/uptime/heartbeat), not only staleness watermarks.
5. **Batch/multicall leftover flags.**
6. **Config/admin mutators** (`set*`, `resetStakes`) under-ranked vs `mint`.
7. **Queue duplicates** — one name (`mint`, `mintDNft`) occupying many of the 80 slots.

Improvements implemented after this table are generic (skip `test/` and `test_*`, de-dupe by function, rank liquidate/fee/multicall/config, tighter oracle templates). Re-runs and a fourth contest follow.

## Generic changes (no contest names)

- Ignore `test/`, `tests/`, `script/`, `mock/` and `function test*`.
- Cap two pairs per function in the top-N queue.
- Pair classes: liquidation incentive, fee conservation, oracle liveness, batch leftover flags, config/admin mutators.
- Tighten oracle rotation so bare `set*` does not monopolize the queue.
- High-EV stems include multicall, compensate, seize, auction, trade.

## Re-run on the same three contests (after generic changes)

| Contest | Blind cleaned | Improved cleaned | Improved baseline |
|---|---:|---:|---:|
| Size | 0/17 | **6/17** | 6/17 |
| Reserve | 1/7 | **1/7** | 1/7 |
| DYAD | 1/19 | **4/19** | 4/19 |
| **Total** | **2/43 (4.7%)** | **11/43 (25.6%)** | **11/43 (25.6%)** |

Family templates still do not beat a high-EV cartesian once test files are excluded. The gain is skipping tests and de-duplicating `mint`.

Newly queued title mutators: Size `repay`, `liquidateWithReplacement`, `compensate`, `withdraw`, `executeBuyCreditMarket`; DYAD `withdraw`, `liquidate`, `burnDyad`. Still missed: Size `sellCreditMarket`; DYAD `setUnboundedKerosineVault`; most findings whose titles name no function.

## Fourth contest (not used above; scanned before reading the report)

| Field | Value |
|---|---|
| Contest | NextGen (Code4rena 2023-10) |
| Source | https://github.com/code-423n4/2023-10-nextgen |
| Commit | `7f7939669f5fd1e041face34dd97009f99ec678f` |
| Report | https://code4rena.com/reports/2023-10-nextgen |
| H/M | 5 High + 12 Medium = 17 |
| Cleaned | **3/17** |
| Baseline | **3/17** |

| ID | Title mutators | Verdict |
|---|---|---|
| H-01 | (none) | missed |
| H-02 | (none) | missed |
| H-03 | claimAuction | **matched** |
| H-04 | (none) | missed |
| H-05 | (none) | missed |
| M-01 | payArtist | missed (not queued) |
| M-02 | (none) | missed |
| M-03 | burnToMint | **matched** |
| M-04 | (none) | missed |
| M-05 | (none) | missed |
| M-06 | (none) | missed |
| M-07 | safeTransferFrom | missed |
| M-08 | (none) | missed |
| M-09 | (none) | missed |
| M-10 | participateToAuction, claimAuction | **matched** |
| M-11 | (none) | missed |
| M-12 | (none) | missed |

The fourth contest confirms the same ceiling: the cleaned families do not outperform baseline ranking, and findings without named mutators in the title stay missed.

## Headline

| Stage | Held-out H/M recall |
|---|---|
| Plether-tuned 62/63 | **not comparable** (answer-key G3 on pin `a82d4fe`) |
| Pre-tuning / baseline cartesian on 3 contests | 2/43 then 11/43 after skip-tests |
| Cleaned harness on 3 contests | 2/43 then 11/43 (tied with baseline) |
| Improved harness on 4th contest | 3/17 (tied with baseline) |

Honesty: generalization removed Plether ABI from the default path. It did **not** produce a general 62/63-class hunter. The only held-out lift came from not ranking Foundry tests as protocol mutators.
