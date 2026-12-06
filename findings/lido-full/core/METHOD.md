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

## 2. Bucket table, 3. twin matrix, 4. edge list, 5. who-controls — written after steps 2–3 (below)
