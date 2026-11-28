# Leakage audit: Plether recall tuning

**Question.** Did the shaedy-apex-core → Money Hunter recall work encode Plether's known findings into the harness, rather than raising general review ability?

**Answer.** Yes. The 62/63 figure is a regression fixture on pin `a82d4fe`, not a blinded recall score. `APEX-IMPROVEMENTS.md` already says this; the code confirms it. This file lists every FIXES.md change and the supporting diffs.

**Scope.** `findings/plether-blind3/FIXES.md`, `APEX-IMPROVEMENTS.md`, `tools/`, `harness/`, `tests/`, `data/intel-patterns/`. Campaign dumps under `findings/plether-*` are **historical records**, not live methodology; they are listed once at the end, not itemized as harness leaks.

**Verdicts.**

- **generic** — methodology that would apply to an arbitrary codebase.
- **overfit** — protocol/contract/function names, finding IDs, hardcoded patterns that only match Plether bugs, checklists that restate a finding, fixtures keyed to Plether, scoring shortcuts.
- **borderline** — invariant class derived from Plether but worded generally; keep the class, drop the tokens.

## Summary

| Verdict | Count |
|---|---:|
| overfit | 48 |
| borderline | 14 |
| generic | 12 |

The 62/63 score is produced by `tools/g3_poc_generator.py` emitting Foundry tests that call **real Plether ABI** (`router.commitOrder`, `settleLpEpoch`, `assignUnassignedAssets`, …) plus `tools/g3_overlay.py` patching **Plether source files** (`PletherOracle.sol`, `HousePool.sol`, `TrancheVault.sol`, …). Unit tests then replay Blind2 kill language and finding IDs. That is answer-key encoding.

---

## FIXES.md 11–20 (gates / cartesian)

| Item | File:line | What leaked | Verdict |
|---|---|---|---|
| Fix 11 | `tools/gate_policy.py:10–24` | Freeze-is-impact G4. Core rule is generic. Regex also matches Blind2 kill phrasing (`supply unreachable`, `paid freeze`, `near-zero principal`, `revert confirmed at uint`). | **borderline** (rule) / **overfit** (kill-language tokens) |
| Fix 11 tests | `tests/test_plether_recall.py:97–120` | Replays findings `98172`, `99075`, `97628` kill text. | **overfit** |
| Fix 12 | `tools/gate_policy.py:25–50` | Distinguishing vs happy-path/code-fact is generic. Regex encodes Blind2 stalls: `degradedmodelifecycle`, `zero-hash commit`, `minPublishTime=commitTime`, `unassigned <= NAV`, `addMargin rescue`, `assignUnassignedAssets at 0`. | **borderline** / **overfit** (tokens) |
| Fix 12 tests | `tests/test_plether_recall.py` (G3 stall cases) | `test_killed_g3_stall_is_not_a_pass_or_kill` keyed to named IDs. | **overfit** |
| Fix 13 | `tools/gate_policy.py:188–211` | Family kills per variant. Generic. | **generic** |
| Fix 13 comment | `tests/plether_misses.py:40–44` | Explains 97591 mint-to-pool vs VPI-in-NAV. | **overfit** |
| Fix 14 | `tools/hypothesis_seed.py:50–61,491–521` | Public mutator × value sink cartesian is generic. High-EV regex includes Plether stems (`addMargin`, `arm`, `assess`, `adverse`, `reconcile`). Rank bonus hardcodes `freeSettlement`, `executionWindow`, `minPublishTime`, `acceptedBasket`, `vpiRebate`, `unassigned`, `degradedMode`. Comment cites `99136`. | **borderline** (cartesian) / **overfit** (stems, rank, ID) |
| Fix 15 | `tools/scope_map.py` (excerpt → surfaces) | Mapping intel excerpts onto in-scope functions is generic. FIXES.md example is “HWM rounding → `assignUnassignedAssets`”. Tests use PDF “wrong protocol” kill from 98961. | **generic** (mapper) / **overfit** (example + 98961 test) |
| Fix 16 | `tools/pair_templates.py:31–38` + `hypothesis_seed.py:444–449` | **Always inject** `executionWindow`, `executionWindowSeconds`, `minPublishTime`, `orderSettlementWindow` even when the target has no such vars. Written for 99136 (Blind2 omitted `executionWindow`). Scoring shortcut. | **overfit** |
| Fix 17 | `tools/gate_policy.py:117–138` + coverage gaps | Happy-path/code-fact experiments do not count as tested. Generic. | **generic** |
| Fix 18 | `tools/gate_policy.py:110–114` | Freeze-family G4 still treats unreachable language as impact. Generic companion to 11. | **generic** |
| Fix 19 | `tools/hypothesis_seed.py:491–521` | ABI entrypoints outrank `_` / `settlement*` so `commitOrder × executionWindow` lands in top-N. Comment names 99136. Rank is a Plether scoring shortcut. | **overfit** |
| Fix 20 | `tools/g3_harness.py:155–238` | `execute_queued_g3` runs forge. Implementation **only** runs exact tests against `harness/g3_plether` + pin `a82d4fe`. | **overfit** |

## FIXES.md 21–54 (G3 generator / overlay / sequence)

Every row was selected from `(function, var, family)` of a **named Plether miss**. The generator then emits **Plether Solidity**. That is overfit even when the file contains no numeric finding ID.

| Item | File:line | What leaked | Verdict |
|---|---|---|---|
| 21 | `tools/g3_poc_generator.py:67–76` | Execute pending FIFO via `router.nextExecuteId()` (Plether OrderRouter). | **overfit** |
| 22 | `tools/g3_sequence.py` `thin_pool` / 70k buffer | `executeOpen` into thin cash; Plether skew/notional constants. | **overfit** |
| 23 | `g3_sequence.py` `epoch_advance` | Matches LP settle/epoch, **excludes** `settleTraderClaim`. | **overfit** |
| 24 | `harness/g3_plether/test/G3Sequence.sol` `_seedTraderClaim` | `traderClaimBalanceAssets` is Plether storage. | **overfit** |
| 25 | `g3_sequence.py` `pending_then_print` | Commit + print without live fill for trader-claim probes. | **overfit** |
| 26 | `g3_poc_generator.py` liquidation act | Liquidate the delayed-order account on `executeLiquidationBatch`. | **overfit** |
| 27–28 | `tools/g3_overlay.py` `pending_order` | Patches `MarginClearinghouse.sol`, `OrderRouterExecutionSidecar.sol`, `OrderLiquidationHandler.sol` with `committedOrderMarginAssets`, `CfdEngine__NoTraderClaim`. | **overfit** |
| 29 | `G3Sequence.sol` `_seedPendingRecap` / `_snapshotHwm` | `pendingRecapitalizationAssets`, `seniorHighWaterMark`. | **overfit** |
| 30 | `g3_overlay.py` `assign_outstanding` | `HousePoolPendingPreviewLib.sol` HWM monotonicity patch. | **overfit** |
| 31 | `g3_sequence.py` `counterparty_open` | Close the winner after `executeOpen` (Plether false-emergency). | **overfit** |
| 32 | `g3_harness.py:202–206` | `--match-contract ApexG3Generated` (Plether generated suite). | **overfit** |
| 33 | `g3_sequence.py` `second_epoch` | Second matured LP head before leftover residual (`NoLpEpochProgress`). | **overfit** |
| 34 | `g3_poc_generator.py` second LP observation | `_trySettleLpEpoch` twice; HWM overwrite. | **overfit** |
| 35 | `g3_overlay.py` leftover residual | `unassignedAssets = 0; pendingRecapitalizationAssets = 0`. | **overfit** |
| 36 | `G3Sequence.sol` `_openThinFilled` / `_sweepUntilLiquidatable` | `isLiquidatableAt` on CfdEngine. | **overfit** |
| 37 | `G3Sequence.sol` `_openAtFirstLegalMark` | Skew-legal mark search for Plether 40% skew / 1% VPI. | **overfit** |
| 38 | `g3_poc_generator.py` `_assert` | `liquidationReserve` / `protocolTreasury` snapshots. | **overfit** |
| 39 | `g3_sequence.py` HWM leftover without deposit head | Recap residual vs matured deposit. | **overfit** |
| 40 | `g3_poc_generator.py` `_trySettleLpEpoch` | Overflow freeze on `settleLpEpoch × totalSupply`. | **overfit** |
| 41 | `g3_sequence.py` `pending_recap` | Settle/reconcile only, not `assignUnassignedAssets`. | **overfit** |
| 42 | `G3Sequence.sol` `_openAtFirstLegalMarkAt` | False-emergency latch after searched mark. | **overfit** |
| 43 | `g3_overlay.py` `first_tick` | `PletherOracle.sol`: `minPublishTime = request.commitTime + 1` → `+ 15`; `CfdEngine.sol` lastMark freeze. | **overfit** |
| 44 | `g3_overlay.py` `traderClaimBalance` | `pending_order` overlay on claim leftover. | **overfit** |
| 45 | `g3_poc_generator.py` `_thinPoolTo(10_000e6)` | Plether cash drain after searched-mark open. | **overfit** |
| 46 | `g3_poc_generator.py` withdraw × rebate | `_closeFilled` then `clearinghouse.withdraw`; overlay zeros VPI. | **overfit** |
| 47 | `g3_overlay.py` claim vs commit/close | Block while `traderClaimBalanceAssets > 0`. | **overfit** |
| 48 | `g3_overlay.py` senior-side HWM assign | `toSenior` residual. | **overfit** |
| 49 | `g3_sequence.py` `queued_protection_retry` | `retryPositionProtectionClose` / expire linked close. | **overfit** |
| 50 | `G3Sequence.sol` `_armProtection` | `PriceOutOfOrder`, `engine.positions()`. | **overfit** |
| 51 | `G3Sequence.sol` `_enterDegradedMode` | Hedged pair drain to latch `degradedMode` (finding 97590 procedure). | **overfit** |
| 52 | `G3Sequence.sol` `_stateHash` | Vault shares, redeem heads, mark — Plether claim surface. | **overfit** |
| 53 | `G3Sequence.sol` `protocolShareBps: 1000` | Non-zero VPI + dedicated `TREASURY`. | **overfit** |
| 54 | `g3_overlay.py` `redeem_controller` | ERC-7540 `controller == owner` patch on Plether vault. | **overfit** |

## Pair templates (FIXES 14 family)

`tools/pair_templates.py` is labeled protocol-agnostic. Several templates are restatements of unique paid findings:

| Template id | Lines | Finding restated | Verdict |
|---|---|---|---|
| `pledge-vs-redemption` | 42–57 | 97677 `settleLpEpoch × pnlPledgeAssets` | **overfit** |
| `reclaimable-mark-in-nav` | 58–72 | 97591 VPI-in-NAV | **borderline** (class) / tokens generic enough if `pledge`/`rebate` stay class words |
| `unclamped-rebate` | 73–87 | 97903 / 99795 `executeOpen\|executeClose\|withdraw × rebate` | **overfit** (`executeOpen`, `vpi` cousins) |
| `partial-close-claim` | 88–101 | 100087 `executeClose × claim` | **overfit** |
| `owner-pool-cash-optionality` | 102–117 | 97858 / 98941 `executeOrder\|Liquidation × freeSettlement` | **overfit** |
| `increase-vs-close` | 118–132 | 99280 `commitOrder × freeSettlement` | **borderline** |
| `settle-claim-option` | 133–146 | 99536 `settleTraderClaim` | **overfit** |
| `window-delay-bound` | 147–162 | 99136 `commitOrder × executionWindow` | **borderline** if delay vars come from the target |
| `pending-open-nav` | 163–178 | 99589 pending-open NAV | **borderline** |
| `protection-side-door` | 179–194 | 97592 `retryPositionProtectionClose` | **overfit** |
| `watermark-rotation` | 195–209 | 98014 / 98416 `acceptedBasket` | **overfit** (`acceptedBasket`) |
| `first-tick-staleness` | 210–225 | 97906 `minPublishTime` | **overfit** |
| `zero-senior-head` | 226–239 | 99756 `seniorPrincipal` | **overfit** |
| `gross-pending-revenue` | 240–254 | 99855 / 97844 HWM | **borderline** |
| `admission-backing` | 255–269 | 97590 / 97605 `degradedMode` | **overfit** (`executeOpen`, `evaluateOpen`) |
| `share-overflow-freeze` | 270–283 | 98172 / 99075 / 97628 | **borderline** |

## Scoring tables and catalogs

| Item | File:line | Verdict |
|---|---|---|
| Contest pin | `tools/g3_harness.py:17–19` `CONTEST_PIN = a82d4fe…` | **overfit** |
| Named open IDs | `g3_harness.py:29–39` 38 Immunefi IDs | **overfit** |
| Verified IDs | `g3_harness.py:41–64` 56 IDs used as SCORE-K/L | **overfit** |
| `plether_perps_root` | `g3_harness.py:102–116` `/agent/repos/audit-comp-plether` | **overfit** |
| `blind_items()` | `g3_poc_generator.py:336–352` builds the generated suite from `tests/plether_misses.py` | **overfit** |
| Miss catalog | `tests/plether_misses.py` 63 rows of function×var×finding | **overfit** |
| Recall tests | `tests/test_plether_recall.py` entire file | **overfit** |
| Falsify tests | `tests/test_g3_falsify.py:15–24` `test_97591_and_99136_call_real_plether` | **overfit** |
| Execute tests | `tests/test_g3_execute.py:24–31` pin + `NAMED_OPEN_IDS` length 38 | **overfit** |
| Overlay tests | `tests/test_g3_overlay.py` asserts Plether filenames and error selectors | **overfit** |
| Sequence tests | `tests/test_g3_sequence.py` asserts `_settleLpEpochForTest`, `vpiRebateReserveAssets`, `protocolShareBps: 1000` | **overfit** |
| Generator tests | `tests/test_g3_poc_generator.py` asserts `router.nextExecuteId`, `pool.assignUnassignedAssets`, catalog 56/63 | **overfit** |
| Entry-match examples | `tests/test_entry_match.py:24–57` `HousePool.settleLpEpoch`, `OrderRouter.commitOrder(OrderV3Types.OrderRequest)` | **borderline** (examples; matcher itself is generic) |

## Toy G3 family contracts (`harness/g3`)

These are the **intended** generic fixtures. They still use Plether ABI names so generated tests and family fallbacks line up with the answer key.

| File | Tokens | Verdict |
|---|---|---|
| `harness/g3/test/NavReceiptAttack.t.sol` | `settleLpEpoch`, `vpiRebateReserve`, `pnlPledgeAssets` | **overfit** names / **borderline** NAV-receipt class |
| `harness/g3/test/OverflowFreezeAttack.t.sol` | `quoteDepositFromState`, `settleLpEpoch` | **borderline** (virtual-offset freeze is a real class) |
| `harness/g3/test/HwmRecapAttack.t.sol` | `assignUnassignedAssets` | **borderline** |
| `harness/g3/test/DelayedOrderAttack.t.sol` | `commitOrder`, `executionWindow`, `minPublishTime`, `freeSettlement`, `addMargin` | **borderline** |
| `harness/g3/test/OracleStaleAttack.t.sol` | `acceptedBasket`, `minPublishTime = commitTime + 1` (97906 restated) | **overfit** |
| `harness/g3/test/FalseEmergencyAttack.t.sol` | `degradedMode`, `executeClose`/`executeOpen` (97590 restated) | **overfit** |

## Protocol families and intel cards

| Item | File | Verdict |
|---|---|---|
| Six family statements | `tools/protocol_families.py:26–179` | **borderline** — classes (NAV receipts, overflow freeze, HWM/recap, delayed-order optionality, oracle watermark, false emergency) are reusable; they were reverse-engineered from the 63 paid IDs (`APEX-IMPROVEMENTS.md` item 1). |
| Intel pattern cards | `data/intel-patterns/patterns/*.md` | **borderline** — same six families, no finding IDs (asserted by `tests/test_intel_pdf.py`). |
| `SYSTEM_PROMPT.md` family battery | campaign instructions | **borderline** |

Keep the **classes**. Do not keep Plether mutator/sink names as default vocab.

## Actually generic (keep)

| Item | Why |
|---|---|
| `entry_token` / `_match_surfaces` | ABI type-stripping. Works on any Solidity target. |
| Slither json-out + rc 255 | Tooling bug, not a finding. |
| Undocumented-entrypoint cap 200; skip getters | Noise control. |
| `scan_files` prefer DIV line | Citation quality. |
| Documented limitation ≠ OOS unless the program page says so | Process. |
| Gate 3 requires execute=true | Process. |
| PDF ingest / bundled intel scan | Process (corpus content is borderline). |
| Coverage fails closed on unmapped critical flows | Process. |
| Distinguishing vs happy-path/code-fact (without Blind2 phrases) | Process. |
| Per-variant family kills | Process. |
| Cartesian mutator × value-var (without injected Plether vars) | Process. |
| Public ABI outranks `_` helpers (without 99136 rank bonus) | Process. |

## Historical artifacts (not live harness; do not score)

`findings/plether-key/` (63 unique reports), `findings/plether-blind*/`, `harness/g3_plether/` (exact-match tests + patches), `FIXES.md` per-finding map, SCORE-\* / FALSIFY-\*. These must not be imported by `tools/` default path.

## What this implies for 62/63

SCORE-L verifies Foundry tests that **call the buggy pin and fail a Plether-source overlay**. The generator is fed `MISSES` rows. That is closed-book only in the sense that numeric IDs are not in `g3_poc_generator.py`; the **functions, vars, sequences, and overlays are the findings**. A held-out contest cannot use this path.

Cleanup in this branch removes overfit items from the default tools and tests. Family **classes** stay. Plether fixtures stay under `findings/` / `harness/g3_plether` as archive only.
