# Lido Lend campaign summary

**Never submit.** Immunefi Lido Lend, bytecode pin, four gates. Harness: Money Hunter + audit-map-hunter.

## Verified findings

**0.** No `FINDING-*.md` / `FINDING-*.txt` written (verified-only rule).

## Pin SHAs

Bytecode snapshot: mainnet block **26508283** (`eth_getCode` keccak table in [PIN.md](PIN.md)).

| Repo | Deploy / tag used |
|---|---|
| lidofinance/lend | deploy `422d589f9d098124249b54b55306884165833207` (v1.0.0 / audit `4d55f1dd…`) |
| lidofinance/lend-irm | deploy `566d31f7dfdf83d07a6593f641f7474c263a7f89` (v1.0.1 / audit `97af4c39…`) |
| lidofinance/lend-markets | deploy `9c0ba34580ab5cff4354be8cb701419fb02b65d5` (audit `23416c43…`; HEAD `cfc464c` not hunted) |
| lidofinance/lend-guardian-daemon | tag `v0.1.0` `846f197cd33c7bb3a05facf44db50a45eb27cca4` (`src/` only) |
| lidofinance/easy-track | `4caa9117435631ef352d263c901fa9e26cfccfb4` |
| lidofinance/circuit-breaker | tag `1.0.0` `6829a5a962ece56564bd9d72d01c29cabf157579` |

## Pass ledger

| Pass | Artifact | Keep | Kill | Verified |
|---|---|---:|---:|---:|
| 1 Gate 1 | [PASS-1.md](PASS-1.md), [hunters/pass1.json](hunters/pass1.json) | 2 | 14 | 0 |
| 2 Gates 2–3 | [PASS-2.md](PASS-2.md), [poc/fork_poc.py](poc/fork_poc.py) | 0 | 2 (L-P1-001, L-P1-002) | 0 |
| 3 | [PASS-3.md](PASS-3.md), [hunters/pass3.json](hunters/pass3.json) | 0 | 13 | 0 |
| 4 | [PASS-4.md](PASS-4.md) | 0 | 11 | 0 |
| 5 | [PASS-5.md](PASS-5.md) | 0 | 10 | 0 |
| 6 | [PASS-6.md](PASS-6.md), [poc/fork_poc.py](poc/fork_poc.py) (`006`) | 0 | 12 | 0 |
| Web | [WEB.md](WEB.md) | 0 | n/a | 0 |

L-P1-001: adapter `minExitAssets` is the documented loan+debtCanceled floor; live market `lastUpdate=0`; rounding gap 1 wei. Kill.

L-P1-002: both exit books `lastRequestId=0`; `fillExitRequest` reverts `RequestClosed`; debit-before-withdraw fail-closed. Kill.

Proposed WETH/wstETH satellite proxies are initialized, empty, and admin'd by Lido Agent `0x3e40d73e…`. Core market not created. `lend.lido.fi` is a noindex static page with no wallet.

Passes 4–6 (SC only, skip web): Morpho fork delta, empty exit books, CircuitBreaker pause bounds, IRM/Easy Track/Preseeder, GuardianSignals + daemon `src/`, controller/vault/oracle pre-activation, Bundler3 adapters. All additional leads killed. Still **0** verified. No Immunefi submission.

## Paths

```
findings/lido-lend/PIN.md
findings/lido-lend/SCOPE.md
findings/lido-lend/PASS-1.md
findings/lido-lend/PASS-2.md
findings/lido-lend/PASS-3.md
findings/lido-lend/PASS-4.md
findings/lido-lend/PASS-5.md
findings/lido-lend/PASS-6.md
findings/lido-lend/WEB.md
findings/lido-lend/SUMMARY.md
findings/lido-lend/poc/fork_poc.py
findings/lido-lend/hunters/pass1.json
findings/lido-lend/hunters/pass3.json
```

Branch: `cursor/lido-lend-audit`. No Immunefi submission.

## Addendum — pass 7 (harness blind-prediction pass, 2026-11-27)

| Pass | Artifact | Keep | Kill | Verified |
|---|---|---:|---:|---:|
| 7 (phases 0-6 pipeline) | [PASS-7.md](PASS-7.md), [corpus-update.md](corpus-update.md) | 0 | 8 (incl. re-checks of L-P1-001/002) | 0 |

Method: 11 blind predictions written from specs before reading any
implementation body; 8 prediction diffs (all match docs); 14-row assumption
inventory (all dispositioned); 4 executed read-only probes on the pinned
deployed bytecode (`.apex/experiments/E1-4-onchain-probes.log`); 4/4 lens
hypotheses disproved with cited evidence; citations 152/152; coverage 13/13
critical flows. Verified count unchanged: **0**. No FINDING files (verified-only rule).

Additional paths: `findings/lido-lend/PASS-7.md`, `findings/lido-lend/corpus-update.md`,
`findings/lido-lend/DOCS.md`, `findings/lido-lend/AUDITS.md`, `findings/lido-lend/LOG.md`.

## Addendum — pass 8 (manual dig, 2026-12-01)

| Pass | Artifact | Keep | Kill | Verified |
|---|---|---:|---:|---:|
| 8 (manual, body-by-body) | PASS-8.md | 0 | all clean | 0 |

Every in-scope surface read in full; live market state probed (market now
created with 0.0032 WETH rehearsal TVL — PIN's "not activated" note is stale;
re-pin eth_getCode before any future PoC). Documented S1 path proven
unprofitable at model level. Verified count unchanged: **0**.

## Addendum — pass 9 (8-method structural pass, 2026-12-01)

| Pass | Artifact | Leads executed | Killed | Informational | Verified |
|---|---|---:|---:|---:|---:|
| 9 (promise/bucket/twin/edge/controller) | METHOD.md, method-tests/ | 13 | 12 | 1 (roles.md drift) | **0** |

Every lead run as a fork test against bytecode-verified deployed contracts; 17/17 tests pass.
No Critical or High found. Full numeric ledger in METHOD.md.

## Addendum — pass 10 (re-test audit fixes + acknowledged consequences, 2026-12-01)

| Pass | Artifact | Leads executed | Killed / fix-holds | Real (non-crit/high) | Verified crit/high |
|---|---|---:|---:|---:|---:|
| 10 | METHOD.md §Pass 10, method-tests/ | 16 | 15 | 1 Medium-class griefing (accumulator pin, documented mechanism) | **0** |

27/27 fork tests pass with real transaction isolation; 12 bytecode keccaks == PIN.md.
One harness correction recorded (isolate=false artifact) with both false readings re-measured.

## Addendum — pass 11 (live role topology, 2026-12-01)

| Pass | Artifact | What was measured | Verified crit/high |
|---|---|---|---:|
| 11 | METHOD.md §Pass 11 | every role holder onchain; guardian = 3-of-7 Safe, quorum 1, one delegate hot key; 21-day CB pause available to a Safe; vault/controller binding; creation-path validation | **0** |

## Addendum — pass 12 (random invariant campaign, 2026-12-01)

| Pass | Artifact | Actions | Invariants | Verified crit/high |
|---|---|---:|---|---:|
| 12 | METHOD.md §Pass 12, method-tests/Campaign.t.sol, BadDebtBranch.t.sol | 32,000 random + directed bad-debt branch | 7, held after every step | **0** |

## Addendum — pass 13 (remaining scope sweep + 16 new fork tests, 2026-12-02)

| Pass | Artifact | Scope covered | Isolated fork tests | Verified crit/high |
|---|---|---|---:|---:|
| 13 | METHOD.md §Pass 13, method-tests/{CallbackReentrancy,FeeAndVaultEdge,HeapAndSignals,MorphoBookAndSteward}.t.sol | `lend-guardian-daemon/src/`, Bundler3 adapters, `MorphoExitBook`, all 5 `LidoLend` callbacks, live 10% fee + vault bad-debt/settle/twins, 15-borrower `MaxHeap` fuzz, `GuardianSignals` T19/T20/P21, `RiskStewardDashboard` T24, `liquidate` E15/E16, `lend-irm`/EasyTrack/all 6 proxy admins, `lend.lido.fi` re-check | 48 / 48 pass (21 suites, block 26542884) | **0** |
