# Core staking family — Lido, stETH, Accounting, WithdrawalQueue, oracle stack

Family: `core/contracts/0.4.24/{Lido,StETH,StETHPermit}.sol`, `core/contracts/0.8.9/{Accounting,
Burner,DepositSecurityModule,EIP712StETH,LidoExecutionLayerRewardsVault,LidoLocator,OracleDaemonConfig,
TriggerableWithdrawalsGateway,WithdrawalQueue*,WithdrawalVault*}.sol`, `core/contracts/0.8.9/oracle/*`
(AccountingOracle, HashConsensus, ValidatorsExitBusOracle), `core/contracts/0.8.9/sanity_checks/*`,
`core/contracts/0.8.9/proxy/*`.

## 1. PROMISE LIST — written from the official docs ONLY (2026-12-06), before any function body was opened

Sources: `reference/docs/{lido,accounting,withdrawal-queue-erc721,oracle-report-sanity-checker,
hash-consensus,accounting-oracle,deposit-security-module,burner,triggerable-withdrawals-gateway}.txt`.

### Lido and stETH

| # | Promise (docs) | Mechanism meant to keep it | Method to attack |
|---|---|---|---|
| L1 | Sending ETH to Lido mints stETH to the sender equal to the ETH submitted | `submit` mints shares = ETH / share rate | edge (share rate rounding, 1 wei, first shares), twin with burn |
| L2 | Buffered ether is used for withdrawals first or deposited; nothing leaves the buffer except those two paths | `withdrawDepositableEther` only callable by StakingRouter; WQ finalize | follow the value, who controls |
| L3 | `withdrawDepositableEther`: only StakingRouter; reverts if depositing is not allowed, amount is zero or exceeds depositable ether; forwards to `StakingRouter.receiveDepositableEther()` in the same call; stored deposits reserve decreases accordingly | role + `canDeposit()` + amount check | who controls (`canDeposit` inputs), twin (pull vs finalize) |
| L4 | Buffer split: depositsReserve = min(buffered, storedReserve); withdrawalsReserve = min(buffered − depositsReserve, unfinalizedStETH); unreserved = rest; depositable = depositsReserve + unreserved | arithmetic in getters + state | edge (each `min` at equality, reserves > buffer), run twice |
| L5 | "Withdrawals are prioritized over deposits": ether can't be deposited while withdrawal requests can be fulfilled | `canDeposit()` / depositable-ether formula excludes withdrawals reserve | break the promise (does the formula actually protect unfinalized stETH when unreserved < 0?) |
| L6 | Deposits reserve "guarantees ether availability for stake rebalancing … regardless of withdrawal demand"; restored to target on each oracle report; lowering the target reduces the reserve immediately, increases apply only at the next report | `setDepositsReserveTarget` (BUFFER_RESERVE_MANAGER_ROLE) + report hook | who controls, regime boundary (commit request before report, execute after) |
| L7 | Depositing is allowed when the protocol is not stopped and bunker mode is not active | `canDeposit()` reads `isStopped()` and WQ bunker flag | who controls bunker mode (ORACLE_ROLE) |
| L8 | totalPooledEther = buffered + CL balance + CL pending + deposited-since-report + external ether; totalSupply == totalPooledEther | getters over stored fields | follow the value (each term independently movable?) |
| L9 | External (stVault) shares are tracked separately from core-pool shares "to keep the core pool solvent while allowing overcollateralized minting"; capped by `maxExternalRatioBP` | external share/ether accounting + cap check in VaultHub | twin (internal vs external), edge (cap at one atom) — boundary with stVaults family |
| L10 | `receiveELRewards` can be called only by the EL rewards vault; `receiveWithdrawals` only by the WithdrawalVault | sender checks | who controls (can anyone make the vaults send?), twin (two receivers, same clamp?) |
| L11 | `stop()` / `resume()` / `pauseStaking()` / `resumeStaking()` / staking limit are role-gated; while staking is paused `submit` and the fallback revert | roles (Aragon ACL on 0.4.24) + paused flag | who controls each lever and what it does to pending user actions (approvals, transfers, WQ) |
| L12 | Staking rate limit: reverts on `_maxStakeLimit == 0`, `>= 2^96`, `< increasePerBlock`, ratio `>= 2^32`; returns 2^256−1 when unlimited, 0 when paused or exhausted | `StakeLimit` lib | edge (limit at one wei, growth per block, re-set mid-block) |
| L13 | stETH balances are shares × totalPooledEther / totalShares; shares minted on deposit, burned on redemption; no Transfer events on rebase | share math in StETH | edge (rounding direction of mint vs burn vs transferShares) |
| L14 | ERC-20 requirements: no zero recipient, no transfer to stETH itself, balance ≥ amount, allowance ≥ amount, contract not paused; infinite allowance (2^256) is not decremented | checks in StETH | edge (allowance at 2^256−1, `transferSharesFrom` deducts token allowance), run twice |
| L15 | ERC-2612 permit: spender non-zero, deadline in the future, valid secp256k1 signature by owner over EIP-712 args, owner's current nonce; ERC-1271 for contract owners | EIP712StETH + permit in StETH | who controls (chain-id in domain, nonce), twin (permit vs approve) |
| L16 | `transferToVault` always reverts (no Aragon recovery of stETH by the DAO) | override | who controls (any other recovery path on Lido? AragonApp `recover`?) |
| L17 | A rebase happens only when an oracle report is applied; holder balances change daily with reports | only `handleOracleReport` path updates CL state | who controls (any other writer of CL balance fields / total pooled ether?) |

### Accounting (new in v4)

| # | Promise | Mechanism | Method |
|---|---|---|---|
| A1 | `handleOracleReport` can only be called by the AccountingOracle | sender check | who controls |
| A2 | Report timestamp must not be in the future (upper bound) | `IncorrectReportTimestamp` | edge (timestamp == bound) |
| A3 | Internal shares can never become zero | `InternalSharesCantBeZero` | edge (1 share), who controls (can external internalization shrink internal shares?) |
| A4 | Report steps run in a fixed order: sanity checks → Burner.requestBurnShares → Lido.processClStateUpdate → VaultHub.decreaseInternalizedBadDebt + Lido.internalizeExternalBadDebt → Burner.commitSharesToBurn → Lido.collectRewardsAndProcessWithdrawals → fee mint + StakingRouter.reportRewardsMinted → post-rebase receiver → emitTokenRebase | sequenced internal calls | run twice (idempotence), twin (quote `simulateOracleReport` vs execute) |
| A5 | `simulateOracleReport` (view) returns exactly what `handleOracleReport` will apply | same math function | twin (quote vs execute: simulation uses `badDebtToInternalize()`, execution uses `…ForLastRefSlot()`) |
| A6 | Fees are minted as shares only when due and distributed to module recipients and the treasury exactly as computed | FeeDistribution | follow the value (fee on negative rebase? rounding? module recipient = zero?) |
| A7 | Bad debt of stVaults is internalized (moved onto the core pool) only up to what VaultHub reports for the last ref slot | VaultHub calls | boundary (stVaults family owns the other side) |

### WithdrawalQueueERC721

| # | Promise | Mechanism | Method |
|---|---|---|---|
| W1 | Each request is 100 wei … 1000 ETH (wstETH path: by pooled-eth value) | MIN/MAX constants checked per amount | edge (100 wei exactly; 1000 ETH + 1 wei; wstETH rounding) |
| W2 | Withdrawal amount is limited to the stETH transferred at request time; no rewards accrue in the queue | shares recorded at request; payout = stETH amount | follow the value |
| W3 | A request can be claimed only by its owner, only once finalized and not claimed | `isFinalized`, `isClaimed`, owner check | run twice (double claim, claim + transfer), who controls (approve/operator) |
| W4 | Finalization is FIFO, in batches, at the reported share rate; ether needed is `prefinalize()`'s `ethToLock`; `msg.value` ≤ sum of unfinalized stETH up to the last id; only FINALIZE_ROLE; reverts while paused | `finalize`, `prefinalize` | twin (prefinalize vs finalize), edge (share rate above/below 1e27 by one wei), who controls (`_maxShareRate` from oracle) |
| W5 | Withdrawals are prioritized over deposits (buffer serves withdrawals first) | bunker mode + Lido depositable formula | break the promise (measure reality on the fork) |
| W6 | Bunker mode is set by the oracle (ORACLE_ROLE) from report data; all timestamps in `onOracleReport` must be in the past | `onOracleReport` | who controls (what does a wrong bunker flag do to deposits and timelock) |
| W7 | Pause blocks requests and finalization but NOT claiming | `whenNotPaused` on request/finalize only | twin (pause vs claim), plant one share (a paused queue with unfinalized NFTs) |
| W8 | `calculateFinalizationBatches` never returns batches that spend more than the remaining ETH budget or break the share-rate rule | loop with budget | edge (budget one wei short), run twice |
| W9 | unstETH follows ERC-721: no zero from/to, exists and owned by `_from`, operator approval, safe transfer to contracts only if they implement `onERC721Received` | ERC721 checks | who controls (receiver reentrancy into claim?) |

### OracleReportSanityChecker

| # | Promise | Mechanism | Method |
|---|---|---|---|
| S1 | Reported withdrawal-vault / EL-rewards-vault balances are not greater than the actual vault balances | `Incorrect…VaultBalance` reverts | measure reality (donation to vaults between report and submission) |
| S2 | Reported shares-to-burn ≤ shares marked in Burner | `IncorrectSharesRequestedToBurn` | twin with Burner counters |
| S3 | CL pending balance ≤ Lido-funded pending + `externalPendingBalanceCapEth`; activated from pending queue ≤ appeared-per-day limit prorated + 2048 ETH; total CL balance increase ≤ annual limit; exited per day ≤ limit; exit balance per report ≤ limit | limits list | edge (each limit at one unit), measure reality (live limits) |
| S4 | Negative rebase needs the second-opinion oracle: CL balance and withdrawal vault balance within limits, report ready | second opinion checks | who controls (second opinion oracle address), measure reality (lag) |
| S5 | Simulated share rate provided by the oracle must be within `simulatedShareRateDeviationBPLimit` of the actual | `checkSimulatedShareRate` | twin (daemon simulation vs on-chain) |
| S6 | CL balance decrease check over a sliding window up to 36 days: expected = baseline + deposits − actual CL withdrawals | snapshots per report | run twice across the boundary (window entry/exit), measure reality |
| S7 | `checkAccountingOracleReport` only from Accounting | sender check | who controls |
| S8 | Extra-data items: sizes, node-operator counts, item ordering, exited-validator counts per report | reverts `TooMany…`, `IncorrectRequestFinalization` | edge |
| S9 | Limits can only be set within allowed ranges by ALL_LIMITS_MANAGER_ROLE | `setAllLimits` validation | who controls |

### HashConsensus / AccountingOracle / ValidatorsExitBusOracle

| # | Promise | Mechanism | Method |
|---|---|---|---|
| H1 | A consensus report for a ref slot requires ≥ quorum distinct members' identical hashes | vote counting per slot | who controls (member add/remove mid-frame; quorum change; run twice in both orders) |
| H2 | HashConsensus never pushes a report for a slot ≤ `getLastProcessingRefSlot` of the processor; never accepts member reports for a slot ≤ last processed ref slot | processor check | run twice (same slot twice), regime boundary (frame change) |
| H3 | Only members report; fast lane limits WHO can report WHEN in the first part of a frame; "no guarantee that only fast-lane members can report" — explicitly not a security control | fast-lane subset | measure reality (live members, quorum, fast-lane length) |
| H4 | `submitReportData`: sender is a consensus member; contract version, consensus version and report hash must match the consensus report for the current ref slot; deadline must not have passed | checks in AccountingOracle | who controls (SUBMIT_DATA_ROLE bypass?), edge (deadline == now) |
| H5 | Per-module validator balances must sum to the total CL balance; all modules in registration order; exited validator counts pre-checked against exit bus and sanity checker | StakingRouter + sanity checker calls | boundary (modules family owns StakingRouter) |
| H6 | Extra data of a report cannot be processed after its deadline passes or a newer report arrives; deprecated type 1 reverts | `submitReportExtraData*` checks | regime boundary (extra data straddling two reports) |
| H7 | Exit bus oracle records exit requests with data safety limits and exposes the last requested index per module; only the HashConsensus report triggers delivery | `updateSigningData` / `readExitRequestData` | edge (index at one past the end), who controls (oracle quorum) |

### DepositSecurityModule

| # | Promise | Mechanism | Method |
|---|---|---|---|
| D1 | Deposits need quorum guardian signatures over (deposit root, block number, staking module nonce, keys); root and nonce must equal on-chain values | `depositBufferedEther` checks | who controls (guardian set, quorum), twin (DSM vs StakingRouter.deposit called by someone else?) |
| D2 | Signatures sorted ascending by guardian; guardian must be in the set; ERC-1271 validated; `blockhash(blockNumber)` must match and be non-zero | checks | edge (blockNumber 256 blocks back), run twice (same signature twice = replay?) |
| D3 | Minimum distance between deposits is enforced and reset when a deposit is made to ANY module; a single guardian can pause deposits; anyone with a guardian's signed pause message can pause within the validity window | `pauseDeposits`, `depositPauseMarginBlocks` | who controls (griefing by pause is a lever; trusted), twin (pause vs resume) |
| D4 | Unvetting keys requires a guardian (or guardian signature) and on-chain nonce | `unvetSigningKeys` | who controls |

### Burner, vaults, EIP-712 helper, TriggerableWithdrawalsGateway, LidoLocator, proxies

| # | Promise | Mechanism | Method |
|---|---|---|---|
| B1 | Shares are burned only by the Burner contract and only from its own balance; `commitSharesToBurn` only from Accounting and ≤ cover + non-cover requested | role + counters | twin (request vs commit: cover vs non-cover counters), edge (one share) |
| B2 | `requestBurnMyShares` moves shares in and increments the non-cover counter by the same amount; irreversibly locked | transferFrom + counter | follow the value (shares held on Burner not covered by counters = excess; recoverable only by RECOVER* roles) |
| B3 | EL rewards vault and WithdrawalVault pay out only to Lido; anyone can send | `withdraw` sender check | who controls (EIP-7685 withdrawal path on WithdrawalVault), follow the value |
| B4 | TWG: only role holders add full-withdrawal requests; rate limit per frame; refunds redundant trigger fee; pausable via CircuitBreaker | roles + limit lib | who controls, edge (limit at one request) |
| B5 | LidoLocator holds the address book; changing a location needs governance | immutability / proxy upgrade | who controls (measure live config vs docs) |
| B6 | OssifiableProxy: `proxy_`, `upgradeTo` gated by proxy admin; `proxy_getImplementation` | admin check | who controls (admin of every core proxy) |

## 2. Bucket table — every place value can sit

Live values at fork block 26571064 (`tests/Measure.t.sol`): stETH supply 9,672,669.76 · total shares 7,731,318.93
(internal 7,726,807.11 / external 4,511.82) · internal share rate 1.251102 ETH per share · Lido contract balance
10,460.50 ETH (= buffered counter) · WithdrawalVault 3,183.33 ETH · ELRewardsVault 531.83 ETH · WQ locked 24,564.66 ETH
(= WQ balance) · WQ unfinalized 91,332.35 stETH in 435 requests · staking rate limit 150,000 ETH per 6,400 blocks.

| # | Bucket | Where it sits | What backs it | Can a later action reverse it? | Is it net of what it paid out? | Where a residual exits | Lead |
|---|---|---|---|---|---|---|---|
| B1 | stETH shares of users | `shares[account]` in Lido | internal share rate × shares | n/a | n/a | transfer, wrap, withdrawal request | — |
| B2 | wstETH | WstETH contract's stETH shares | 1 wstETH = 1 share | unwrap | yes | unwrap | — |
| B3 | Buffered ether | Lido counter (low 128 bits) **and** Lido balance | internal ether | no — leaves only to CL deposit, WQ lock; grows from submits, vault pulls, VaultHub rebalance | yes (same-tx counter update in `collectRewardsAndProcessWithdrawals`) | CL deposit contract, WQ | C-1 |
| B4 | Unaccounted ETH on Lido | Lido balance − buffered counter (forced sends, self-destruct) | nothing | no | n/a | **none — permanently stuck** | C-8 |
| B5 | WithdrawalVault balance | WV contract | stETH (until the report pulls it) | only Lido `withdrawWithdrawals` | yes | Lido buffer; EIP-7002 fees paid by requester | C-9 |
| B6 | ELRewardsVault balance | ELV contract | stETH (until pulled) | only Lido `withdrawRewards` | yes | Lido buffer | — |
| B7 | Deposits in flight | `depositedPostReport` (128 bits) | ETH already in the deposit contract, not yet in a report | reset at `processClStateUpdate` | yes | CL balances at the next report | C-10 |
| B8 | CL validators + pending balance | two 128-bit counters set by the report | CL validators | oracle only | yes | — | oracles |
| B9 | External ether | stVault ETH behind external shares | vault assets | VaultHub mint/burn/rebalance | per VaultHub | VaultHub | stvaults |
| B10 | Unfinalized withdrawal requests | WQ queue (uint128 stETH + shares per request) | stETH shares held by WQ until finalization | no (NFT transferable) | yes | finalize → claim | C-2 |
| B11 | Locked ether in WQ | WQ balance, `lockedEtherAmount` | finalized unclaimed requests | no | yes (`locked −= paid`) | claim by NFT owner | C-3 |
| B12 | WQ dust | WQ balance − `lockedEtherAmount` | rounding of discounted claims | no | n/a | **none — stuck in WQ** (0 today) | C-4 |
| B13 | Shares requested to burn | Burner counters (cover / non-cover) | stETH shares held by Burner | no | yes (`commitSharesToBurn ≤ requested`) | burned at the next report; excess → treasury | — |
| B14 | Fee shares | minted in the report | rebase reward | no | yes | treasury / module recipients | oracles |
| B15 | Stray ERC-20 / ERC-721 | Burner, WV, ELV balances | — | — | — | treasury via `recover*` (anyone) | — |

**Hedged round trip (C-0):** stake X → request X → finalize X → claim X must leave every bucket unchanged
(buffered: +X −X; WQ locked: +X −X; total shares: +s −s). Executed in `tests/CoreLeads.t.sol`.

## 3. Twin matrix

| # | Pair | Clamp on the left | Clamp on the right | Same snapshot? | Lead |
|---|---|---|---|---|---|
| T1 | `submit` ↔ `withdrawDepositableEther` | staking not paused; ≤ current stake limit; `msg.value != 0` | caller = StakingRouter; ≤ depositsReserve + unreserved; `canDeposit()`; `amount != 0` | both read the live rate / live buffer | C-5 |
| T2 | `submit` ↔ WQ `requestWithdrawals` | shares = floor(ETH · D / N) | shares = floor(ETH · D / N); 100 wei ≤ amount ≤ 1,000 stETH | yes (same tx rate) | C-2 |
| T3 | WQ `request` ↔ WQ `claim` | stETH and shares stored at request time | pays `rate(request) > maxShareRate ? shares·maxShareRate : stETH` | claim reads its own checkpoint | C-2, C-3 |
| T4 | WQ `prefinalize` (one price for the whole range) ↔ `claim` (price per request) | etherToLock = aggregate rate > max ? Σshares·max : ΣstETH | Σ min(stETHᵢ, sharesᵢ·max) | yes | C-3 |
| T5 | WQ `finalize` ↔ `claim` | `locked += msg.value`, `msg.value ≤ ΣstETH` | `locked −= paid`, paid only once (`claimed`) | yes | C-3 |
| T6 | Burner `requestBurnShares` ↔ `commitSharesToBurn` | counter += shares actually transferred | burn ≤ cover+nonCover requested; burn ≤ own balance | yes | — |
| T7 | `mintExternalShares` (limit −, ext +) ↔ `burnExternalShares` (limit +, ext −) ↔ `rebalanceExternalEtherToInternal` (ext −, buffer +) | ratio ≤ max 30 %; stake limit | stake limit `+` (not capped at max) | live rate | stvaults (sent) |
| T8 | `_decreaseStakingLimit` (submit **and** mintExternalShares) ↔ `_increaseStakingLimit` (burnExternalShares) | floor 0, ≤ current | not capped at `maxStakeLimit` | live | stvaults (sent) |
| T9 | `_spendDepositableEther` (counter += deposit) ↔ `processClStateUpdate` (drops deposits up to the refSlot) | deposit any time | frame nonce decides what is dropped | frame read from AccountingOracle | C-10 (oracle data) |
| T10 | ELV `receive` (anyone) ↔ `withdrawRewards` (Lido only) | — | ≤ balance | yes | — |
| T11 | WV `receive` (anyone) ↔ `withdrawWithdrawals` (Lido only) / EIP-7002 fee (TWG only, `preservesEthBalance`) | — | ≤ balance | yes | v41 |
| T12 | DSM `depositBufferedEther` ↔ `pauseDeposits` | quorum signatures over root/nonce/blockhash; min distance across all modules | one guardian; intent ≤ 6,646 blocks old | same block | — |
| T13 | stETH `permit` ↔ `approve` | nonce, deadline, ERC-1271 for contracts | — | same slot | C-11 |
| T14 | WstETH `wrap` ↔ `unwrap` | floor both ways | floor both ways | same tx rate | C-6 |
| T15 | Lido `stop` ↔ `resume` | stop ⇒ staking paused | resume ⇒ staking resumed | — | C-12 |
| T16 | `pauseStaking` ↔ `burnExternalShares` while paused | submit blocked | burn allowed (by design) | — | stvaults |
| T17 | single ↔ batch | WQ `requestWithdrawals`: each amount checked in the loop; empty array = no-op | finalize is one range | — | C-2 |
| T18 | `simulateOracleReport` (view, refSlot values) ↔ `handleOracleReport` (state, adjusted values) | `badDebtToInternalize()`, all deposits | `…ForLastRefSlot()`, deposits after refSlot only | **different inputs by design** | oracles |
| T19 | stETH `transferFrom` allowance (token units, floor) ↔ shares moved | floor(shares·rate) spent | shares moved may be worth ≤ 1 wei more | same tx | C-13 |

## 4. Edge list

| # | Edge | What the code does at the edge | Reachable? | Lead |
|---|---|---|---|---|
| E1 | 0 ETH submit / 0-value wrap / 0 claim | `ZERO_DEPOSIT`, `can't wrap zero`, `ZERO_AMOUNT` | guarded | C-6 |
| E2 | `wrap(1 wei stETH)` at rate 1.2511 | mints **0** wstETH and takes 1 wei stETH | yes, self-loss of 1 wei | C-6 |
| E3 | withdrawal request of 100 wei stETH | 79 shares; claim divides by 79 | yes | C-2 |
| E4 | a request with **0 shares** (`_calcBatch` divides by shares) | finalize/claim revert | needs share rate ≥ 100 ETH per share; live 1.2511 | C-2 (measured, not reachable) |
| E5 | `finalize` with `msg.value` above ΣstETH | `TooMuchEtherToFinalize` | guarded | — |
| E6 | `finalize` with `msg.value` **below** Σ claims | accepted on-chain; later claims revert `NotEnoughEther` | only Accounting sends ETH and it computes the exact `prefinalize` value | C-3 |
| E7 | `maxShareRate = 0` in finalize | claims pay 0 | only Accounting; `checkSimulatedShareRate` | oracles |
| E8 | cumulative sums `uint128` | checked arithmetic reverts | needs 2^128 wei | no |
| E9 | stake limit: `_increaseStakingLimit` pushes `prevStakeLimit` above `maxStakeLimit` | effective limit = current + amount, decays to max | needs VaultHub burn | stvaults (sent) |
| E10 | `_getMaxMintableExternalShares` at max = 10,000 / 0 | `uint(-1)` / 0 | live 3,000 | — |
| E11 | `_calculateTotalProtocolFeeShares` divides by `postInternalEther − feeEther` | underflow revert | needs total fee near 100 %; live 9.99 % | no |
| E12 | NFT transferred to the WQ itself with `transferFrom` | request can never be claimed (owner = WQ) | yes, self-loss | C-14 |
| E13 | request created with `_owner` = WQ / Lido / a token contract | same as E12 | yes, self-loss | C-14 |
| E14 | claim recipient reverts | claim reverts; owner may transfer the NFT and retry | yes | C-15 |
| E15 | re-enter `claim` / `request` from `onERC721Received` or `_sendValue` | state written before the external call | yes | C-15 |
| E16 | forced ETH to Lido (self-destruct) | balance > counter; never counted, never spendable | yes, attacker loss | C-8 |
| E17 | frame changes between a CL deposit and the report | `depositedNextReport` reset by nonce | oracle data | C-10 |
| E18 | WQ paused vs bunker vs turbo | request+finalize blocked when paused; claim always allowed | roles | C-16 |

## 5. Who-controls table (every external function × actor)

| Contract | Function | Nobody | Holder / NFT owner | Role holder | Notes |
|---|---|---|---|---|---|
| Lido | `submit`, fallback | ✓ mints at live rate, ≤ stake limit | | | stake limit live 150,000 ETH / 6,400 blocks |
| Lido | `transfer`, `transferFrom`, `transferShares(From)`, `approve`, `permit`, `increase/decreaseAllowance` | | ✓ | | blocked when stopped |
| Lido | `pauseStaking` | | | STAKING_PAUSE_ROLE | |
| Lido | `resumeStaking`, `setStakingLimit`, `removeStakingLimit`, `setMaxExternalRatioBP` | | | STAKING_CONTROL_ROLE | |
| Lido | `setDepositsReserveTarget` | | | BUFFER_RESERVE_MANAGER_ROLE = DAO Agent (live) | lowering applies at once |
| Lido | `stop` / `resume` | | | PAUSE_ROLE / RESUME_ROLE | manager of all five roles = DAO Agent |
| Lido | `receiveELRewards` / `receiveWithdrawals` | ✗ | | ELV / WV | |
| Lido | `withdrawDepositableEther` | ✗ | | StakingRouter only | |
| Lido | `mintShares`, `processClStateUpdate`, `collectRewardsAndProcessWithdrawals`, `emitTokenRebase`, `internalizeExternalBadDebt` | ✗ | | Accounting only | |
| Lido | `burnShares` | ✗ | | Burner only | |
| Lido | `mintExternalShares`, `burnExternalShares`, `rebalanceExternalEtherToInternal` | ✗ | | VaultHub only | stvaults |
| Lido | `transferToVault` | always reverts | | | |
| WQ | `requestWithdrawals`, `…WstETH`, `…WithPermit` | ✓ pays stETH, gets NFT for `_owner` | | | 100 wei – 1,000 stETH each |
| WQ | `claimWithdrawal(s)`, `claimWithdrawalsTo` | ✗ | ✓ NFT owner | | works when paused |
| WQ | `transferFrom`, `safeTransferFrom`, `approve`, `setApprovalForAll` | | ✓ owner / operator | | |
| WQ | `finalize` | ✗ | | Lido only (FINALIZE_ROLE) | |
| WQ | `onOracleReport` | ✗ | | AccountingOracle | |
| WQ | `pauseFor`, `pauseUntil`, `resume` | ✗ | | Reseal Manager + CircuitBreaker / Reseal Manager | live |
| WQ | `setBaseURI`, `setNFTDescriptorAddress` | ✗ | | MANAGE_TOKEN_URI_ROLE (no member live) | |
| WQ | `calculateFinalizationBatches`, `prefinalize`, views | ✓ view | | | |
| Burner | `requestBurnMyStETH(ForCover)`, `requestBurnMyShares` | ✗ | | 3 CSM Accounting contracts only (**not** everyone, live) | |
| Burner | `requestBurnShares(ForCover)` | ✗ | | Accounting only | |
| Burner | `commitSharesToBurn` | ✗ | | Accounting only | |
| Burner | `recoverExcessStETH`, `recoverERC20`, `recoverERC721` | ✓ to treasury | | | |
| WstETH | `wrap`, `unwrap`, `permit`, ERC-20 | | ✓ | | |
| WstETH | `receive` | ✓ submits and wraps | | | |
| WV | `withdrawWithdrawals` | ✗ | | Lido only | |
| WV | `addWithdrawalRequests`, `addConsolidationRequests` | ✗ | | TWG / ConsolidationGateway | `preservesEthBalance` |
| WV / ELV | `receive`, `recoverERC20`, `recoverERC721` | ✓ | | | |
| ELV | `withdrawRewards` | ✗ | | Lido only | |
| DSM | `depositBufferedEther` | ✓ with quorum of guardian signatures | | | quorum 4 (live) |
| DSM | `pauseDeposits`, `unvetSigningKeys` | ✓ with one guardian signature | | guardian directly | |
| DSM | owner parameters | ✗ | | owner | |
| StakingRouter | `deposit` | ✗ | | DSM only | |
| StakingRouter | `topUp` | ✗ | | TopUpGateway only | v4.1 |
| StakingRouter | module and role management | ✗ | | DAO roles | |

## 6. Prior-audit table

18 reports were pulled from `github.com/lidofinance/audits` and converted to text. The full tables of all
18 are in the repository: reports 00–08 in [audits-partA.md](audits-partA.md) (201 rows) and reports 09–17 in
[audits-partB.md](audits-partB.md) (274 rows). What follows was extracted directly from the findings tables of
the two reports that cover the deployed code (V3/V4) while the digests were running: MixBytes V3 (12-2025,
report 03) and Certora V3 (12-2025, report 02). Statuses are the reports' own words.

### MixBytes V3 (12-2025) — report 03

| ID | Severity | Title (shortened) | Status | Contract | Lead |
|---|---|---|---|---|---|
| H-1 | High | Delayed bunker-mode activation after bad-debt internalization (report can be front-run) | Acknowledged | VaultHub → WQ | R-1 |
| M-1 | Medium | `internalizeExternalBadDebt` overestimates protocol losses | Acknowledged | Lido | R-2 |
| M-2 | Medium | Incorrect balance-increase calculation due to validators' exit | Acknowledged | Accounting / sanity checker | oracles (not audited) |
| M-3 | Medium | Vault activation possible during bunker mode | Acknowledged | VaultHub | stvaults |
| **M-4** | Medium | Staking can be resumed while the protocol is stopped (core invariant broken) | **Fixed** | Lido | R-3 |
| M-5 | Medium | `smoothenTokenRebase` ignores `badDebtToInternalize` | Acknowledged | sanity checker / Accounting | oracles (not audited) |
| L-1 | Low | Max external shares ratio update can be front-run | Acknowledged | Lido / VaultHub | stvaults |
| L-2 | Low | No minting cap on `mintShares` | Acknowledged | Lido (Accounting only) | R-4 |
| L-3 | Low | Incorrect comment on validator count | Fixed | StakingRouter | — |
| L-4 | Low | Inconsistent accessor for packed storage slot | Fixed | StakingRouter | — |
| **L-5** | Low | Missing upper bound on total shares during mint | **Fixed** | Lido / StETH | R-5 |
| L-6 | Low | Vault data can be updated repeatedly without restriction | Fixed | LazyOracle | stvaults |
| L-7 | Low | Sanity check ignores time since last report | Acknowledged | sanity checker | oracles (not audited) |
| L-8 | Low | Unsafe downcast of share limit in group registration | Fixed | OperatorGrid | stvaults |
| L-9 | Low | Function visibility can be changed | Fixed | vaults | stvaults |
| L-10 | Low | Arithmetic style | Acknowledged | — | — |
| L-11 | Low | Return value of `withdrawRewards` ignored | Acknowledged | Lido | R-6 |
| L-12 | Low | Misleading comment in `OperatorGrid.changeTier()` | Fixed | OperatorGrid | stvaults |
| L-13 | Low | `sharesToMintAsFees` missing from the smoothing limit (pulled EL rewards limited) | Acknowledged | sanity checker | oracles (not audited) |

### Certora V3 (12-2025) — report 02 (core-relevant rows only; the other rows are VaultHub / OperatorGrid / LazyOracle → stVaults family)

| ID | Severity | Title (shortened) | Status | Lead |
|---|---|---|---|---|
| M-01 | Medium | Division by zero DoS when internal shares reach zero | Fixed | R-7 |
| M-03 | Medium | Wrong order of external-shares update corrupts rebase events | Fixed (PR #1403, fix review: Fixed) | R-8 |
| M-04 | Medium | stETH contract can receive external shares, breaking the transfer block | Fixed | R-8 |
| M-06 | Medium | Rebase smoothing uses total shares instead of internal | not read (code passes internal) | R-9 |
| M-07 | Medium | Smoothing ignores bad-debt internalization | Acknowledged | oracles (not audited) |
| M-08 | Medium | Fee recipients partially absorb bad debt in the same report | Acknowledged | oracles (not audited) |
| M-19 | Medium | Staking limits bypass via external-ether rebalancing | Acknowledged | X-1 (stvaults) |
| L-09 | Low | Reverse limiting order in sanity checker | Acknowledged | oracles (not audited) |
| L-10 | Low | If share rate is below 1 anyone can transfer shares from anyone else | Acknowledged | R-10 |

### Audit-driven leads (step 3 → step 5)

| ID | Report item | What was re-tested | Result | Verdict |
|---|---|---|---|---|
| R-1 | 03 H-1 (Ack) | new consequence: a user requests just before a report that carries a loss | `test_C3b`: request at the higher rate, range finalized at 90 % → claim 0.899999999999999997 per 1 stETH. The request is valued at the post-report rate, so front-running the report gives **0** gain on the queue | KILLED for the WQ (vault-side exits belong to stvaults) |
| R-2 | 03 M-1 (Ack) | overestimation gives a gain path | executed 2026-12-07 (`tests/RetestA.t.sol`, A-M1; the prank of Accounting models the documented emergency act and is not an exploit step): internalizing 1,000 shares drops total pooled ether by 1251.670702114610342061 ETH against 1251.102152131274421270 ETH of share value — an excess of 0.568549983335920791 ETH, equal to the debt times (remaining external shares ÷ internal shares), 0.0454 % at the fork block; the formula x·IE·TS/(IS·(IS+x)) (every share revalued at the lower internal rate) matches within 1 wei; total shares unchanged; a plain account gets `APP_AUTH_FAILED` | REAL as accounting (acknowledged), no attacker path: Accounting only, nobody receives the excess; supersedes the earlier closure by reading |
| R-3 | 03 M-4 (Fixed) | staking resumable while stopped | `Lido.resumeStaking()` carries `_whenNotStopped()` (`Lido.sol:366`); the Lido implementation is an **EXACT** byte match at the tag, so the deployed code has it. `resume()` resumes both; `mintExternalShares` → `_decreaseStakingLimit` requires staking not paused | fix present in deployed bytes; dynamic test UNTESTABLE (no PAUSE_ROLE holder available to produce the stopped state) |
| R-4 | 03 L-2 (Ack) | unlimited `mintShares` | only Accounting can call it (`test_C9`: plain account reverts `APP_AUTH_FAILED`) | KILLED for access |
| R-5 | 03 L-5 (Fixed) | total-share overflow on mint | `_mintShares` has `SHARES_OVERFLOW` (`StETH.sol:523`); EXACT/IMMUT byte match | KILLED (byte-level) |
| R-6 | 03 L-11 (Ack) | ignored return value of `withdrawRewards` | executed 2026-12-07 (`tests/RetestA.t.sol`, A-L11): a plain account calling `withdrawRewards(1)` gets `ONLY_LIDO_CAN_WITHDRAW`; a report quoting one wei above the vault balance gets `IncorrectELRewardsVaultBalance`; the control report pulls 531.826565699389111399 ETH (the whole vault) and `getTotalELRewardsCollected` grows by exactly that. `amount = min(balance, _maxAmount)` in the vault; the requested amount never exceeds the balance checked in the same call | KILLED (two gates, both executed) |
| R-7 | 02 M-01 (Fixed) | internal shares reach zero | `Accounting._simulateOracleReport` reverts `InternalSharesCantBeZero()`; Accounting implementation is an IMMUT byte match | KILLED (byte-level) |
| R-8 | 02 M-03, M-04 (Fixed) | sibling check: is the fix in every mint path? | `StETH._mintShares` rejects `address(this)` (`MINT_TO_STETH_CONTRACT`, `StETH.sol:520`) — used by `submit`, `mintShares` and `mintExternalShares` alike; `burnExternalShares` computes both token amounts after the state change (`Lido.sol:960–966`). Lido and StETHPermit are one implementation, byte match EXACT | KILLED (byte-level, every mint path) |
| R-9 | 02 M-06 | smoothing with internal values | `Accounting` passes `_pre.totalShares - _pre.externalShares` and `_pre.totalPooledEther - _pre.externalEther` (`Accounting.sol:205–206`); IMMUT byte match | KILLED (byte-level) |
| R-10 | 02 L-10 (Ack) | share rate below 1 | live internal share rate 1.251102 ETH per share | KILLED by measurement (not reachable) |

### Reports 09–17 — tabled 2026-12-07, re-tests executed (`tests/Retest.t.sol`, RUN 3: 10 of 10 pass)

A researcher tabled the nine reports in [audits-partB.md](audits-partB.md): 274 rows, 139 fix re-test leads
(LEAD-B1…B139) and 50 new-consequence leads (LEAD-B140…B189). Every row below was run against the deployed
bytecode at fork block 26571064. The prank of the AccountingOracle in R1 and R8 models the documented daily
report; it is not part of any exploit step.

| Test | Report items (leads) | What was executed | Number |
|---|---|---|---|
| R1 | 11 LID-1 (B7), 13 Cr-01 / M-04 (B31, B172), 11 LID-17 / 14 H-01 (B8, B46), 11 LID-20 / LID-13 (B10, B13, B55), 11 LID-12 (B14), 11 LID-9 (B16) | two full oracle reports through `Accounting.handleOracleReport`: report 1 with +0.01 % CL rewards, report 2 finalizing the whole queue (437 requests) after a 77,172.69 ETH stake; alice requested at rate 1.251102, bob at 1.251647 | report 1: 964.94 ETH CL rewards + 3,183.33 ETH withdrawal vault + 531.83 ETH EL rewards collected, 373.91 shares minted as fees, 512 ETH of deposits moved from the counter into the CL balance, rate 1.251102152 → 1.251647278 (+0.0436 %), buffer counter = balance. Report 2: 91,334.35 ETH locked, 73,013.15 shares to burn and 73,013.15 allowed (0 postponed), 0 fees. Payouts: alice 1,000,000,000,000,000,000 wei, bob 999,999,999,999,999,999 wei for 1 stETH each — each at its own entry rate, no cross-subsidy |
| R2 | 13 Cr-02 (B32), 11 LID-20 (B10) | `smoothenTokenRebase` on the deployed sanity checker: a withdrawal is neutral for the limiter | 40,000 ETH, 2 % and 10 % of TVL withdrawn: shares allowed to burn = shares requested, exactly (31,971.81 / 154,536.14 / 772,680.71); max positive rebase 0.075 % |
| R3 | 11 LID-20 / LID-22 (B10, B18) | rewards at the cap together with a 2 % finalization | EL rewards offered 96,670.25 ETH, allowed 7,250.27 ETH (0.075 % of TVL); 154,420.33 of 154,536.14 shares burn now, 115.81 (0.075 % of the burn) are postponed to a later report |
| R4 | 11 LID-17 / 14 H-01 (B8, B46) | `checkWithdrawalQueueOracleReport` against the real queue | control (last finalized id) passes; a request made in the same block makes it revert — the timestamp margin holds |
| R5 | 11 LID-2 (B9) | forced ETH to the StakingRouter | it lands there (1.000577 ETH incl. gas leftovers); `receive()` reverts `DirectETHTransfer` and the contract has no sweep, so the sender's ETH stays; Lido's balance is untouched. Lido v4 has no `deposit()` and no unaccounted-ether assertion (`Lido.sol` at the tag: one `assert`, and `withdrawDepositableEther` spends against the depositable counter) |
| R6 | 14 H-04 (B49), library level | `MinFirstAllocationStrategy.allocate` with one module at capacity | buckets [100, 50, 100], capacities [100, 200, 200], 150 to allocate → [100, 150, 150]. The router-level fix (commit 843a14) is in the IMMUT-matched StakingRouter; a router-level dynamic test is UNTESTABLE (needs a module paused by governance) |
| R7 | 13 L-01 / 14 H-05 (B41, B50), 14 INFO-03 (B63) | NFT transfer to self; claim with mismatched arrays | both revert; `balanceOf` unchanged |
| R8 | 11 LID-9 / 14 H-02 (B16, B47) | claim after a request finalized by a report | `balanceOf` 1 → 0 after the claim |
| R9 | 14 INFO-02 (B62) | what a plain account can move out of the Burner | any ERC20 other than stETH → treasury (by design); stETH through `recoverERC20` reverts `StETHRecoveryWrongFunc`; the Burner holds 0 shares at the fork block (0 requested, 0 excess) |
| R10 | 10 2.3.3 (B149), 12 L-4 (B26) | every address the LidoLocator hands out | 24 of 24 have code |

Not executable by the rules of this campaign, closed by the pin (the tag's source is the deployed code and the
fix commits predate the tag): 14 CRITICAL-01, 14 H-03, 14 H-06, 13 H-04, 13 H-05 — each needs a malicious or
broken staking module, a node operator's reward address, or the oracle's batch data. Outside the Critical/High
impact classes or needing a role holder: 12 H-1 (pause-intent replay, B164), 13 H-01 (B167), 13 H-03 (B169),
14 H-07 / H-08, 14 CRITICAL-02 (a module is a trusted actor). Module-side leads (NOR / CSM: B12, B34–B40,
B56–B60 and the 13 H-02 key-uniqueness item) belong to the staking-modules family.

### Reports 00–08 — tabled 2026-12-07 ([audits-partA.md](audits-partA.md)); core re-tests executed (`tests/RetestA.t.sol`, RUN 4: 2 of 2 pass)

A researcher tabled the nine reports: 201 rows, 145 fix re-test leads (LEAD-A1…A145) and 56 new-consequence leads
(LEAD-A146…A201). Triage by family, and what was executed here:

| Report | Rows | Family that owns the leads | Executed in the core |
|---|---|---|---|
| 00 Certora fix review (vaults) | 3 | stvaults | — |
| 01 MixBytes diff audit (LazyOracle, VaultHub) | 1 | stvaults | — |
| 02 Certora V3 full assessment | 84 | stvaults, except the Lido / Accounting / sanity-checker rows | core rows closed earlier in this section (R-7 … R-10); X-1 belongs to stvaults; M-07 / M-08 / L-09 to the oracle stack |
| 03 MixBytes V3 Lido + Accounting | 21 | core (this file), oracle stack (M-2, M-5, L-7, L-10, L-13), stvaults (M-3, L-1, L-6, L-8, L-12), modules (Obs-1 BLS sign bit) | M-1 and L-11 executed now (A-M1, A-L11); M-4 and L-5 closed by the byte-level pin (R-3, R-5); H-1 closed for the queue (R-1); L-2 closed for access (R-4) |
| 04 Consensys Diligence V3 (vaults) | 44 | stvaults | — |
| 05 Ackee Triggerable Withdrawals | 11 | core v4.1 gateways | — (with that researcher) |
| 06 Statemind TW + CSM v2 | 26 | modules (TW rows: v4.1 gateways) | — |
| 07 MixBytes sanity checker (2024) | 8 | oracle stack | — |
| 08 ChainSecurity LIP-23 | 3 (all resolved) | oracle stack | — |

Not executable by the rules of this campaign: rows that need a vault with bad debt (00, 01, 02, 04 and 03 H-1,
M-3, L-1), the oracle's batch data, or a role holder that is not identifiable on the fork. The pause and
staking-pause roles of Lido have **no holder at the fork block** (ACL events: granted to
`0x2e59a20f205bb85a89c53f1936454680651e618e`, revoked at block 22,817,714), so the stopped state of R-3 cannot be
produced by transactions and stays UNTESTABLE.

## 7. Leads register (my part: Lido, stETH / WstETH, WithdrawalQueue, Burner, vaults, DSM, SR deposit path)

All tests: `tests/CoreLeads.t.sol` on the fork at block 26571064, `--isolate`; log in `RUN.txt`.

| ID | Method | Comes from | Hypothesis | Test | Observed | Control | Difference | Verdict |
|---|---|---|---|---|---|---|---|---|
| C-0 | Follow the value (hedged round trip) | bucket table | stake → wrap → request → finalize → claim leaves a bucket bigger | `test_C0` | 1 ETH staked, user gets 0.999999999999999996; WQ locked = start + locked − paid; WQ balance = locked; Burner and WQ hold no shares of the range; total shares = start + stake − burn | — | −4 wei for the user (five floor roundings) | KILLED |
| C-1 | Follow the value | B3, B4 | buffered counter and real balance diverge | `Measure`, `test_C8` | balance = counter = 10,460.503054619303433690 ETH | — | 0 | KILLED |
| C-2 | Push to the edge | B10, E3, E4, E18 | the smallest request breaks finalize or claim; amount bounds; batch semantics | `test_C2a/c/b` | 100 wei → 79 shares → claim 98 wei; 99 wei and 1,001 stETH revert; empty batch = no-op; one bad amount reverts the batch | 1,000 stETH accepted | 0 | KILLED (a 0-share request needs a share rate ≥ 100 ETH/share; live 1.2511) |
| C-3 | Find the twin; run it twice | T3, T4, T5, E5, E6 | the price of a range is below the sum of claims; double payout | `test_C3a–d` | nominal: claims = stETH − 3..4 wei, no dust; discounted: range price 5.399999999999999992 ≥ claims 5.399999999999999990; second finalize / burn / claim revert | — | dust ≤ 2 wei stays in the WQ | KILLED (E6 — Accounting sending less than `prefinalize` — is not reachable by a plain account; only Accounting sends the ETH and it sends the `prefinalize` value) |
| C-4 | Follow the value | B12 | WQ dust can be taken | `test_C3b` + reading | dust after finalize 0; after claims = price − claims (≤ 2 wei); no function moves it | — | 0 | KILLED |
| C-5 | Ask who controls it | B3 | a request moves ETH out of the deposits reserve | `test_C5` | deposits reserve 0 before and after; depositable 0 → 0 | — | 0 | KILLED (live: reserve spent, whole buffer reserved) |
| C-6 | Push to the edge | E1, E2 | 1-wei wrap mints value | `test_C6` | 1 wei stETH → 0 wstETH; 1 wei wstETH → 1 wei stETH | — | 0 | KILLED |
| C-8 | Follow the value | B4 | forced ETH is counted | `test_C8` | share rate change 0; supply change 0; counter change 0 | — | 0 | KILLED (attacker loss only) |
| C-9 | Ask who controls it | §5 | a privileged entry point is open | `test_C9` | 13 privileged calls by a plain account: all revert | — | 0 | KILLED |
| C-10 | Commit on one side, execute on the other | T9, E17 | deposits in flight are lost or double counted at a frame change | — | counters are symmetric by reading (`_spendDepositableEther` adds, `processClStateUpdate` drops up to the refSlot) | — | — | UNTESTABLE: needs oracle report values; no oracle on the fork |
| C-11 | Run it twice | T13 | permit replay / wrong spender / expired | `test_C11` | first permit sets 1 ETH; replay, other spender, expired revert; nonce = 2 | fresh signature works | 0 | KILLED |
| C-12 | Find the twin | T15 | `stop` without staking pause | — | `stop()` always calls `_pauseStaking()`; `resumeStaking()` has `_whenNotStopped()` | — | — | UNTESTABLE: PAUSE_ROLE holder not identified; fails closed by reading |
| C-13 | Push to the edge | T19 | allowance rounding gives value | `test_C13` | 1 ETH allowance → 799,295,244,034,615,792 shares moved (floor value of the allowance: …791) | — | 1 share = 0 wei | KILLED |
| C-14 | Ask who controls it | E12, E13 | a request owned by the queue | `test_C14` | claim reverts `NotOwner`; 0.999999999999999996 and 0.999999999999999998 ETH are claimable only by the WQ itself | — | own funds only | KILLED (self-inflicted) |
| C-15 | Run it twice | E14, E15 | re-entrancy pays twice | `test_C15a/b` | 1 re-entry attempt, 1 revert, paid once; claim inside `onERC721Received` pays the new owner once | — | 0 | KILLED |
| C-16 | Commit on one side, execute on the other | E18 | pause changes claim rights | `test_C16` | paused: request reverts, claim pays 0.999999999999999997 | unpaused claim same amount | 0 | KILLED |
| C-17 | Push to the edge (shared threshold) | T1 | staking rate limit off by one | `test_C17` | limit + 1 wei reverts `STAKE_LIMIT`; after a 1 ETH submit the limit is 149,999 ETH | — | exact | KILLED |
| C-18 | Owner-only instant action vs pending order | T1 | changing the deposits-reserve target moves depositable ETH at once | `test_C18` | raising the target: depositable 0 → 0 (applied at the next report); lowering below the stored reserve cuts at once (by reading) | — | 0 | KILLED |
| X-1 | Find the twin | T7, T8, E9, T16 | VaultHub burn raises the public staking limit / vault deposits consume it | — | — | — | — | handed to the stVaults researcher (message sent); verdict there |
| C-20 | Ask who controls it (access only) | oracle stack | an oracle-stack entry point is open to a plain account | `test_C20` | 17 entry points of AccountingOracle, HashConsensus, ValidatorsExitBusOracle and OracleDaemonConfig called by a plain account: all revert at the sender gate (`SenderNotAllowed`, `NonMember`, `AccessControl`); quorum 5 of 9 members | — | 0 | KILLED for access control. **Logic behind the gates not audited by this family** (frame/timing twins, extra-data hash chain, sanity-check limits, single-member power) |

## 8. Measure reality (fork block 26571064, timestamp 1796558999)

Oracle access (from `test_C20`): HashConsensus for the accounting oracle has 9 members, quorum 5; a report can only be submitted by a member (or a `SUBMIT_DATA_ROLE` holder) and must hash to the report the quorum agreed on.

| Quantity | Live value |
|---|---|
| stETH supply / total shares | 9,672,669.7557 stETH / 7,731,318.9328 shares (internal 7,726,807.1136, external 4,511.8192) |
| Internal share rate | 1.251102152131274421 ETH per share |
| Lido balance = buffered counter | 10,460.503054619303433690 ETH |
| Deposits reserve / target / withdrawals reserve / depositable | 0 / 512 ETH / 10,460.50 ETH / 0 |
| WithdrawalVault / ELRewardsVault balance | 3,183.326962696 ETH / 531.826565699389111399 ETH |
| WQ | last request 143,846 · last finalized 143,411 · 435 unfinalized requests · 91,332.349157 stETH unfinalized · 24,564.655925 ETH locked (= WQ balance) · 1,300 checkpoints · not paused · turbo mode |
| WQ shares that belong to no request | 0.396482812023723156 shares (found in `test_C0`; stuck in the WQ) |
| Oracle frame | 7,200 slots (24 h); current refSlot 15,811,199 started 588 s before the fork block; last processed refSlot 15,803,999 |
| Deposits to the chain | last DSM deposit 13,844 blocks before the fork (~46 h); deposited since last report = 512 ETH = one reserve target |
| Staking rate limit | set: 150,000 ETH per 6,400 blocks; current 150,000 ETH |
| DSM | quorum 4 guardians; pause intent valid 6,646 blocks |
| StakingRouter | 5 modules; total fee 9.99 %; max top-up per block 3,200 ETH |
| Roles | WQ: PAUSE = Reseal Manager + Circuit Breaker, RESUME = Reseal Manager, FINALIZE = Lido, ORACLE = AccountingOracle. Burner: REQUEST_BURN_MY_STETH_ROLE = 3 CSM Accounting contracts (**not** everyone), REQUEST_BURN_SHARES_ROLE = Accounting. Lido: BUFFER_RESERVE_MANAGER_ROLE = DAO Agent; PAUSE / RESUME / STAKING_* holders not among the addresses checked |

Reality check against the model: the withdrawal backlog (91,332 stETH ≈ 114,260 ETH at the live rate)
is eleven times the buffer (10,460 ETH). In this regime the whole buffer is reserved for withdrawals,
nothing is depositable between reports, and each report can finalize only what the buffer allows.
The buffer split (deposits reserve 512 ETH per frame) is doing what the docs promise; no value is
lost, finalization is only slow.

## 9. Harness errors and false readings (all kept)

1. Library-link comparison: the solc placeholder is `__$<34 hex>$__` (40 characters); two wrong regexes produced "non-hexadecimal" errors before the right one.
2. SRLib pin attempts that failed on 2026-12-06: whole-job compile with solcjs crashed (`memory access out of bounds`), whole-job native compile timed out at 280 s, closure-only compile failed on remapped imports. Resolved on 2026-12-07: the closure (15 files) compiled with the native solc 0.8.25 equals the deployed code outside two link slots ([PIN.md](PIN.md)).
3. First smoke test used v2 signatures (`getBeaconStat` returns three values, Lido has no `isPaused`, `processedData` is not the getter) → replaced by `tests/Measure.t.sol`.
4. `log_named_*` cheatcodes are not `view`; a literal address had the wrong checksum; `after` is a reserved word; stack-too-deep in `Measure.t.sol` → harness compiled with `via_ir`.
5. The v4 WithdrawalQueue has no `calculateFinalizationBasis` (v2 API) → `prefinalize` and `getWithdrawalStatus` used instead.
6. `vm.prank` is consumed by any call in the argument list (hit four times; always fixed by reading first).
7. A call made under `vm.prank(X)` takes its `{value}` from **X's real balance**. The finalization emulation therefore tops Lido's balance up with a forced send; Lido's own buffered counter is not exercised (see 15).
8. A plain ETH transfer to Lido is a `submit` (fallback). The forced-send helper must only `selfdestruct`.
9. On this chain the addresses behind `makeAddr("user")` and the test key `0xA11CE` carry an **EIP-7702 delegation** (23-byte `0xef0100…` code): stETH `permit` then takes the ERC-1271 path and reverts `INVALID_SIGNATURE`, and ETH sent to such an address does not stay there. Actors are now unique labels with a `code.length == 0` check.
10. The test runner credits gas leftovers to created contracts: a self-destructing helper funded with exactly 1 ETH delivered 1.000577021548053172 ETH (first call) / 1.000000000000000001 ETH (later calls). Forced amounts are asserted with `>=` and payouts with balance deltas. `vm.fee(0)` does not remove the effect.
11. `vm.deal` sets a balance (it does not add): actors are funded with `balance + amount + cushion`.
12. An emulated finalization burns the range's shares without lowering Lido's buffered counter, so the share rate shown by the fork rises by 0.944 % afterwards (73,012 shares of 7,731,318). The discount base in `test_C3b` is taken from the live rate at request time; this is an artefact of the emulation, not of the protocol.
13. The first version of the hedged round trip expected `1 ether − 1` payouts; the real number is `1 ether − 4` (five floor roundings on stake → wrap → unwrap → request).
14. The helper that owned the oracle stack (AccountingOracle, HashConsensus ×2, ValidatorsExitBusOracle, OracleReportSanityChecker, OracleDaemonConfig) stopped on an account usage limit right after starting its fork node. I then read the sender gates and frame/consensus code of HashConsensus and AccountingOracle (member-only submission; data must hash to the consensus report; extra data behind a hash chain) and executed the access test `test_C20`. The remaining oracle logic — timing twins across frames, extra-data parsing, every limit of the sanity checker, ExitBus internals — is **not** audited in this campaign yet.
15. `test_C20` first passed the AccountingOracle report struct to the ExitBus oracle (different layout): the call reverted without data at ABI decoding, not at the gate; fixed with the ExitBus struct so that the exact gate error is asserted.
16. v4 API differences met while writing `Retest.t.sol`: `submit(address _referral)` — plain `submit()` falls into Lido's fallback and reverts `NON_EMPTY_DATA`; `requestWithdrawals(uint256[], address)` — there is no singular form; the user must `approve` the queue first (`ALLOWANCE_EXCEEDED`); `getWithdrawalStatus` returns six fields; the queue has no `lastReportTimestamp()` (the previous report time is `AccountingOracle.getProcessingState().reportProcessingStartedTime`); a claim needs a checkpoint hint from `findCheckpointHints`.
17. A hand-built report must carry the ETH deposited since the last report inside the CL balance; the first run left out 512 ETH and the protocol read the gap as a CL loss (fees minted on 4,170 ETH instead of 4,680 ETH of rewards; pooled ether 509.8 ETH short).
18. `simulateOracleReport` counts every deposit since the last report as principal, `handleOracleReport` only the deposits made before the reference slot; the two were equal here (512 ETH), but a hand-built report needs one CL-balance variant per call to stay exact.
19. Total pooled ether rises after a reward report by more than the rewards collected (+2.46 ETH here): external ether — the backing of the stETH held by vaults — is revalued at the new share rate. Not an inconsistency.
20. `getLockedEtherAmount()` includes the ETH locked before the test (24,564.66 ETH at the fork block); the first assertion compared it with the newly locked amount alone.
21. `MinFirstAllocationStrategy.allocate` raises the smallest bucket step by step and tops up one module per step when several tie: [100, 50, 100] plus 150 gives [100, 150, 150], not the [100, 125, 125] I had predicted.
22. `RetestA.t.sol` (part A): the first bad-debt amount (1,000,000 ether in shares) exceeded the external shares at the fork block (about 4,512 ether); used 1,000 ether.
23. `RetestA.t.sol` (part A): I predicted the pooled-ether drop of `internalizeExternalBadDebt` to equal the shares times the internal rate. The fork showed 1251.6707 ETH against 1251.1022 ETH predicted: every share, the remaining external ones included, is revalued at the lower internal rate (x·IE·TS/(IS·(IS+x))). The audit's acknowledged overestimation is real and is now a measured number (R-2).
24. External shares at the fork block are about 4,512 stETH (0.058 % of internal shares); I had misread them as 4.5 million.

## Result line (my part of the core family)

**0 Critical, 0 High** over 20 executed leads (19 KILLED with numbers, 0 REAL, 1 UNTESTABLE), 10 re-tests of earlier audit fixes (all 10 pass, every tested fix holds — §6) and 2 executed re-tests of the report-03 acknowledged risks (A-M1: an accounting excess of 0.0454 % of an internalized debt, role-gated; A-L11: two gates hold), on Lido, stETH / StETHPermit / EIP712StETH, WstETH, WithdrawalQueue, Burner, WithdrawalVault, LidoExecutionLayerRewardsVault, the DSM and the StakingRouter deposit path, at fork block 26571064. **Not covered by this file:** the logic of the oracle stack behind its sender gates (only access control was executed, C-20; with a researcher), re-test lead R-3 (no PAUSE_ROLE holder available), the leads of reports 00–08 that belong to other families (the core rows are closed: R-1 … R-10 and the two executed in `tests/RetestA.t.sol`, A-M1 and A-L11), the VaultHub ↔ Lido stake-limit twin (X-1, with the stVaults researcher). SRLib is byte-resolved since 2026-12-07 ([PIN.md](PIN.md)).
