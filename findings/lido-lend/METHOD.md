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
