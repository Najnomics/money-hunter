# Campaign log — Lido Lend (never submit)

Read-only audit campaign against pinned bytecode. One small command at a time.
Branch: `cursor/lido-lend-audit`. Harness: Money Hunter pipeline, policy `standard`.

## 2026-11-27 — Phase 0 Ground complete

- PIN: `findings/lido-lend/PIN.md` (prior session) — bytecode keccak table at
  mainnet block 26508283; release/audit/deploy SHAs for lend, lend-irm,
  lend-markets, lend-guardian-daemon; Easy Track + Circuit Breaker + Bundler3
  pins; OOS list. Do not hunt develop HEAD (`lend-markets cfc464c`).
- Repos aligned to pins: `lend` @ 4d55f1d (v1.0.0), `lend-irm` @ 97af4c3 (v1.0.1),
  `lend-markets` detached @ 9c0ba34 (deploy pin; audit commit 23416c43 fetched),
  `lend-guardian-daemon` @ 846f197 (v1.0.0, src/ only).
- `.apex/00_ground_zero.json`: scope (evm profile, 24 addresses + 4 repos +
  web endpoint), 8 invariants, boundaries (never submit; no mainnet txs; fork
  of deployed bytecode only; no secrets in output), environment ready
  (forge/cast/anvil 1.3.5/1.6.0, rpc.mevblocker.io at 0x1947c0f).
- Impact ladder (Immunefi, as briefed): Crit = theft of user funds (excl.
  unclaimed yield), permanent freeze, insolvency, theft/freeze of protocol
  fees; High = theft/freeze of unclaimed yield, temp freeze >=24h, guardian
  key extraction, role acquisition without grant; Med = block stuffing,
  griefing; Low = fails promised returns, no value loss.

## 2026-11-27 — Phase 1 Research complete

- Docs deep-dive before code: core spec, architecture, market-controller, lender-settlement, guardian-signals, roles, exit-books, IRM spec, bundler guide. Claims + ambiguity list in findings/lido-lend/DOCS.md.
- Audits indexed (dedupe set): Cyfrin 62 (0c/0h) at pinned commits; MixBytes guardian; CB audits; Easy Track 11 low. findings/lido-lend/AUDITS.md.
- Intel: corpus has no Lido-Lend rows; 6 mandatory family cards present; frontier: no public contest results; 2026 lending-hack median $756k.

## 2026-11-27 — Phase 2 Model complete

- 13 flows mapped (11 CRITICAL: F01 settle, F02 fallbackExit, F03 targeted settle, F04 vault deposit/withdraw, F05 borrow, F06 collateral withdrawal, F07 liquidation, F08 exit book fill, F09 guardian signals, F10 freeze/pause, F11 accrual), 14 falsifiable invariants (INV-C1..C14), all in .apex/02_mental_model.json.
- Blind predictions recorded for all 11 CRITICAL flows (.apex/predictions/F01..F11-prediction.md), each with PROVENANCE (specs/API only, no .sol bodies read), >=2 surprises, boundary semantics. Skeletons: signature-only extraction.
- ISS rows (matcher zero-hit, predictions cited API-level docs instead): F03, F04, F05, F06, F11 — flow-name keyword did not match; surfaces exist (vault settleTargets, deposit/redeem, borrow, withdrawCollateral, borrowRate); matcher limitation noted, not bypassed: no unrelated files substituted.
- Strict-mode extras (vocab/sinks tables) not required under standard policy.

## 2026-11-27 — Pass 7 (harness pipeline) complete

- Phases 0-6 green: 13 flows (11 critical), 11 blind predictions (specs-only provenance), 8 prediction diffs (all design-choice/match), 14 assumptions (all dispositioned), 413 hypotheses seeded, 4 executed onchain probes (E1-E4), 4/4 lens hypotheses disproved, citations 152/152, coverage 13/13 flows (fail-closed lifted), report regenerated (0 verified).
- Body-level re-checks of pass-1 keeps L-P1-001/L-P1-002: both kills confirmed with wei-level sizing.
- ARTIFACT CORRECTION: stale line refs LidoLendVaultAdapter.sol:87-88 corrected to :63 in .apex state (factual typo fix; real floor-sum line is 63).
- findings/lido-lend/PASS-7.md + corpus-update.md recorded. Verified count remains 0.

## 2026-12-01 — Pass 8 (manual dig) complete

- Full-body reads of every in-scope surface (daemon src/, facade, dashboard, GuardianSignals, SettlementQueueLib, MaxHeapLib, controller hooks, core fork delta, books, adapters): all match spec; 0 keeps.
- Live-state probes: market now created (pin note stale), TVL 0.0032 WETH rehearsal deposit, LLTV 98
## 2026-12-01 — Pass 9 (8-method structural pass, executed)

- Structure written BEFORE code: 50 promises with mechanisms, 21 value buckets, 25 twin pairs, 21 edges, controller-of-each-input table (findings/lido-lend/METHOD.md).
- 13 structural leads EXECUTED on a mainnet fork (blocks 26535952-26536074; all 10 in-scope bytecode keccaks re-verified == PIN.md). 17 tests / 10 suites, all pass; sources + run log in findings/lido-lend/method-tests/.
- No lead died by argument. Verdicts with numbers in METHOD.md leads register.
- Result: 0 Critical, 0 High. 12 leads killed by execution, 1 informational (roles.md claims DAO Agent holds exit-book ALLOWLIST_MANAGER_ROLE; chain and deploy script both say EVMScriptExecutor only — docs drift in the safer direction).
- Two self-corrections during execution (false E3 signal from an internal-function staticcall; false "no admin" from a wrong role id) are recorded in METHOD.md.

## 2026-12-01 — Pass 10 (re-test the fixes + new consequences of acknowledged findings)

- Pulled the Cyfrin protocol audit PDF (62 findings) and worked it directly: every Resolved fix re-tested, every Acknowledged finding probed for a new consequence.
- 27 fork tests / 15 suites pass under `--isolate` (real transaction boundaries), bytecode keccaks == PIN.md for 12 contracts. Sources + run log in method-tests/.
- HARNESS CORRECTION: the repo's `isolate = false` default merges each test into one EVM transaction and produced two false inflow readings mid-run ("withdrawal reverses inflow", "pin survives decay"). Both re-measured and corrected in METHOD.md; superseded tests deleted.
- One real observation: a two-transaction accumulator pin (1000 wstETH deposited then withdrawn next block, capital returned) makes every new collateral lot freeze up to the 8 h max delay instead of ~2 h, repeatable. No funds at risk, documented throttle mechanism, griefing = Medium in the brief. Not crit/high.
- Fixes verified on deployed bytecode: M-1, L-02/L-19 (by removal), L-17. Killed by execution: M-6, L-26, L-09, L-14-class oracle edge, first-depositor inflation. Easy Track factories gated by a 5-of-7 Safe; Preseeder role-gated. Live IRM hard-capped at 4.47%/yr.
- Measured: guardian frontier 49 min behind head (idle heartbeat cadence). Verified count remains 0.

## 2026-12-01 — Pass 11 (live role topology + creation-path trust boundary)

- Enumerated every role holder on every in-scope contract: all match roles.md, no leftover deployer key.
- Measured: guardian = 3-of-7 Safe with quorum 1 signalling through ONE delegate hot key (177 txs vs 2 from the Safe); same 7 owners as the 5-of-7 motion Safe, the market steward and the exit-book pauser. CircuitBreaker pauser registered for the live controller with a 21-day pause duration. All trusted roles; documented/accepted.
- Live vault bound to canonical controller/core (L-10 not present). Factory cannot plant instant activation; activation motion does not validate the guardian registry (L-25 acknowledged; off-chain control).
- Verified count remains 0.

## 2026-12-01 — Pass 12 (random invariant campaign)

- Built a deterministic random campaign over the deployed stack (Foundry's invariant fuzzer is unbounded on this build): 19 weighted actions, 5 actors, 7 invariants incl. per-user wealth (catches value moved between users, which global conservation misses).
- 4 seeds x 8,000 steps = 32,000 actions: every invariant held after every step. Coverage: 2,566 collateral supplies, 896 borrow-to-capacity, 2,018 fallback exits, 241 self-settles, 22 liquidations.
- Directed the one branch randomness could not reach (bad-debt write-off, needs >99.4% LTV): executed at 99.82%, accounting clean.
- Four harness errors found and corrected mid-pass (unbounded fuzzer, test-frame memory limit, faucet `deal` semantics, one broken keccak command); none were protocol results.
- Verified count remains 0.

## 2026-12-02 — Pass 13 (off-chain daemon, adapters, MorphoExitBook, callbacks, live fee, heap fuzz, GuardianSignals, IRM/EasyTrack/ownership)

- Audited all remaining untested surfaces across the full scope: `lend-guardian-daemon/src/` (21 TS files, 4,584 LoC; checked early heartbeat, wrong/missing flag, unprivileged suspect, signing-key extraction, and MixBytes fixes), `EthereumGeneralAdapter1` + `LidoLendVaultAdapter` + `Bundler3`, `MorphoExitBook` + `Erc4626ExitBook`, `lend-irm`, Easy Track factories + `LidoLendPreseeder`, `CircuitBreaker`, and all 6 ERC-1967 proxy admins.
- Measured live onchain state at block 26542884: `market.fee = 10%` to DAO Agent; all 6 proxy admins = DAO Agent; `IrmRouter`/`AdaptiveCurveIrm` owner = DAO Agent, manager = EVMScriptExecutor; `CircuitBreaker.ADMIN` = EVMScriptExecutor; `MorphoExitBook` roles match `Erc4626ExitBook`. Re-checked `lend.lido.fi` (still static teaser).
- Executed 16 new fork tests across 4 suites (`CallbackReentrancy`, `FeeAndVaultEdge`, `HeapAndSignals`, `MorphoBookAndSteward`) covering all 5 `LidoLend` callbacks, live 10% fee claim, 100% vault exit after bad debt, direct `vault.settle()` & `mint`/`withdraw` twins, 15-borrower 500-op `MaxHeap` invariant fuzz, `GuardianSignals` T19/T20/P21, `MorphoExitBook` with 25% `serviceFee`, `RiskStewardDashboard` T24, and `liquidate` E15/E16.
- Full isolated suite at fork block 26542884: 48/48 tests pass across 21 suites. Verified count remains 0.
