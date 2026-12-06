# Sub-family v4.0/v4.1 permissionless gateways & verifiers — TokenRateNotifier, TopUpGateway, ValidatorExitDelayVerifier, TriggerableWithdrawalsGateway (+ WithdrawalVault triggerable part)

Family lead scope: `contracts/0.8.9/TokenRateNotifier.sol`, `contracts/0.8.25/TopUpGateway.sol`
(proxy 0x3FC2C71579D80790Aaa3fc7Be8B66ac39dC57374 / impl 0xb08dBc68C521cD7A4318dc4C807a42bEB20f1106),
`contracts/0.8.25/ValidatorExitDelayVerifier.sol` (0xbDb567672c867DB533119C2dcD4FB9d8b44EC82f),
`contracts/0.8.9/TriggerableWithdrawalsGateway.sol` (0xDC00116a0D3E064427dA2600449cfD2566B3037B),
plus the `triggerableWithdrawals` parts of `WithdrawalQueueERC721` and `WithdrawalVault`/
`WithdrawalVaultBase`, and the shared verifier lib `CLValidatorVerifier`.

PIN: bytecode of all five deployed contracts already verified byte-for-byte against tag `v4.1.0`
(commit 1440c830eb1d0916a436468a71cd73bc8b8deffb) — see `../PIN.md` (IMMUT level for all five).

## 1. PROMISE LIST — written from the docs (`reference/docs/`) and interface natspec ONLY, before any function body was opened

Sources: `top-up-gateway.txt`, `top-up-gateway-flow.txt`, `triggerable-withdrawals-gateway.txt`,
`predeposit-guarantee.txt`, `predeposit-guarantee-flow.txt`, `lido-flow.txt`,
`withdrawal-queue-erc721-flow.txt`, natspec of `ITokenRatePusher`, `ITokenRatePusherWithArgs`,
`IPostTokenRebaseReceiver`, and the `@notice/@dev` headers of the five contracts above
(no function bodies). There is no separate docs page for TokenRateNotifier or
ValidatorExitDelayVerifier; their promises come from their own natspec headers and the
PredepositGuarantee / LIP docs.

### TokenRateNotifier (0xbe05…791b)

| # | Promise (docs/natspec) | Mechanism meant to keep it | Method to attack |
|---|---|---|---|
| N1 | "Notifies all `observers` when rebase event occurs"; `handlePostTokenRebase` is allowed to be called only by the Lido core Accounting contract | `ACCOUNTING_ADDRESS` immutable + sender check | who controls (can a fake report path reach it? can Accounting be made to call it with attacker-chosen args?) |
| N2 | An observer is registered at most once per address across both kinds; "an address may appear at most once" | registry scan on add/remove | run twice (double add, add after remove), edge (remove non-existent) |
| N3 | Registering requires the observer to declare (via ERC-165) support of the interface matching its kind (no-args or with-args) | ERC165 `supportsInterface` check at registration | who controls (attacker-owned ERC165 contract), edge (true for both kinds) |
| N4 | Max total observers across both kinds (`OBSERVERS_MAX_LIMIT`) is enforced | count check on add | edge (at exactly the limit) |
| N5 | Rebase notification fans out to every observer with the payload Accounting forwarded; a failed observer notification "bubbles up empty-data reverts (assumed invalid-identifier reverts)" and does not brick the loop | try/catch with revert-data inspection | run twice across the boundary (reverting observer: revert with data vs without data; who can register a griefing observer?) |
| N6 | The rebase payload forwarded (reportTimestamp, timeElapsed, pre/post totals, sharesMintedAsFees) is exactly what Accounting computed — same snapshot on both sides | args forwarded verbatim from Accounting | twin (postTokenRate consumers vs rebase consumers: same numbers?) |

### TopUpGateway (proxy 0x3FC2…7374, impl 0xb08d…1106)

| # | Promise (docs) | Mechanism meant to keep it | Method to attack |
|---|---|---|---|
| T1 | TopUpGateway is "the only contract allowed to trigger validator top-ups on the StakingRouter"; `topUp` is restricted to TOP_UP_ROLE (depositor bot) | ACL + StakingRouter side check | who controls (can anyone reach StakingRouter.topUp another way? can the role be granted permissionlessly?) |
| T2 | Before any ether moves, each validator's container (WC, effective balance, activation/exit epochs, slashed) is proven against the beacon state via EIP-4788; "a validator with foreign credentials cannot be topped up" | Merkle proof; leaf rebuilt with module's 0x02 WC | break the promise (proof forgery, wrong gIndex, pivot slot boundary, stale root) |
| T3 | Per-validator limit = targetBalance − (effectiveBalance + pendingBalanceGwei), zero if exiting/exited/slashed, zero if below minTopUp; pending deposits counted "so that deposits already in flight are not doubled" | limit formula in gateway | edge (pendingBalance at zero / huge / exactly at target − eff; uint64 overflow of eff+pending) |
| T4 | Rate limit: ≥ minBlockDistance blocks between effective top-ups; proof root ≤ maxRootAge old and newer than the last effective top-up ("a CL state observed before the previous top-up cannot be replayed") | block number + timestamp + root comparison stored on effective top-up only | run twice (same proof twice; effective vs zero-limit top-up does not consume the limit), twin (timestamp base: block.timestamp vs childBlockTimestamp) |
| T5 | Batch well-formedness: non-empty, equal array lengths, ≤ maxValidatorsPerTopUp, strictly increasing validatorIndices ("also rejects duplicates") | checks in gateway | edge (size exactly max, indices equal, arrays empty), who controls (pendingBalanceGwei is caller-supplied and NOT provable — documented trust in bot) |
| T6 | Limits are ceilings, not exact amounts: StakingRouter and the module decide exact amounts within them, capped by allocation algorithm and global per-block top-up limit | StakingRouter.topUp | twin (gateway limit vs router consumption), follow the value (does ether pulled match deposits executed?) |
| T7 | Pause/resume blocks new top-ups; levers are role-gated (MANAGE_LIMITS, PAUSE, RESUME, DEFAULT_ADMIN) | PausableUntil + ACL | who controls each lever; measure reality (live values of all six params) |
| T8 | `minTopUpGwei ≤ targetBalanceGwei` always holds; setters validate non-zero and uint64 fit | `MinTopUpExceedsTarget` etc. | edge (both equal, one gwei apart), regime boundary (limits changed between quote and topUp) |

### ValidatorExitDelayVerifier (0xbDb5…c82f)

| # | Promise (natspec) | Mechanism meant to keep it | Method to attack |
|---|---|---|---|
| V1 | "Allows permissionless reporting of exit delays for validators that have been requested to exit" — anyone may call | no role; proofs are the gate | who controls (this is the whole surface) |
| V2 | Verifies the validators "were not requested to exit on the CL after a VEB exit request" by proving `exitEpoch == FAR_FUTURE_EPOCH` at a beacon block | SSZ proof of validator container with exitEpoch hard-coded to FAR_FUTURE_EPOCH | break the promise (forge exitEpoch field, wrong leaf encoding) |
| V3 | The beacon block root must be known in EIP-4788 for the supplied timestamp | beacon roots contract read | twin (timestamp base vs VEB request timestamp), edge (timestamp too old — 8191-epoch ring buffer; timestamp in future) |
| V4 | Historical proof path uses `historical_summaries` (Capella+); "oldBlock.header must have slot ≥ FIRST_SUPPORTED_SLOT"; fork-aware with PIVOT_SLOT | two branches: current-state vs historical | run across the boundary (slot exactly PIVOT_SLOT, ±1; Capella boundary; FIRST_SUPPORTED_SLOT) |
| V5 | Delay is computed as seconds since the validator was first eligible to exit (activation+shard?) minus the VEB request time, then reported to StakingRouter per module | delay computation | edge (zero delay, negative→clamp?, huge delay), twin (same timestamp base on both sides: VEB exit request ts vs proven block ts) |
| V6 | Report only accepted for validators whose exit request is registered on the exit bus for the right module/node operator | StakingRouter/VEB cross-check | who controls (forged pubkeys for other modules' validators?) |

### TriggerableWithdrawalsGateway (0xDC00…037B) + WithdrawalVault triggerable part

| # | Promise (docs/natspec) | Mechanism meant to keep it | Method to attack |
|---|---|---|---|
| TW1 | TWG is "one entrypoint for all triggerable withdrawal requests (TWRs) in protocol"; it "proxies exit request calls to the WithdrawalVault, checking permissions, applying limits, and refunding any redundant trigger fee costs" | router → vault → gateway path | follow the value (fee in → request out → refund out; hedged round trip: no bucket grows) |
| TW2 | `triggerFullWithdrawals` restricted to ADD_FULL_WITHDRAWAL_REQUEST_ROLE, payable, `preservesEthBalance`, `whenResumed` | ACL + modifiers | who controls (can anyone else reach WithdrawalVault.requestWithdrawals? the CL path pays the fee to the vault directly) |
| TW3 | The CL permissionless path: anyone sends 1 ETH to a validator's 0x01 withdrawal credentials (WithdrawalVault) to trigger an exit; the vault forwards the request and refunds the redundant fee to TWG for redistribution | WithdrawalVault.onWithdrawalReceipt / triggerable logic | follow the value (donate attack: does an overpayment stuck in the vault become refundable by anyone through TWG? rounding of refund?) |
| TW4 | Exits are rate limited: max limit, per-frame restore (exitsPerFrame / frameDuration); "remaining exit requests limit is not enough" reverts | rate-limit lib in TWG and per-frame counters | edge (limit at 0/1; frame boundary; run twice same frame), who controls (does the CL path consume the same limit?) |
| TW5 | `preservesEthBalance`: "Ensures the contract's ETH balance is unchanged" — value in equals fees used + refunds out | balance check around external calls | follow the value (reentrant fee increase between fee read and refund? refundRecipient = TWG itself?) |
| TW6 | Pausing (CircuitBreaker PausableContract) blocks new TWR placement | whenResumed | twin (pause vs CL path — can CL path run while TWG paused? should it?), who controls pause roles |
| TW7 | Refund goes to `refundRecipient`; "Refund failed" reverts | call to refundRecipient | edge (refundRecipient = 0 = msg.sender convention? contract that reverts), run twice (double refund) |
| TW8 | WithdrawalVault: EIP-7002 requests submitted only by TWG ("the only caller allowed to submit EIP-7002 withdrawal requests"); `withdraw` only by Lido | sender checks in vault | who controls (B3 promise: vault pays out only to Lido) |
| TW9 | WithdrawalQueue triggerable-withdrawal part: unfinalized WQ requests are served by ether leaving via finalize; triggerable withdrawals must not break FIFO/bunker promises W1–W8 of core family | WQ finalize + Lido buffer | twin (bunker vs triggerable), measure reality |

### Cross-contract twins to check (from the scope note)

| # | Twin | Question |
|---|---|---|
| X1 | `postTokenRate` (notifier observers) vs the rebase that consumes the rate | same snapshot? same bounds on both sides? |
| X2 | `validateExit` (Verifier) vs `reportValidatorExitDelay` (StakingRouter) | same timestamp base? same validator identity (pubkey vs index vs module)? |
| X3 | TopUp `onTopUp`/limit path vs the refund path (TWG) | is value conserved (hedged round trip: no bucket may grow)? |
| X4 | Gateway-computed top-up limit vs StakingRouter's own cap | which side clamps harder; can the softer side be bypassed? |
| X5 | TWG rate limit vs WithdrawalVault's own rate limit | does every EIP-7002 path consume the same bucket? |
