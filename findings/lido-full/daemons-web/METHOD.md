# Daemons + Web — method, leads, results (Part A daemons, Part B web)

Written per TEMPLATE.md. This file is maintained in the order required by the template:
promises and who-controls were drafted from READMEs/docs/audits BEFORE daemon function
bodies were read; it is updated as code reading and fork tests proceed.

Repos (Part A):
- lido-oracle @ 7d772da0 (= tag 8.3.0 = audited commit, Composable Security 11-2026)
- validator-ejector @ f01df00 (= tag 2.4.0, HEAD)
- lido-keys-api @ 6.0.1 (ee239c0; clone HEAD c509d9f = release-merge only)
- lido-council-daemon @ 4.1.4 (c319320, main); clone HEAD = develop c765980 (5 metrics commits beyond)
- CSM ejector: on-chain src/Ejector.sol in community-staking-module (on-chain, other researchers);
  the off-chain ejection daemons are the `ejector` module of lido-oracle (VEBO) and validator-ejector.
- accounting-oracle / hash-consensus daemons: live inside lido-oracle (`accounting` module);
  core repo contains only contracts (verified: no daemon dirs in core).

## §1 Promise list (from READMEs, docs.lido.fi, audit summaries — written before code)

Accounting oracle daemon (lido-oracle `accounting` module → HashConsensus → AccountingOracle):
| # | Promise | Mechanism meant to keep it |
|---|---|---|
| A1 | The daemon must never submit a report whose values exceed the on-chain sanity limits (annual APR, appeared/exited/consolidated per-day, share-rate deviation, CL-error) | OracleReportSanityChecker reverts onchain; daemon-side pre-checks `accounting.py` |
| A2 | Report data must describe the world at the frame's reference slot (finalized), and must be delivered before the frame's processing deadline | HashConsensus frames; BaseOracle deadlines; daemon polls finalizedity |
| A3 | The daemon must not report based on unfinalized / reorged CL state | polls `get_finalized_slots`, uses ref-slot state |
| A4 | A quorum of independent committee members must agree on the report hash before any state change (5 of 9) | HashConsensus quorum |
| A5 | The daemon must stop (fail closed) on Keys API inconsistency: fewer used keys than deposited validators, missing deposited-key index → CountOfKeysDiffersException; front-run → FrontRunAttackError | v8.0.5 checks (audit-confirmed) |
| A6 | Builder-credential (0x0b) pending deposits must not be credited to Lido/staking-vault validator balances (v8.3.0 fix) | `_get_total_pending_amount_by_pubkey` filters credentials |
| A7 | Injected-deposit calculation must count only deposits landed in [prev_slot, ref_slot] within the same frame (v8.0.2 fix) | formula + same-frame check |
| A8 | Negative-rebase (bunker) decision must be driven by real CL losses, not manipulable accounting | sanity checker + Second Opinion Oracle |
| A9 | Extra-data (exited validators) must cover all exited validators, exactly once, and terminate | chunked extra data; `get_exit_delta` iterations |
| A10 | Rewards/strikes Merkle trees must be deterministic: same logical distribution → same root AND same artifact bytes | v8.0.3 fix sorts values |

Ejector daemon (lido-oracle `ejector` module → ValidatorExitBusOracle; validator-ejector → CL:
| # | Promise | Mechanism |
|---|---|---|
| E1 | Ejections must fund withdrawal demand and no more: never eject when predicted EL balance + ejectable balance ≥ demand (v8.0.3 `>=` fix) | ejector.build_report loop |
| E2 | Sweep balance of validators already requested to exit must be counted exactly once (v8.0.3 fix) | `get_predictable_inbound_balance` split |
| E3 | Exits are submitted in a deterministic priority order (share-rate predicate, non-vetted first) | exit_order_iterator |
| E4 | Every exit request emitted onchain must be fulfilled by an actual CL exit message (validator-ejector watches VEBO events) | messages/webhook mode |
| E5 | A report above the tx gas ceiling must not be silently dropped (v8.0.6 L-1/L-2, acknowledged: 500-request cap, monitoring instead) | TX_GAS_LIMIT + cap |
| E6 | Ejector deposit lock must use the per-frame reserve target (v8 L02 fixed) | CSM deposit lock calc |
| E7 | Exit-order share-rate predicate must not eject validators while share rate is within bounds (L05 acknowledged: absolute vs relative excess) | predicate in iterator |
| E8 | Per-report exit limit must not overcount compounding validators (L06 acknowledged) | exit limit calc |

Keys API (lido-keys-api):
| # | Promise | Mechanism |
|---|---|---|
| K1 | Served keys must match on-chain StakingRouter/module keys (no unissued keys, no missing used keys) | DB built from on-chain events; module anchor |
| K2 | No operator private keys or validator signing keys are exposed (only pubkeys) | API schema |
| K3 | Used/deposited key indices reported to the oracle must be consistent with CL state | reconciliation endpoints |

Council daemon (lido-council-daemon):
| # | Promise | Mechanism |
|---|---|---|
| C1 | Monitors deposits/metrics for the council; must not mutate protocol state | read-only + notifications |
| C2 | (from README — to confirm after code read) |

CSM/CM performance oracles: report attestation rates; IPFS artifacts; bounded fee impact.

## §2 Who-controls-every-input (daemon trust map)

| Input | Source | Who can move it | Daemon uses it for | Onchain consequence if hostile |
|---|---|---|---|---|
| EXECUTION_CLIENT_URI answers | own archive EL node | operator | all EL state reads (deposits, vault balances, Lido views) | report values → rebase |
| CONSENSUS_CLIENT_URI answers | own CL beacon node | operator | validator balances, exits, pending deposits | CL balance totals, ejections |
| KEYS_API_URI answers | lido-keys-api (operator-run; oracle v8.0.5 added consistency checks) | operator (or attacker who compromises it) | used keys, pending keys, operator data | report composition; front-run detection; ejection targets |
| PERFORMANCE_COLLECTOR_URI | operator-run sidecar | operator | CSM/CM performance reports → fees | fee distribution skew (bounded by limits) |
| IPFS endpoints LIDO_IPFS_* | third-party pinning | operator | artifact publication | metadata of performance report |
| HashConsensus frames/params | onchain, governance-set | Lido governance (unprivileged: none) | deadlines, quorum | — |
| OracleDaemonConfig params | onchain, CONFIG_MANAGER_ROLE | Lido governance | daemon tuning (e.g. consensus sizes, gas, limits keys) | — |
| OracleReportSanityChecker limits | onchain, governance-tunable | Lido governance (1h/9d windows) | clamps report magnitude | — |
| VEBO events (ValidatorExitRequest) | onchain | oracle committee via reports | validator-ejector triggers | CL exits |
| Pre-signed exit messages | local files (MESSAGES_LOCATION) | operator | actual exits | which validators exit |
| WEBHOOK_TOKEN / webhook answers | operator-set endpoint | operator | JIT exits | exits |
| TWG exit limits | onchain (TW_EXIT_LIMIT_MANAGER_ROLE) | governance | rate of triggerable exits | exit throughput |
| member key | operator-held oracle key | operator (target: steal) | submitReportData signatures | forged reports only with committee |

Honest note: the daemon's *own* infra (EL/CL/KAPI endpoints) is operator-run; the unprivileged
attacker surface is (i) the onchain-triggered behavior (VEBO reports → ejections), (ii) anything
that lets an unprivileged party move a *protocol* input the daemon consumes (none found so far:
OracleDaemonConfig and sanity limits are governance-gated), and (iii) the oracle member trust
model (single member can only delay/diverge; quorum ≥ 5 needed to move state).

## §5 Prior-audit table (daemon family, v8 line → deployed 8.3.0)

| ID | Sev | Finding | Status | Re-test at 7d772da0 |
|---|---|---|---|---|
| LDO-4f22974a-H01 | HIGH | Missing pending top-ups in CL pending balance | FIXED (cc23c64) | verify filter in lido_validators.py/accounting.py |
| LDO-4f22974a-M01 | MED | Infinite loop get_node_operator_weight | FIXED (1ac1136) | verify loop fix |
| LDO-4f22974a-M02 | MED | Slashings ring-buffer projection under-estimate | FIXED | verify midterm_slashing_penalty.py |
| LDO-4f22974a-M03 | MED | Overstated buffered ether for withdrawal finalization | FIXED | withdrawal.py/accounting.py/ejector.py |
| LDO-4f22974a-M04 | MED | External operator data length mismatch onchain/offchain | FIXED | meta_registry.py |
| LDO-4f22974a-M05 | MED | Performance web server publicly bound, no auth/rate-limit | ACKNOWLEDGED | new consequence? (reads Postgres metrics; perf data is public anyway) |
| LDO-4f22974a-M06 | MED | Predictable target balance incl. slashable consolidation sources | FIXED | validator_balance.py etc. |
| LDO-4f22974a-M07 | MED | Intra-frame CL rebase correction ignores pending top-ups | FIXED | abnormal_cl_rebase.py |
| LDO-4f22974a-M08 | MED | Invalid weights for CMv1 NOs | FIXED | exit_order_iterator.py |
| LDO-4f22974a-M09 | MED | Invalid type of returned value | FIXED | distribution.py |
| LDO-4f22974a-L01 | LOW | Stale find_frame cache not cleared on module reset | FIXED | verify |
| LDO-4f22974a-L02 | LOW | Ejector deposit lock uses current reserve not per-frame target | FIXED | ejector/deposit-lock |
| LDO-4f22974a-L03 | LOW | Perf state init crash on epochs_per_frame reconfigure | ACKNOWLEDGED | note only |
| LDO-4f22974a-L04 | LOW | End-of-period balances across earlier frames (fees) | ACKNOWLEDGED | note only |
| LDO-4f22974a-L05 | LOW | Exit-order predicate absolute excess vs relative deviation | ACKNOWLEDGED | new consequence? |
| LDO-4f22974a-L06 | LOW | Per-report exit limit overcounts compounding validators | ACKNOWLEDGED | new consequence? |
| LDO-4f22974a-R01/R05 | INFO | consolidating-source guard / slashed NOs in perf aggregate | ACKNOWLEDGED | note only |
| v8.1 LDO-af6d118a-L01 | LOW | Stale signer for extra-data tx | FIXED | verify signer freshness |
| v8.1 LDO-af6d118a-L02 | LOW | Unconfirmed telemetry tx reported as sent | FIXED | verify |
| v8.0.5 | — | KAPI consistency checks stop daemon (intended) | CONFIRMED OK | behavior check |
| v8.0.3 | — | Over-ejection `>` → `>=`; sweep double-count; 1-based group IDs; tree determinism | FIXED | verify each |
| v8.0.6 L-1/L-2 | LOW | Report over gas ceiling dropped silently; inline cap literal | ACKNOWLEDGED | numbers on fork |
| v8.2.0 | — | env-var validation refactor, traceback logging | 0 issues | — |
| v8.3.0 | — | 0xb0 builder-credential pending deposits excluded | FIXED (deployed) | verify filter |
| (no audits found for validator-ejector / keys-api / council-daemon repos) | | | | |

## §6 Leads register

(to be filled during execution; columns: ID · method · source · hypothesis · test · observed · control · verdict)

## §7 Measure reality (fork, port 8555)

(to be filled)

## §8 Harness errors

(to be filled)
