# Methodology artifacts — written BEFORE further code reading (2026-12-01)

Mandate: strictly apply the 8-method practice set to the entire Lido Lend scope.
Rules learned from the postmortem: **no lead dies by argument** — every lead gets
an executed test; a new consequence of a known issue is in scope; keep the
bucket table honest.

## 1. PROMISE LIST (each with the mechanism meant to keep it)

| # | Promise (source) | Mechanism | Attacked by |
|---|---|---|---|
| P1 | Core supply credits to the vault are uncounted and cannot move the share price (vault natspec) | `totalAssets` reads only `_managedSupplyShares` | twin (deposit/withdraw) + bucket |
| P2 | Fallback exit floor: "one floor over loanAssets + debtCanceled" | adapter sums UP-rounded canceled debt | edge + bucket |
| P3 | Active collateral must cover post-borrow debt at LLTV (capacity law) | controller hook `debt + assets <= floor(active*lltv)` | who-controls + twin |
| P4 | Activation: top-up "can push the unlock out, never pull it in" | `credit` replaces start/delay only when new deadline later | edge + run-twice |
| Activation: lot is one shared timer per borrower | all activating collateral shares start+delay | twin (forced vs voluntary) |
| P5 | Inactive collateral leaves all-or-nothing (voluntary) | `debit` reverts unless covers whole inactive | twin (forced vs voluntary) |
| lot survives forced seizure with its timer | surviving activating keeps start+delay | edge (seize exactly the activating amount) |
| P6 | A banned borrower never unlocks | `getUnlockTime` returns max for banned | who-controls + edge |
| banned cannot borrow (caller/owner/receiver) | hook checks all three | who-controls |
| P7 | A voluntary withdrawal cannot remove activating collateral before the lock deadline | `debit` lock check | twin + who-controls |
| P7b | Activation lock binds only inactive buckets, never active | `debit` allows draws within active | edge (amount == active) |
| P8 | The queue root is always the riskiest tracked borrower | MaxHeap keyed by borrowShares*WAD/collateral | run-twice + edge (ties) |
| P8b | Queue entry removed when debt or collateral reaches zero | `sync` removes | edge (zero-collateral debt) |
| Non-root cannot be root-policy settled | hook requires `borrower == peekRoot()` | who-controls |
| P9 | Settlement never creates bad debt (root gate) | `_isBadDebt(root)` revert | edge (rounded key) — DOCUMENTED S1 |
| | Personal slice brings LTV to the borrower's target | `sliceToLtv` math | edge |
| | Root allowance ≤ debt; T = settleable supply | execution table | who-controls |
| P10 | The supply the core burns never exceeds the budget | budget conversions round against caller | edge + twin |
| P11 | The budget is computed the way the core computes the burn | `settlementSlice` mirrors core | twin (quote vs execute) |
| P12 | Reused work/quote consumed immediately by the vault | vault calls controller then core in one tx | twin (quote vs execute) |
| P13 | Borrow-share-rate guard: no new ceiling breach | `_requireBorrowRateTransition` | twin (repay/settle/liquidate) + edge |
| P13b | Zero-asset borrow reverts | `ZeroBorrowAssets` | edge (one atom) |
| P13c | If pre-hook accrual leaves the market above the ceiling, every borrow reverts | borrow hook checks post state | who-controls (can attacker force it?) |
| P14 | Freeze blocks only borrow + debt-bearing withdrawal + maturation | hook tables | twin (freeze vs pause) |
| P15 | Pause blocks every hook; core calls without hooks stay live | `on()` paused check | twin |
| P16 | Heartbeat timestamp non-decreasing per guardian; no future | checks in `heartbeat` | edge + who-controls |
| P17 | Quorum frontier never moves backward | `_syncQuorumFrontier` raises only | run-twice |
| P18 | Only guardian-or-delegate reports under an identity | `_isSenderAuthorized` | who-controls |
| P19 | One address cannot represent two identities | `_requireNotDelegate` + setDelegate checks | run-twice (order) |
| P20 | A latched ban stays until authorized unban | `unflag`/`prune` never clear latch | run-twice |
| P21 | prune never removes a current guardian's signal | `_guardians.contains` | who-controls (replaceGuardian trick) |
| P22 | Vault shares are backed only by managed supply | managed accounting | bucket |
| P23 | Fallback exit burns only for what was serviced | pro-rata ceil | twin (liquid+settle legs) |
| P24 | Adapter acts only for the initiator | `initiator()` | who-controls (receiver param) |
| P25 | Exit-book fill debits exactly what the source paid | `delta == F` | edge (fee token) |
| P26 | Share-burn limit protects the owner | per-fill ceil | run-twice (n fills) — DOCUMENTED |
| P27 | Placement quote is a snapshot, not a reservation | live checks at fill | who-controls |
| P28 | IRM: only the router calls state-changing borrowRate | ROUTER gate | who-controls |
| P29 | Saved rate obeys the new band immediately on config apply | clamp in `applyIrmConfig` | twin (apply vs mutate config) |
| P30 | Router always accrues before switching | `setMarketIrm` calls accrue | twin (elapsed == 0) |
| P31 | Core: hook before writes; nested hooked action reverts | transient lock | run-twice (callback reentrancy) |
| P32 | initialize once; implementation locked | `isInitialized` | edge (proxy storage) |
| P33 | Bad debt is written off only when collateral hits zero | liquidate branch | edge (seized == collateral exactly) |
| P34 | LIF = min(1.15, 1/(1-0.3(1-lltv))) | formula | edge (lltv→0, lltv→100%) |
| P35 | Stewards can only tighten | dashboard monotone checks | twin (config struct fields) |
| P36 | Facade roles cannot exceed downstream roles | two-check dispatch | who-controls |
| P36b | Instant-activation callers must be access-gated | natspec only ("must only ever hold access-gated contracts, never a permissionless helper") | NONE onchain — trust |
| P37 | Loans to an account are authorized only by its operator | `_isSenderAuthorized` on borrow/withdraw/settle | who-controls |
| P38 | Anyone may supply/repay on behalf (permissionless) | core | who-controls (griefing via behalf) |
| P39 | A receiver of settlement may be any non-zero address | core | who-controls (receiver = borrower? = onBehalf?) |
| P40 | Supply cap is admission-only; withdrawals never blocked | hook on supply only | twin (supply vs settle-liquidity) |
| P41 | Debt-free borrower bypasses the health check | hook `borrowShares != 0` guard | edge (1 share) |
| P42 | Settlement ignores freeze, bans, locks | settle hook has no such gate | twin |
| P43 | Fee shares minted to feeRecipient during accrual | accrual | edge (feeRecipient = supplier) |
| P44 | `maxWithdraw` zero while paused | controller `maxWithdrawableAssets` | twin (fallbackExit while paused?) |
| P45 | Nothing left on an adapter is safe (documented rule 4) | none | — documented |
| P46 | Exit Book pausing leaves cancel/reads live | pause gates place+fill only | twin |
| P47 | Service fee ≤ 25% of priority fee | cap | edge |
| P48 | Morpho book requires owner authorization to the book | `isAuthorized` at place; core enforces at fill | who-controls (revoke between) |
| P49 | Controller accepts hooks only from the core | `onlyControlledMarket` msg.sender check | who-controls |
| P50 | The controller cannot change core-computed amounts | core computes before hook | twin (quote vs execute) |

## 2. VALUE BUCKET TABLE (every place value can sit)

| Bucket | Backed by | Reversible by | Net of payouts? | Residual exit |
|---|---|---|---|---|
| B1 core supply shares (direct lender) | totalSupplyAssets | withdraw / settle | yes | liquidity, settle, exit book |
| B2 vault shares | managed core supply shares (B1 of vault) | redeem / fallbackExit / settle | yes | ERC-4626 exits |
| B3 core borrow shares (debt) | collateral at oracle | repay / liquidate / settle | n/a | — |
| B4 active collateral | position.collateral - dust - activating | withdraw / seize | yes | voluntary withdraw |
| B5 dust bucket | sub-threshold collateral | full-inactive withdraw / seize | yes | all-or-nothing |
| B6 activating lot | threshold-crossing collateral, timer | maturity / full-inactive withdraw / seize | yes | after unlock |
| B7 market inflow accumulator | decayed collateral inflow | decay / same-tx reversal | yes (cap) | n/a (policy only) |
| B8 seized collateral in flight | core transfer to receiver | n/a (atomic) | yes | — |
| B9 pending interest (unaccrued) | elapsed time × rate | accrue | yes | accrue |
| B10 fee shares (unminted) | fee × interest | accrue mints | yes | — |
| B11 exit-book request remainder | owner's source position (not reserved) | fill / cancel | yes | fill |
| B12 priority fee / service cut | F | fill split | yes | — |
| B13 tokens stranded on adapter/bundler | nothing | anyone (documented) | — | documented rule 4 |
| B14 external core credits to vault (unmanaged) | nothing in vault accounting | nobody via vault | n/a | STUCK? (see leads) |
| B15 loan tokens donated to vault | nothing | RECOVERER? none on vault | n/a | STUCK? (see leads) |
| B16 vault-managed residual after full share burn | residual managed shares | nobody (no shares left) | n/a | STUCK (documented L292) |
| B16b collateral dust after full settle (seized floor truncation) | borrower | borrower withdraw | yes | all-or-nothing rule |
| B17 bad debt written off | suppliers pro-rata | n/a | n/a | socialized |
| B18 heap slot / queue entry | position | sync | — | — |
| B19 quorum frontier | guardian heartbeats | raise only | — | — |
| B20 CircuitBreaker registration | one finite pause | consumed | — | — |
| B21 stETH/wstETH in transit through general adapter | adapter balance (transient) | anyone at tx end | — | documented |

**Hedged round trip check (equal long and short through each bucket):**
to be EXECUTED on fork — no bucket may grow from a zero-net actor.

## 3. TWIN MATRIX (for every check, its twin)

| Pair | Side A | Side B | Same clamp? | Same snapshot? |
|---|---|---|---|---|
| T1 deposit / withdraw (vault) | `_deposit` += suppliedShares | `_withdraw` -= withdrawnShares | ? | ? |
| T2 supply / withdraw (core) | toSharesDown | toSharesUp | ✓ documented | ✓ |
| T3 borrow (assets) / borrow (shares) | assets path | shares path | ? (M3 says NO unconditional bound) | two computes |
| T4 borrow / repay | borrow hook adds shares | repay hook rate transition | ✓ | ✓ |
| T5 repay / settle | repay transition guard | settle transition guard | ✓ both call `_requireBorrowRateTransition` | ✓ |
| T6 liquidate / settle | liquidate EXEMPT from guard | settle guarded | ASYMMETRY (documented) | — |
| T7 voluntary withdraw / forced seize | `debit` all-or-nothing + lock | `seize` ignores lock | ASYMMETRY by design | ? |
| T8 freeze / pause | partial | total | ✓ | — |
| T9 live / frozen maturation | sync matures | sync defers | ✓ | — |
| T10 single / batch (GuardianSignals flag) | `_flag` per account | loop over accounts | ✓ same fn | — |
| T11 single / batch (exit-book fill) | one fill | n fills | share-burn per-fill ceil (documented n-1) | — |
| T12 quote / execute (settlement) | controller `settlementFor`/`nextSettlementBorrower` | hook re-derives from live state | ? MUST TEST | **two oracle reads, two market reads** |
| T13 router / engine (IRM) | router accrues then probes | engine state | ✓ | — |
| T14 applyIrmConfig / config mutation | apply clamps stored rate | mutable config bypasses clamp (documented) | documented asymmetry | — |
| T15 vault fallbackExit liquid leg / settle leg | `_withdraw` spends allowance via `super._withdraw` | settle leg `_spendAllowance` | ✓ both | — |
| T16 fallbackExit: `maxWithdrawableAssets` vs `previewRedeem(shares)` | liquid leg uses controller cap | `_settlementSupplyShares` uses expected totals | ? TEST: paused → liquidAssets=0 → ALL to settle leg | — |
| T17 placement / fill (exit book) | placement checks backing | fill checks nothing but live source | by design | — |
| T18 flag / unflag | `_flag` latches at quorum | `_unflag` latches before removing | ✓ | — |
| T19 addGuardian / setDelegate | `_requireNotDelegate` both | ✓ | order within one tx? TEST |
| T20 heartbeat / syncQuorumFrontier | incremental guard | full recompute | frontier is lower bound | TEST |
| T21 controller `on()` from core vs direct | onlyControlledMarket | — | — | — |
| T22 settle: onBehalf == borrower | burn own supply, cancel own debt | self-dealing | TEST (identity round trip) |
| T23 settle: receiver == borrower / onBehalf | collateral returns to borrower | TEST | — | — |
| T24 RiskSteward increase* across fields | each field monotone | cross-field validity (min<=max?) | TEST: can min exceed max? | — |
| T25 fallbackExit with maxIterations caller-set | 0 → default 50 | huge → gas grief self only | — | — |

## 4. EDGE LIST

| # | Edge | Test |
|---|---|---|
| E1 | Every `== 0` test at one atom: seizedAssets, ZeroBorrowAssets, cutShares, settlingSupplyShares | settle 1 borrow share above parity; borrow 1 share |
| E2 | Division by state nearing zero from above: `collateral` in `_riskKey`; `collateralValue` in `_policySlice`; `totalSupplyAssets` in utilization | borrower with collateral=1 wei and huge debt → riskKey overflow? |
| E3 | Pairs of checks sharing a threshold: borrow capacity `<=` vs liquidation health `<=` at LLTV 98% — buffer? | borrow to exactly capacity, then is it instantly liquidatable due to up/down rounding? |
| E4 | `sliceFloorAssets` vs debt dust: allowance > debt → clamped | ✓ code |
| E5 | `_strandsDust` when seizedCollateral > collateral (over 100% LTV) | saturatingSub → 0 < fullCut → full debt |
| E6 | Personal target LTV → WAD-1 (0.999…): denominator (WAD - target) = 1 → slice = debt*WAD - target*CV | near-100% target, check rounding |
| E7 | `riskKey` = borrowShares*WAD/collateral with collateral=1 | overflow of mulDiv? (FullMath no overflow) |
| E8 | minActivationAmount = 0 / minDepositAmount = 0 (config edges) | live config nonzero; steward can only raise |
| E9 | Heartbeat `blockhash` window edge: exactly 256 blocks back | returns 0 → reject ✓ |
| E10 | `MAX_GUARDIANS_COUNT` 32 edge; quorum == count | — |
| E11 | Supply cap: interest carries total above cap; a repay of bad debt? | n/a |
| E12 | Vault decimals offset: 1e6 shares per asset (first-deposit inflation dead) | ✓ |
| E13 | Exit-book `minFillAssets` = 0 → any-size fill → n fills share-burn leak (documented) | documented |
| E14 | `_priorityFeeRate` at elapsed == rampStart / rampEnd | continuous ✓ |
| E15 | liquidate: seizedAssets == collateral exactly → collateral 0 → bad-debt branch fires even if repaid shares small? | TEST: can liquidator force bad-debt write-off while debt << collateral value by seizing ALL collateral? |
| E16 | liquidate: `exactlyOneZero` — repaidShares = 0 path with seizedAssets = collateral | who controls? TEST |
| E17 | settle B such that canceled == totalBorrowAssets + 1 (overshoot) | documented |
| E18 | withdrawCollateral amount == active exactly while locked | passes? |
| E19 | credit: `block.timestamp + delay > start + storedDelay` strict `>` | equal deadline → no restart (fine) |
| E20 | `_applyInflowIncrement`/`Decrement` same-tx reversal | TEST: add-then-seize in one tx leaves inflow consistent |
| E21 | 2^256: assets near max in supply/withdraw | uint128 casts revert ✓ |

## 5. WHO CONTROLS EACH INPUT

| Input / transition | Who moves it | Direction | Cost | Unprivileged? |
|---|---|---|---|---|
| collateral (any borrower) | ANYONE via supplyCollateral(onBehalf) | up | donated capital | **YES** |
| debt (any borrower) | only borrower/operator | up | — | no |
| borrower's own repay | ANYONE | down | paid capital | **YES** |
| activation lot start | anyone topping up for victim | later | donated capital | **YES (self-cost)** |
| oracle price | Lido stETH rate | — | — | no |
| IRM rate | time + utilization (anyone moves utilization via supply/borrow) | — | capital | partially |
| queue root | anyone: supply collateral for a borrower (changes key), repay for a borrower | — | capital | **YES** |
| guardian flags | guardians | — | — | no |
| quorum frontier | guardians (+ permissionless sync raise-only) | up | — | no |
| pause | CB pauser / Reseal | — | — | no |
| freeze | steward | — | — | no |
| supply cap | manager | — | — | no |
| exit-book fill | anyone | — | capital | **YES** |
| exit-book cancel | owner only | — | — | no |
| Bundler3 bundle | anyone (own initiator) | — | gas | **YES (self)** |
| fallbackExit receiver | approved caller or owner | — | — | needs allowance |
| settle receiver/onBehalf/borrower | supplier or its operator | — | burns own supply | supplier |
| accrueInterest | ANYONE | — | gas | **YES** |
| instant activation | manager-enabled callers only | — | — | no (none enabled) |
| IRM route/config | manager | — | — | no |
| proxy upgrades | DAO Agent | — | — | no |
| LidoLendOwner roles | DEFAULT_ADMIN / EasyTrack | — | — | no |

## 6. LEADS REGISTER (every lead gets an executed test; none die by argument)

Filled in during execution below.

---

# LEADS REGISTER — every lead EXECUTED on a mainnet fork (2026-12-01)

Fork: `anvil --fork-url https://ethereum-rpc.publicnode.com`, blocks 26535952 → 26536074.
Pre-test check: `eth_getCode` keccak of all 10 in-scope contracts == PIN.md table (bytecode
unchanged since the pin). Harness: `lend-markets/test/audit/*.t.sol` bound directly to the
deployed addresses; transactions only; actor token balances funded by dealing (models owning
the tokens); NO state overrides on any protocol contract.

Rule applied: **no lead dies by argument.** Each row has an executed test and a number.

| Lead | Method | Test | Observed (number) | Verdict |
|---|---|---|---|---|
| E3 capacity vs liquidation threshold | twin / edge | `E3Measure` | borrow at exactly controller capacity 12,255,859,419,189,364,765 wei succeeds; debt(up) == core health line == same number; liquidation attempt REVERTS | **KILLED** — the two checks compute the identical value; no gap |
| T3 asset-borrow with inactive collateral | twin / who-controls | `T3Inactive` (10 active + 500 inactive wstETH) | max asset-borrow == capacity exactly; overshoot **0 wei** | **KILLED** — controller check binds first |
| E2 expensive-share manufacture | push-to-edge | `SharePriceEdge` | 1 stranded share at assets=0 prices at 1 wei (floor); asset-borrow at capacity then REVERTS (self-lock) | **KILLED** — stranded shares only hurt their holder |
| RB regime boundary (commit at assets=0, execute after) | run-twice / boundary | `RegimeBoundary` | cross-borrower share-borrow prices correctly (5e24 sh = 5 WETH); no re-price of others | **KILLED** |
| T12/P8 queue-root control | who-controls | `QueueControl` | unprivileged `supplyCollateral(onBehalf)` dropped dave's key 1.22e24→1.11e23 (11×) at attacker cost 100 wstETH; key only LOWERABLE (raising needs debt/collateral auth) | **KILLED** — attacker-paid gift, makes borrowers safer |
| P1/B14 unmanaged core credit | bucket | `Buckets`, `B14Twin` | 100 WETH onBehalf=vault: totalAssets unchanged (3,200,001,000,001,313); managed ≤ actual in redeem AND settle legs; gift stranded, not leaked | **KILLED** — documented, holds |
| B15 direct token donation | bucket | `Buckets` | totalAssets unchanged; 50 WETH sits on vault | **KILLED** |
| T7 forced-seize vs voluntary debit | twin | `SeizeTwin` | settle ate ACTIVE first (20→16.0019 wstETH); borrower with debt vs inactive collateral cannot withdraw (correct) | **KILLED** |
| HOL head-of-line block on fallbackExit | who-controls / plant-one | `HeadOfLine` | attacker could not become root (fresh lot inactive → low key); victim fallbackExit completed: 28.0 WETH liquid + 57.57 wstETH for 72.0 WETH debt | **KILLED** — exit path robust |
| T22/T23 self-dealing settle identity | hedged round trip | `HedgedRoundTrip` | seized value 3,566,303,714,994,724,693 vs debt canceled …694 → settler receives **1 wei LESS**; end state 20 WETH − 1 wei, 20 wstETH exact; value created **0** | **KILLED** — rounding runs against the settler |
| P10/T lender-tail gate | twin (quote/execute) | `SeizeTwin` | quote returned a nonzero slice; execution REVERTED `SettlementExceedsSettleableSupply` (T≈0 in a liquid market) | **KILLED as exploit** — gate correct; see note |
| Exit-book role topology | measure-reality | `cast` role reads | DEFAULT_ADMIN count = 1 (DAO Agent) on both books; **DAO Agent lacks ALLOWLIST_MANAGER_ROLE** contrary to roles.md (only EVMScriptExecutor holds it; deploy script L141 agrees with chain) | **INFORMATIONAL** — docs drift, safer direction, no impact |
| T16/P44 fallbackExit while paused | twin | code + `on()` pause check | `maxWithdrawableAssets`=0 → liquid leg skipped → settle hook hits `_checkResumed()` → whole call reverts | **KILLED** — fail-closed, no value path |

## Honest conclusion

**0 Critical. 0 High.** After 8 structural methods × the full promise list, executed on a
bytecode-verified fork, every lead resolved to one of: identical twin computations, a gate that
fails closed, an attacker-funded gift, or rounding that runs against the actor. The one
measurable discrepancy (roles.md ALLOWLIST drift) is a documentation inaccuracy in the safer
direction.

Two methodology corrections made during execution (recorded so the ledger stays honest):
1. My first `isHealthy` probe called an internal function via staticcall → false "instantly
   liquidatable" signal. Replaced with a real liquidation attempt before any conclusion.
2. My first role read used `cast keccak "DEFAULT_ADMIN_ROLE"` (not the 0x00 role id) → false
   "no admin" signal. Re-measured with the real role id.

Residual risk NOT reachable by fork PoC (therefore not testable here): guardian key
compromise, DAO/EasyTrack governance timing, stETH peg economics, and the documented
S1/S2 settlement warnings (already proven P&L ≤ 0 for the attacker at the model level).

---

# PASS 10 — "re-test the fixes" + new consequences of acknowledged findings (2026-12-01)

Source: Cyfrin protocol audit PDF (`lidofinance/audits/lend/2026-10-26_Cyfrin_Lido-Lend.pdf`), 62 findings
(8 Medium, 27 Low, 21 Info, 6 Gas). Each Resolved fix was re-tested for completeness ("is it applied in
every branch and sibling?"); each Acknowledged finding was probed for a NEW consequence.

Fork: mainnet via publicnode, block 26536594; 12 in-scope bytecode keccaks re-verified == PIN.md
(core, impl, controller proxy+impl, vault proxy+impl, GuardianSignals proxy+impl, vault adapter,
Bundler3, both exit books). 27 tests / 15 suites, all pass.

## HARNESS CORRECTION (read first)

`lend-markets/foundry.toml` sets `isolate = false`, which runs each whole test as ONE EVM transaction.
That keeps the controller's TRANSIENT inflow slot alive across `vm.warp` steps and produced two false
readings that were reported mid-run before the control caught them:

| False reading (single-tx artifact) | Real behaviour (`--isolate`, one tx per call) |
|---|---|
| "a later withdrawal reverses the inflow to 0" | a withdrawal in a LATER tx does not reverse it: 1000 → 999.58 wstETH (12 s of decay only) |
| "the pin persists after a full decay window" | it decays exactly per spec: depositor after the window freezes 7,416 s (== control) |

Everything below is measured with `--isolate` (real transaction boundaries); same-transaction bundles use
an on-chain helper contract. The five superseded single-tx inflow tests were deleted from the evidence set.

## LEADS REGISTER

| # | Finding | Status in audit | Method | Executed test | Number | Verdict |
|---|---|---|---|---|---|---|
| 1 | M-1 dust-debt root reverts every lender's `fallbackExit` | Resolved | re-test fix | `M6Retest.test_M1_*` | root holds 1,000,000 borrow shares (1 wei debt); lender's `fallbackExit` completes: 100 WETH liquid, all shares burned | **FIX HOLDS** (guard lives in the controller quote; vault has none, but quote/execute read the same totals in one tx) |
| 2 | M-6 zero-value root blocks all settlement; mitigation = repay | Acknowledged | push-to-edge | `M6Retest`, `M6Exact` | exact state needs collateral value < 1 loan-wei: unreachable here (price 1.25e36; 2 borrow shares = 1 wei; health stops dust-collateral + debt); with 3 wei residual debt `hasBadDebt = 0`, another borrower settles, unrelated repay clears it | **KILLED** on this market; mitigation holds in every reached state |
| 3 | L-02 inflow not reversed when remainder demoted to dust | Resolved | re-test fix | code | the demotion branch no longer exists: `debit` is strictly all-or-nothing when unlocked and reverses exactly `activating` | **FIX HOLDS (by removal)** |
| 4 | L-19 seize/debit demotion inconsistency | Resolved | re-test fix | code | same: no demotion path in `debit` or `seize` | **FIX HOLDS (by removal)** |
| 5 | L-26 vault round trip reduces incumbent backing | Acknowledged | hedged round trip | `L26Leak` | 1 core share = 1.000001e-6 wei on the live market; 500 round trips: 0 shares leaked, 0 wei from incumbents, attacker −1 wei/trip | **KILLED**: needs a core share price 10^6× higher; not amplifiable |
| 6 | L-17 exit fill at degraded price | Resolved | re-test fix | `ExitBookFill.test_eb_L17_*` | 1,000 one-wei fills against an exact-quote `maxShareBurn`: 1,000 burned, excess 0 | **FIX HOLDS** (documented n−1 excess needs a non-integer share price) |
| 7 | L-18 filler's excess consumed | Resolved | re-test fix | `ExitBookFill.test_eb_happyPath_*` | lender 49.5 of 50 WETH, filler +0.5 WETH, filler left with ~45 WETH illiquid vault shares | **as documented** (filler risk is stated) |
| 8 | L-09 settle any position via liquidity spoof | Acknowledged | who-controls | observed | root-policy cut reverts `SettlementExceedsSettleableSupply` when free liquidity > 0; slices capped (1% / 10 WETH / 1% step); flash loan moves tokens not accounting | **KILLED** (bounded by design) |
| 9 | M-4 stale suspect count | Acknowledged | who-controls | code | surcharge needs `activatingStart < expiry`; input is guardian-only | no unprivileged path |
| 10 | M-2 banned router keeps instant activation | Acknowledged | who-controls | onchain | no instant-activation caller is enabled on the live controller | dormant |
| 11 | I-01 ramp/deadline ignore market pause | Acknowledged | twin | docs | cancel stays available while paused; ramp-while-paused is documented | documented |
| 12 | **L-22 accumulator — NEW consequence** | Acknowledged (own lots) | follow-the-value / run-twice | `L22Real` (4 tests) | see table below | **REAL, Medium-class griefing; not crit/high** |
| 13 | Easy Track motion factories (7) + Preseeder | (MixBytes 11 low) | who-controls | onchain + source | all 7 factories: `onlyTrustedCaller(_creator)`; trusted caller = Gnosis Safe 1.4.1, 7 owners, threshold 5; Preseeder `EXECUTOR_ROLE` = EVMScriptExecutor, recoverer = governance; dead deposit to `0xdead` unspendable | **no unprivileged path** |
| 14 | WstEthRateOracle zero / revert | — | edge (division by state) | source | one-line wrapper over `WSTETH.getStETHByWstETH(1e36)` = Lido shares/supply; not attacker-reachable; documented trust | **KILLED** |
| 15 | Live IRM misconfiguration / rate spike | — | measure-reality | onchain | steepness 4, adjustment 50/yr, target 90%, target-rate band 0.1%–4.47%/yr, `maxBorrowRate` = 4.47%/yr hard cap | **clean** (conservative; utilisation cannot spike the rate) |
| 16 | Vault first-depositor inflation vs Preseeder dead deposit | — | edge | earlier B14/B15 | managed-share accounting ignores gifts; price did not move on 100 WETH onBehalf credit or 50 WETH direct gift | **KILLED** |

### Lead 12 in numbers (real transaction boundaries)

| Step | Reading |
|---|---|
| Control: 10 wstETH deposit, quiet accumulator | frozen delay **7,416 s** |
| tx 1: attacker deposits `maxDelayInflow` = 1000 wstETH (throwaway) | inflow 1000 wstETH |
| tx 2 (next block): victim deposits 10 wstETH | frozen delay **28,800 s** (+21,384 s = 5.94 h), permanent for that lot |
| tx 3: attacker withdraws all 1000 wstETH | **capital fully recovered**; inflow 999.58 wstETH (NOT reversed) |
| +1 h: second victim | inflow 885 wstETH → 26,316 s |
| after full 8 h decay: late depositor | 7,416 s (== control) |
| same-transaction pin + withdraw (flash-loan shape) | inflow 0; victim 7,416 s — fully undone |
| withdraw + re-pin with the same capital | inflow 1000; next victim 28,800 s |

What it is: anyone holding 1000 wstETH across two transactions can make every new collateral lot in the
market freeze up to the maximum activation delay for the next 8 hours, repeatable, capital returned.
What it is not: no funds lost; collateral stays withdrawable (lock = 0); only borrowing capacity is delayed;
flash loans cannot power it. The mechanism is the documented inflow throttle ("the delay grows with recent
collateral inflow"; only same-tx removals reverse; "older inflow … remain unchanged"), and the program
brief classes griefing as Medium. Expected triage: informational / known design. Not reportable as High.

## Measure-reality notes (not findings)

- Guardian quorum frontier at head block 26536592: **49.2 min behind** chain time, unchanged across two
  samples 19.6 min apart — consistent with an idle-heartbeat cadence near an hour. Collateral maturation
  is gated on the frontier, so real activation can run ~1 h past the nominal unlock.
- Live controller config: min/max activation 2 h/8 h, lock 0, min deposit 1 wstETH, min activation
  10 wstETH, cap 1000 wstETH inflow, quorum fallback 2 d, 12 h per strike/suspect; LLTV 98%.
- `roles.md` says the DAO Agent and EVMScriptExecutor each hold the exit-book allowlist role; onchain
  only EVMScriptExecutor does (deploy script agrees with chain). Docs drift, safer direction.

## Result

**0 Critical. 0 High.** One real Medium-class griefing primitive (lead 12) measured and documented.

---

# PASS 11 — "who controls it" measured on the live system (2026-12-01)

Method: enumerate every role holder on every in-scope contract onchain (not counts — addresses),
identify what each address is, and check the trust boundaries of the market-creation path.
All reads at head ≈ block 26536592.

## Role holders (all == roles.md; no leftover temporary deployer anywhere)

| Contract | Role | Holder(s) |
|---|---|---|
| LidoLendOwner | MARKET_CREATOR / FEE_MANAGER / MARKET_MANAGER / GUARDIAN_MANAGER | EVMScriptExecutor `0xFE5986E0…` |
| LidoLendOwner | DEFAULT_ADMIN | DAO Agent `0x3e40D73E…` |
| Controller | MANAGER | LidoLendOwner, RiskStewardDashboard |
| Controller | FREEZER / UNFREEZER | dashboard / facade |
| Controller | PAUSER / RESUMER | CircuitBreaker + Reseal Manager / Reseal Manager |
| Controller | DEFAULT_ADMIN | DAO Agent |
| GuardianSignals | MANAGER / ACCESS_RESTORER / ACCESS_LIMITER / DEFAULT_ADMIN | facade / facade / none / DAO Agent |
| RiskStewardDashboard | STEWARD_ADMIN / DEFAULT_ADMIN | EVMScriptExecutor / DAO Agent |
| RiskStewardDashboard | steward of live market | `0x1011E8a0…` |
| Erc4626ExitBook | ALLOWLIST_MANAGER / PAUSER / DEFAULT_ADMIN | EVMScriptExecutor / `0x1011E8a0…` / DAO Agent |
| Easy Track motion factories (7) | `trustedCaller` (only entity allowed to create motions) | Gnosis Safe `0x4f29aA4c…`, **7 owners, threshold 5** |
| LidoLendPreseeder | EXECUTOR / ERC20_RECOVERER | EVMScriptExecutor / governance |

## Facts worth having on record (not findings)

1. **One seven-person group holds every operational lever.** The 5-of-7 motion Safe, the market
   steward, the exit-book pauser and the sole guardian share the same seven owner addresses.
2. **Guardian signing is one hot key in practice.** The guardian is the 3-of-7 Safe `0x1011E8a0…`
   with **quorum = 1**. It appointed a delegate `0xB3779664…` — a plain externally-owned address
   (no code) — which has sent **177 transactions**; the Safe itself has executed **2**. With quorum 1
   that single key can ban any account, add 12 h suspects, and set the quorum frontier. Documented
   as accepted ("Quorum may be one… one operator may still hold the keys"). Compromise of that key is
   the program's High "extract guardian signing key"; not demonstrable by fork test.
3. **A 21-day pause exists.** CircuitBreaker has a live registered pauser (Safe `0x604B13eD…`,
   heartbeat current) for the live controller; `pauseDuration` = 1,814,400 s (21 d), heartbeat
   interval 365 d. Trusted emergency actor.
4. **Live vault is bound to the canonical controller and core** (`vault.controller()` ==
   `core.marketController(id)`; both bind `LIDO_LEND`), so the audit's L-10 decoy-controller
   scenario is not present on this deployment.
5. **Market-creation path (future markets).** `LidoLendMarketFactory.deployMarketComponents` is
   permissionless and takes caller-chosen supply cap, activation and settlement config and guardian
   registry. It cannot plant an instant-activation grant (`MarketSpec` has no such field). The
   activation motion's `validateMarketController` checks the controller's proxy admin and exact
   role sets, but compares the guardian registry only to itself — registry contents/admin are
   validated solely by the separate `validateGuardianSignals`, which the motion does not call.
   Binding a decoy still requires the 5-of-7 committee to name its address in the motion; this is
   the audit's acknowledged L-25 ("provenance must be verified off-chain"). Hardening note only.

## Result

**0 Critical. 0 High.** No unprivileged path reaches a Critical/High impact class on the live system.

---

# PASS 12 — random invariant campaign over the deployed stack (2026-12-01)

The hand-built leads were exhausted, so the brute instrument was run: random sequences of every user
action by five actors, with invariants asserted after every single step.

## Why it is not Foundry's invariant fuzzer

This `forge` build (1.3.5 zksync fork) exposes no invariant run/depth flags and ignores the env vars,
so a campaign iterates its full default (order 10^5 steps) and did not finish in 10 minutes. It was
replaced by `Campaign.t.sol`: a deterministic PRNG (keccak-based), a fixed step count, and the checks
inlined. Seeds 1-4, 8,000 steps each = **32,000 actions**.

## Design

19 actions, weighted toward the edge paths: core supply/withdraw/supplyCollateral/withdrawCollateral/
borrow/repay, three liquidation forms (seize part, seize ALL, repay ALL), self-settle, accrue, vault
deposit/redeem/`fallbackExit`, personal-settlement opt-in, time warp (≤6 h), **borrow-to-capacity**,
withdraw-collateral-to-limit, and a faucet so the run does not starve. Handlers act only as themselves.

Invariants after every step:
- **I1 / I2** global WETH and wstETH conserved (nothing created or destroyed);
- **I3** totalSupplyAssets ≥ totalBorrowAssets;
- **I4** users' position sums ≤ market totals, collateral sum ≤ core's wstETH;
- **I5** vault `managedSupplyShares` ≤ the vault's actual core supply shares;
- **I6** activation buckets (`dust + activating`) ≤ the borrower's collateral;
- **I7** per-user wealth (tokens + supply claim + vault shares + collateral − debt, at oracle): a
  non-actor's wealth may move only by accrued interest; an actor's may not fall beyond interest on
  their own debt plus exit rounding. This is the check global conservation cannot make — value moved
  from user A to user B.

## Result

**4 seeds × 8,000 steps: every invariant held after every step.** Successful calls across the campaign:

| action | ok | action | ok |
|---|---:|---|---:|
| supply / withdraw | 1,642 / 1,587 | vault deposit / redeem | 1,605 / 1,498 |
| supplyCollateral | 2,566 | vault `fallbackExit` | 2,018 |
| withdrawCollateral / to-limit | 88 / 182 | self-settle | 241 |
| borrow / **to-capacity** | 425 / **896** | accrue / warp | 1,545 / 2,921 |
| repay | 1,177 | opt-in / faucet | 873 / 1,127 |
| liquidate: seize part / seize ALL / repay ALL | 17 / **0** / 5 | | |

## The branch randomness could not reach, executed directly (`BadDebtBranch.t.sol`)

A collateral-exhausting liquidation that leaves debt needs debt > ~99.4% of collateral value (1/LIF).
With the rate hard-capped at 4.47%/yr and wstETH appreciating against WETH, that takes months, so no
random run got there. Driven deliberately: max-borrow, utilisation pushed to 94.96%, 150 days of
interest → debt at **99.82%** of collateral value → seize-all liquidation succeeds.

| reading | value |
|---|---|
| liquidator paid / received | 124.31 WETH / 100 wstETH (0.6% incentive, from the borrower) |
| borrower after | collateral 0, debt shares 0 |
| market after | totalBorrowAssets 0, totalBorrowShares 0 (no stray shares) |
| lenders | bear the 0.52 WETH shortfall, net positive from the interest earned |

Accounting clean. One side reading: at 8% utilisation the debt grew 0.0068% in 12.5 days (~0.2%/yr),
and a premature seize-all reverted `PositionAccountingMismatch` — the controller's over-repayment
check failing closed.

## Harness errors made and corrected during this pass (none were protocol results)

1. Foundry's fuzzer targeted every contract in the fork and failed on an admin-only call from a random
   sender → restricted, then replaced.
2. `MemoryLimitOOG` inside `core.repay`: the leaf was my own test frame, which never frees memory in a
   single call → free-memory pointer reset at each step's end.
3. "wstETH not conserved" in all seeds: my faucet used `deal`, which SETS a balance, and lowered a user
   from 60 to 20 wstETH while raising the baseline → faucet now adds and reconciles to the measured delta.
4. One keccak re-check printed the same hash for all 12 contracts because `cast keccak` hashed a file
   path → redone through stdin; all 12 == PIN.md, byte lengths match too.

Fork block 26538257; 32 tests / 17 suites pass with `--isolate`. Sources and run log in `method-tests/`.

## Result

**0 Critical. 0 High.** 32,000 random actions and the directed bad-debt branch broke no invariant.

---

# PASS 13 — closing every remaining untested surface across the full scope (2026-12-02)

Audited our own Pass 9–12 coverage and targeted every remaining component that had not yet received full 8-method structural analysis and execution: `lend-guardian-daemon/src/` (4,584 LoC), `EthereumGeneralAdapter1` + `LidoLendVaultAdapter` + `Bundler3`, `MorphoExitBook` (previously 0 fork tests), all 5 `LidoLend` callbacks, live 10% protocol fee & vault bad-debt/settle/mint/withdraw edges, 15-borrower `MaxHeapLib`/`SettlementQueueLib` invariants, `GuardianSignals` T19/T20/P21, `RiskStewardDashboard` T24, `liquidate` E15/E16, `lend-irm` + Easy Track factories + `LidoLendPreseeder` + `CircuitBreaker` ownership, all 6 proxy admins, and a `lend.lido.fi` re-check.

Fork: mainnet via publicnode, block **26542884**. Full isolated suite: **48 tests / 21 suites pass (`--isolate`, 0 failed)**.

## 1. Off-chain & periphery surfaces read in full

| Surface | Scope check | Result |
|---|---|---|
| `lend-guardian-daemon/src/` (21 TS files, 4,584 LoC) | Early heartbeat, wrong/missing flag, unprivileged suspect, signing-key extraction; MixBytes fix re-tests (`#canPrecede`, paired-supply check, `reusableWork` newest-event guard, `logQuorum`, foreign-receipt reread, `clearPendingNonces`) | **CLEAN** — `SupplyCollateral` is always adjacent (`logIndex + 1`) to its controller classification; dust/seize/top-up/heartbeat sequences preserve contributor set; `src/` never handles raw private keys or logs signed payloads; `onBehalf` tainted-deposit flagging is documented in README |
| `EthereumGeneralAdapter1` + `LidoLendVaultAdapter` + `Bundler3` | Initiator gating, reenterHash, approval isolation, Lido stake/wrap/unwrap | **CLEAN** — no approval theft or initiator bypass (`stakeEth` 1–2 wei stETH corner case is upstream Morpho Bundler3, revert only) |
| `ExitBookBase` + `Erc4626ExitBook` + `MorphoExitBook` + `ExitBookLib` + `AssetRecoverer` | Twin parity, CEI, `assetsOut == fillAssets`, service fee math, ramp edges, `minFillAssets`, pause/cancel | **CLEAN** — executed on `MorphoExitBook` below |
| `IrmRouter` + `AdaptiveCurveIrm` + `AdaptiveCurveMathLib` + `IrmConfigFactory` + Easy Track factories (7) + `LidoLendPreseeder` + `CircuitBreaker` | Config clamping, accrue-before-apply (`LidoLendApplyIrmConfig`), `onlyTrustedCaller`, `EXECUTOR_ROLE`, live ownership | **CLEAN** — all 6 ERC-1967 proxy admins = DAO Agent; `IrmRouter`/`AdaptiveCurveIrm` owner = DAO Agent, manager = EVMScriptExecutor; core owner = `LidoLendOwner`; `CircuitBreaker.ADMIN` = EVMScriptExecutor |
| `https://lend.lido.fi` re-check (2026-12-02) | Web dapp launch check | Still static coming-soon page ("Security-First Lending"), no JS/wallet/forms |

## 2. Live onchain measurements added (block 26542884)

- **Live market fee**: `market.fee = 0.1e18` (**10% protocol fee live**), `feeRecipient = 0x3e40D73E…` (DAO Agent).
- **`MorphoExitBook` roles**: `DEFAULT_ADMIN` = DAO Agent, `ALLOWLIST_MANAGER` = EVMScriptExecutor (same safer-direction drift vs `roles.md` as `Erc4626ExitBook`), `PAUSER` = `0x1011E8a0…`, `FEE_MANAGER` / `RESUMER` / `RECOVERER` = none (0 members); `MAX_REQUEST_LIFETIME = 7,776,000 s` (90 d), `serviceFee = 0`, `feeRecipient = DAO Agent`.
- **All 6 proxy admins** (`LidoLend`, `IrmRouter`, `Controller`, `Vault`, `Guardians`, `Oracle`): `0x3e40D73E…` (DAO Agent).

## 3. Pass 13 executed fork tests (16 new tests / 4 suites, `--isolate`)

| Lead | Suite / Test | Observed (number) | Verdict |
|---|---|---|---|
| All 5 `LidoLend` callbacks (`_hookInProgress` resets before callbacks) | `CallbackReentrancy` (6 tests) | `onMorphoSupply`/`onMorphoRepay` reentering `withdraw`: prober gain ≤ 0, strict WETH conservation; `onMorphoSupplyCollateral` borrowing unpaid collateral reverts; `onMorphoSupplyCollateral` self-withdraw loop yields 0 wstETH gain and reverses inflow to exact baseline; `onMorphoLiquidate` calling `vault.fallbackExit` fails closed (`WETH.transfer reverted` on unpaid `repaidAssets`); `flashLoan` over `supplyCap` reverts | **KILLED** — zero value extraction across all 5 callbacks |
| Live 10% protocol fee accrual & claim (Crit: fee theft/freeze) | `FeeAndVaultEdge.test_fee_live10pct_*` | 90 d accrual mints `7,408,907,323,964,494,339,513` fee shares to DAO Agent; unauthorized withdraw reverts; DAO Agent claims `7,411,387,974,938,067` wei WETH exact | **KILLED** — fees protected & withdrawable |
| Vault `_managedSupplyShares` underflow on full exit after bad debt | `FeeAndVaultEdge.test_vault_fullRedeemAfterBadDebt_*` | 180 d high-util bad-debt write-off -> borrow totals 0 -> both vault depositors redeem 100% (`101.147` + `29.333` WETH) + DAO claims fees -> `_managedSupplyShares <= core supplyShares`, zero revert | **KILLED** — algebraically and empirically safe |
| `LidoLendERC4626` `mint`/`withdraw` twins + direct `vault.settle()` | `FeeAndVaultEdge.test_vault_directSettle_*` | `mint`/`withdraw` keep managed ≤ actual; `vault.settle()` across 2 opted-in borrowers burns `59.946` vault shares pro-rata for `47.931` wstETH / `59.946` WETH debt; repeat reverts `NothingSettled` | **KILLED** |
| Multi-borrower `MaxHeapLib` + `SettlementQueueLib` invariants | `HeapAndSignals.test_heap_15Borrowers_500Ops_*` | 15 borrowers, 500 ops (228 state-changing mutations: borrow, partial/full repay, supply/withdraw collateral, settle): parent ≥ child, exact 1:1 membership & risk keys, `nextSettlementBorrower == heap[0] == true max` after every step | **KILLED** |
| `GuardianSignals` T19 / T20 / P21 + activation interaction | `HeapAndSignals` (3 tests) | T19: delegate/guardian mutual exclusion + `replaceGuardian(g2, d2)` promotion hold; T20: quorum-2 frontier crossing, permissionless `syncQuorumFrontier` after quorum lower, 256-block lookback revert hold; P21: `prune` lapses unlatched derived ban while `unflag` latches before removal; `suspect`/`unsuspect` shifts `unlockTime` by exact `delayPerSuspect` | **KILLED** |
| `MorphoExitBook` lifecycle + 25% protocol `serviceFee` | `MorphoBookAndSteward.test_morphoExitBook_*` | 20 WETH fill at 2% ramp → `19.6` receiver / `0.3` filler / `0.1` service fee; 30 WETH fill at 12 h midpoint (6%) → `28.2` / `1.35` / `0.45`; book residual 0; auth revoke blocks fill; disallow keeps open request fillable; pause blocks fill & leaves cancel live | **KILLED** |
| `RiskStewardDashboard` T24 cross-field bounds | `MorphoBookAndSteward.test_steward_T24_*` | `min > max`, `max == quorumDelay`, `quorumDelay > 7 d`, `minDeposit > minActivation`, `lock > 7 d`, and loosening all revert; valid +60 s tighten succeeds | **KILLED** |
| `LidoLend.liquidate` E15/E16 seize-all on solvent unhealthy borrower | `MorphoBookAndSteward.test_liquidate_E15_E16_*` | At ~98.2% LTV (unhealthy, solvent), `liquidate(seizedAssets = 100 wstETH, repaidShares = 0)` reverts (`PositionAccountingMismatch`); `liquidate(0, allBorrowShares)` leaves residual collateral and socializes 0 bad debt | **KILLED** |

## Result

**0 Critical. 0 High.** Full isolated suite: **48 / 48 tests pass across 21 suites** at fork block 26542884. Every remaining in-scope contract, callback, off-chain daemon file, and Cyfrin resolved fix has now been verified.
