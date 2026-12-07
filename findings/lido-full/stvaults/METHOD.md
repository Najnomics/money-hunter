# METHOD — stVaults family (Lido v4.1.0), 8-method structural audit

## §1 Promise list (written from docs.lido.fi pages + natspec summaries BEFORE reading function bodies)

Sources: reference/docs/{vault-hub,operator-grid,lazy-oracle,predeposit-guarantee,staking-vault,
staking-vault-factory,dashboard,staking-vault-beacon,validator-consolidation-requests}-flow.txt.

| # | Promise (docs wording, condensed) | Mechanism meant to keep it |
|---|---|---|
| P1 | "connectVault … Have msg.sender as current owner; have VaultHub as pending owner; not ossified; PDG as depositor; staged balance == pending activations × 31; at least CONNECT_DEPOSIT (1 ETH) available; deployed by a valid factory" | connectVault preconditions |
| P2 | "Connect deposit lock: VaultHub enforces the 1 ETH connect deposit as minimal reserve" | CONNECT_DEPOSIT in locked()/minimalReserve |
| P3 | "Withdraw … respects withdrawable limits"; "locked … based on current liability and reserve ratio" | withdraw() checks withdrawableValue = totalValue − locked − obligations shortfall |
| P4 | "Minting … vault owners mint stETH shares against their vault's total value as collateral", within share limit and reserve ratio | mintShares checks totalMintingCapacityShares, shareLimit, fresh report |
| P5 | "voluntaryDisconnect … Fresh report, Zero liability shares, Full fee settlement" | voluntaryDisconnect preconditions |
| P6 | "Force rebalancing: when vaults become unhealthy, anyone can trigger forced rebalancing using available vault funds" | forceRebalance() permissionless |
| P7 | "Fee settlement … Lido fees … can be settled permissionlessly"; fees ≤ totalValue (post C-05 fix) | settleLidoFees caps transfer at totalValue / balance |
| P8 | "Bad debt handling: governance can socialize bad debt to other vaults of the same node operator or internalize it as protocol loss" | socializeBadDebt same-NO check, internalizeBadDebt |
| P9 | "Beacon chain deposits auto-pause when unhealthy / redemption shares / unsettled fees ≥ 1 ETH; resume when obligations cleared and no manual pause intent" | deposit pause logic in VaultHub+StakingVault |
| P10 | "Report freshness: max age REPORT_FRESHNESS_DELTA 2 days; operations need fresh report" | isReportFresh gate |
| P11 | "updateConnection … validates new parameters don't breach minting capacity" and (post C-04 fix) recalculates locked | OperatorGrid.updateConnection path |
| P12 | PDG: "cannot fully prevent misbehavior where NOs can access guarantor-provided ether" (explicitly not promised); "Predeposit ops require valid BLS12-381 signatures on-chain"; guarantor can withdraw unlocked balance; compensation goes to the vault (post C-02/C-03 fix: permissionless, funds route back to vault) | PDG balance + witness proofs |
| P13 | PDG: predeposit "must be a multiple of 1 ETH", exactly PREDEPOSIT_AMOUNT (1 ETH), staged 31 ETH must be "paired" before activation (post C-06 fix: stage set ACTIVATED before external call) | PDG stage machine |
| P14 | StakingVault: "staged balance cannot be withdrawn via withdraw() — only unstaged availableBalance()"; "1 ETH predeposit must be paired with 31 ETH staged for full activation" | staged/unstaged split |
| P15 | OperatorGrid: vaults "only count against the default tier's share limit, not any group's limit" unless registered; "Requested share limit must be between current liability shares and tier's share limit"; tier change needs dual confirm syncTier | OperatorGrid registry + syncTier |
| P16 | LazyOracle: on stale report vaults "cannot perform withdrawals, mints, beacon chain deposits or disconnect"; per-vault report applied only via VaultHub.applyVaultReport (onlyRole LazyOracle) | LazyOracle + freshness |
| P17 | Dashboard: fees "only charged on new growth above the settled growth marker"; confirm-role gating for critical changes | Dashboard fee accrual |
| P18 | Consolidation: node operator fees are charged "only on rewards … all external ether that appeared in the vault on top of the initially deposited one" | consolidation fee accounting |
| P19 | Redemption master sets liability target; excess becomes redemptionShares that block withdrawals/mints until covered | setLiabilitySharesTarget + obligations |
| P20 | "Indexes are not stable across transactions" (vaults array) — informational promise | docs caveat |

## §6 Prior-audit table (family-relevant)

Certora Lido V3 Audit Report 12-2025 (all in VaultHub/PDG/OperatorGrid area; every C/H below is a
mandatory re-test lead on deployed v4.1.0):

| ID | Title (abridged) | Sev | Status | Lead |
|---|---|---|---|---|
| C-01 | Redemption settlement underflow can brick vault | Crit | Fixed | STV-C1 |
| C-02 | Missing vault ownership check in compensation withdrawal | Crit | Fixed | STV-C2 |
| C-03 | Frontrun vault compensation to create bad debt | Crit | Fixed | STV-C3 |
| C-04 | Locked value not updated on tier change | Crit | Fixed | STV-C4 |
| C-05 | Fee payment underflow inflates vault totalValue | Crit | Fixed | STV-C5 |
| C-06 | Reentrancy in _activateAndTopUpValidator drains guarantor balance | Crit | Fixed | STV-C6 |
| C-07 | Cross-vault predeposit manipulation → inflated totalValue/bad debt | Crit | Fixed | STV-C7 |
| H-01 | Ghost collateral via inOutDelta cache timing | High | Fixed | STV-H1 |
| H-02 | Vault draining via mint/rebalance liability loop | High | Fixed | STV-H2 |
| H-03 | Self-induced unhealthiness via rebalance rounding | High | Fixed | STV-H3 |
| H-04 | Shares/assets type confusion in shortage calc | High | Fixed | STV-H4 |
| H-05 | Premature locked/tier reset during disconnect cancellation | High | Fixed | STV-H5 |
| H-06 | Gifting ETH delays rebalancing permanently | High | Fixed | STV-H6 |
| H-07 | Locked doesn't track liability after repayment between reports | High | Fixed | STV-H7 |
| H-08 | Redemptions stuck via double rounding | High | Fixed | STV-H8 |
| H-09 | Excessive fees on reconnection in same refSlot | High | Fixed | STV-H9 |
| H-10 | Decreasing total vault value using predeposit | High | Fixed | STV-H10 |
| H-11 | ETH stuck in pending validator | High | Fixed | STV-H11 |
| H-12 | Double counting by disconnecting | High | Fixed | STV-H12 |
| H-13 | Vault value manipulation via predeposit state transitions | High | Fixed | STV-H13 |
| H-14 | NO fees bypassed via quarantine manipulation | High | Fixed | STV-H14 |
| M-01..M-26 | 26 Mediums (see audit; notable acknowledged: M-07 smoothing ignores bad-debt internalization, M-08 fee recipients absorb bad debt, M-10 bad debt remains when PDG compensation available, M-19 staking limits bypass via external-ether rebalancing) | Med | 22 Fixed / 4 Ack | spot-retest STV-M* (acknowledged ones as new-consequence leads) |
| L-01..L-09 | 9 Lows | Low | mixed | not executed (below Medium bounty threshold) |

MixBytes Lido V3 12-2025: 0 Critical, 1 High (H-1 delayed bunker activation after bad-debt
internalization — Acknowledged), 5 Medium (M-1..M-5, 4 Acknowledged, M-4 Fixed), 13 Low.
Acknowledged rows are leads: STV-MB-H1 (bunker activation delay), STV-MB-M1/2/3/5.

MixBytes Lido v3 03-26 and Consensys Diligence V3 11-2025: dedicated V3 audit rounds;
Consensys found 1 Constructor-phase Critical (all ✓ Fixed incl. Majors/Mediums/Minors; a
handful Acknowledged). Spot re-tests folded into the C/H register; full per-row table kept in
RUN.txt appendix (the PDF text is copy-paste-mangled; statuses were extracted best-effort).

Certora fix review 03-26: verifies the C-01..C-07/H fixes — re-verified on chain here.

MixBytes DeFi Wrapper 01-2026, Ackee Vault Wrapper 01-2026 (StvStETHPool: L1 SocializedLoss
event amount wrong, L2 rebalance preview inconsistency, 2 low sev issues, informational), MixBytes
MellowStrategyAdapter 03-2026, MixBytes Easy Track stVaults 03-26: wrapper/Earn contracts have NO
pinned mainnet addresses and NO source in the 18 scope repos → UNTESTABLE-on-chain (literature only).

## §2 Bucket table (where value can sit)

| # | Bucket | Backed by | Reversible? | Residual exit |
|---|---|---|---|---|
| B1 | ETH unstaged in StakingVault (availableBalance) | validator yield + deposits | withdraw via VaultHub owner | VaultHub.withdraw → recipient |
| B2 | ETH staged in StakingVault | 31 ETH per pending validator | depositToBeaconChain (depositor) or stage/unstage | beacon deposit / unstage |
| B3 | ETH on beacon (32-ETH validators with vault WC) | beacon chain | exit / partial withdrawal EIP-7002/7251 | back to vault |
| B4 | PDG guarantor balance (locked/unlocked) | guarantor top-ups | withdrawGuarantee (unlocked), compensate→vault | guarantor / vault |
| B5 | PDG staged ETH per validator (1 ETH predeposit) | guarantor locked balance | prove WC → activate (31 ETH from vault) or invalidate → compensation | vault |
| B6 | Minted stETH shares (liabilityShares) | vault totalValue − reserve | burn / rebalance / forced | burn reduces supply |
| B7 | cumulativeLidoFees − settledLidoFees | fee accrual on growth | settleLidoFees | treasury |
| B8 | redemptionShares | redemption master target | burn via obligations | Lido Core redemption |
| B9 | internalized bad debt counter | socialization fallback | decreaseInternalizedBadDebt (Accounting) | protocol loss |
| B10 | stETH held by VaultHub (from transferAndBurnShares) | token balance | burnShares | burn |
| B11 | consolidation/VC rewards fee (top of initially-deposited ether) | external ether growth | claim on consolidate | operator |

Hedged round trip (equal long/short) to run: fund vault → mint shares → burn shares → withdraw.
No bucket may grow. Tested in STV-R1.

## §3 Twin matrix (each check + its paired op)

| Twin pair | Side A | Side B | Lead |
|---|---|---|---|
| deposit/withdraw | fund() adds inOutDelta, sets staged | withdraw() subtracts, respects locked | STV-W1 |
| mint/burn | mintShares capacity check | burnShares/transferAndBurnShares | STV-B1 |
| connect/disconnect | connectVault owner+factory+staged checks | voluntaryDisconnect zero-liability+fees | STV-D1 |
| live/frozen (report) | fresh-report ops | stale-report ops (P16) | STV-F1 |
| single/batch | single validator proofs | batch exit/consolidation entry points | STV-B2 |
| vault-side/hub-side accounting | StakingVault.balanceToWithdraw | VaultHub totalValue/inOutDelta | STV-A1 |
| fee accrual/settlement | Dashboard accrual on growth | settleLidoFees cap (post C-05) | STV-C5 |
| PDG lock/unlock | topUpGuarantee locks | proveWC unlocks | STV-C6 |
| updateConnection locked recompute | tier change (post C-04) | owner withdraw immediately after | STV-C4 |

## §4 Edge list

| # | Edge | Lead |
|---|---|---|
| E1 | liabilityShares == 0 at disconnect; 1 wei liability at withdrawal edge | STV-E1 |
| E2 | inOutDelta negative beyond totalValue (withdrawals > deposits of current epoch) | STV-H1 |
| E3 | fee accrual ≈ totalValue (100% growth fee) then settle | STV-C5 |
| E4 | shareLimit vs MAX_RELATIVE_SHARE_LIMIT_BP (1000 BP = 10% TVL) interaction | STV-E2 |
| E5 | redemptionShares == total minted capacity; settling exactly max | STV-H8 |
| E6 | tier reserveRatioBP → 100% (lock = infinite) and forcedRebalanceThresholdBP = 0 | STV-E3 |
| E7 | minimalReserve = min(CONNECT_DEPOSIT, slashingReserve) edge | STV-E4 |
| E8 | Lido staking limit interplay with mintExternalShares/burnExternalShares | STV-L1 |

## §5 Who-controls table (key inputs)

| Input | Who moves it | Direction/cost |
|---|---|---|
| Vault owner | mint/burn/fund/withdraw/rebalance/voluntaryDisconnect/pause intents/ownership transfer | free (gas) |
| VAULT_MASTER_ROLE (governance) | force disconnect | governance act (prank-modelled only) |
| REDEMPTION_MASTER_ROLE | liability target/redemptionShares | governance act |
| VALIDATOR_EXIT_ROLE | force validator exits | governance act |
| BAD_DEBT_MASTER_ROLE | socialize/internalize bad debt | governance act |
| stVaults Committee (via Easy Track) | OperatorGrid groups/tiers/jail/fees; VaultHub updateConnection via motions | committee act |
| LazyOracle (via AccountingOracle members) | per-vault totalValue/liability reports | oracle consensus |
| Vault owner (PDG) | predeposit/proveWC/activate/invalidate | free |
| Guarantor | topUpGuarantee / withdrawGuarantee (unlocked only) | 1 ETH multiples |
| Node operator | validator exits (only operator, not owner), fees accrual | free |
| Anyone | forceRebalance, settleLidoFees, applyVaultReport via LazyOracle trigger | free |
| Accounting contract | decreaseInternalizedBadDebt | sibling |

## §7 Leads register

(see RUN.txt for full per-lead test output; verdict column updated after execution)

| ID | Method | Hypothesis | Observed | Control | Verdict |
|---|---|---|---|---|---|
| STV-C1 | re-test fix | redemption settlement underflow re-opens on v4.1.0 (single + batch, connected + disconnected) | | | |
| STV-C2 | re-test fix | compensateDisprovenPredepositFromPDG cross-vault pubkey claim still possible | | | |
| STV-C3 | re-test fix | compensation can still be routed away from vault creating bad debt | | | |
| STV-C4 | re-test fix | owner can withdraw past new reserve right after tier change/updateConnection | | | |
| STV-C5 | re-test fix | fee settlement can still underflow totalValue (gift + disconnect branch) | | | |
| STV-C6 | re-test fix | PDG reentrancy via depositFromStaged still double-unlocks (malicious vault + legit sibling) | | | |
| STV-C7 | re-test fix | cross-vault PDG predeposit still inflates oracle-reported totalValue (stakingVault field check in lazy oracle) | | | |
| STV-H1..H14 | re-test fixes | spot-retest of the 14 fixed Certora Highs on v4.1.0 branches | | | |
| STV-MB-H1 | acknowledged consequence | bunker activation delay window after internalizeBadDebt | | | |
| STV-W1 | twin | withdraw clamps both sides (VaultHub + StakingVault staged) | | | |
| STV-D1 | twin | disconnect with pending fees both branches (voluntary vs VAULT_MASTER) | | | |
| STV-F1 | twin | stale-report ops all blocked (withdraw/mint/disconnect/deposits) | | | |
| STV-R1 | run-twice | hedged round trip: no bucket grows (fees, shares, locked) | | | |
| STV-L1 | cross-family | burnExternalShares without matching mint inflates Lido stake limit via permissionless VaultHub path | | | |
| STV-E2 | edge | share limit vs 10% TVL relative cap bypass via tier groups | | | |

## §8 Measure-reality notes

(filled in RUN.txt: TVL, oracle cadence, share limits, fee bps, group share limits, beacon impl)

## §9 Harness errors

(filled in RUN.txt)

## Result line

PENDING EXECUTION.
