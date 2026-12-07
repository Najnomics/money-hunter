# Full Lido scope — campaign summary

Read-only research on the Immunefi **Lido** bug bounty (smart-contract assets). Never submitted anywhere.
Method: the 8-method structural template ([TEMPLATE.md](TEMPLATE.md)); rules and impact classes in
[SCOPE.md](SCOPE.md). This file is updated as families report; the date of each line is its commit.

## Status at a glance (2026-12-06, last update 14:56 local)

| Family | Contracts (deployed mainnet) | State | Result |
|---|---|---|---|
| **core** (my part) | Lido, stETH / StETHPermit / EIP712StETH, WstETH, WithdrawalQueue, Burner, WithdrawalVault, ELRewardsVault, DSM, StakingRouter deposit path | pin ✔ · promises ✔ · structure ✔ · 21 fork tests ✔ · reality measured ✔ · audit tables: 2 of 18 reports tabled | **0 Critical · 0 High** — 18 code leads KILLED with numbers, 2 UNTESTABLE; 10 audit-driven leads: 9 closed (6 at byte level), 1 UNTESTABLE ([core/METHOD.md](core/METHOD.md)) |
| core — oracle stack | AccountingOracle, HashConsensus ×2, ValidatorsExitBusOracle, OracleReportSanityChecker, OracleDaemonConfig | pinned ✔; sender gates executed (`test_C20`, 17 entry points fail closed); helper stopped once on an account usage limit and was resumed; **logic behind the gates not audited yet** | pending |
| core — v4.1 gateways | TokenRateNotifier, TopUpGateway, ValidatorExitDelayVerifier, TriggerableWithdrawalsGateway | researcher running (folder `core/v41/`) | pending |
| stvaults | VaultHub, StakingVault, LazyOracle, OperatorGrid, PredepositGuarantee, aave delivery infrastructure | researcher running | pending |
| modules | Community Staking Module (CSModule and stack) | researcher running | pending |
| governance | Easy Track, Dual Governance, Aragon apps, cross-chain bridges | researcher running | pending |
| periphery | Circuit Breaker, stonks, vesting escrow, oz-merkle-tree, lido-l2(-with-steth), MEV relay allow-list | researcher running | pending |
| daemons + web | lido-oracle, validator-ejector, keys-api, council-daemon; 11 web assets | researcher running (folder `daemons-web/`) | pending |

## Pin

Protocol **v4.1.0** (`lidofinance/core`, tag `v4.1.0` = `1440c830eb1d0916a436468a71cd73bc8b8deffb`), fork
block **26571064**. 28 of 28 core implementations are byte-identical to the tag's source (differences =
constructor immutables and link slots; 7 also differ in the trailing metadata hash). SRLib needed a
second compiler binary: the native solc 0.8.25 build equals the deployed code outside its two link
slots, the hardhat build of that one contract did not (details: [core/PIN.md](core/PIN.md)).

## What was measured (fork block 26571064)

stETH supply 9,672,669.76 · buffer 10,460.50 ETH (all reserved for withdrawals; deposits reserve
spent, target 512 ETH) · WQ backlog 91,332.35 stETH in 435 requests, 24,564.66 ETH locked for
finalized claims · oracle frame 24 h (7,200 slots) · staking rate limit 150,000 ETH / 6,400 blocks ·
DSM quorum 4 · HashConsensus 5 of 9 · 5 staking modules, total fee 9.99 %.

## Facts worth keeping (not findings)

- The WithdrawalQueue holds **0.396482812023723156 stETH shares that belong to no request** (stuck; nobody can move them).
- A 1 ETH stake that goes stake → wrap → request → finalize → claim pays back 0.999999999999999996 ETH (five floor roundings).
- The smallest withdrawal request (100 wei) claims 98 wei.
- `stETH.permit` takes the ERC-1271 path for any owner with code (by design); on this chain the usual test addresses (`makeAddr("user")`, key `0xA11CE`) are EIP-7702-delegated.
- Burner's "burn my stETH" role is held by three CSM Accounting contracts only, not by everyone.

## Open gaps (stated, not hidden)

1. **Audit tables (step 3 of the template): 2 of 18 core reports are tabled** (`core/METHOD.md` §6: MixBytes V3 12-2025 and the core-relevant rows of Certora V3). The other 16 reports (Certora fix review, MixBytes 03-26, Diligence V3, Ackee TW, Statemind TW+CSM, sanity checker, LIP-23, the V2 reports, ChainSecurity 08-22, the 2022 reports) were with two background digests that had not returned. Every "Fixed" item in those 16 is an **un-executed re-test lead**.
2. **Oracle-stack logic is not audited** (frame and timing twins, extra-data hash chain, sanity-check limits, single-member power, ExitBus internals).
3. **SRLib** — closed 2026-12-07: the native solc 0.8.25 build matches the deployed code outside two link slots.
4. **Program scope**: 12 older smart-contract assets and 11 impact items sit on pages of the program page that could not be read (client-rendered). Working scope = 18 repositories + 11 web assets ([SCOPE.md](SCOPE.md)).
5. wstETH referral staker `0xa88f0329C2c4ce51ba3fc619BBf44efE7120Dd0d` is listed in the docs but its repository was not identified.
6. All family results marked "pending" above come from background researchers; **their leads are re-verified by me (control + number) before anything is counted here.**

## Result line (campaign, so far)

**0 Critical, 0 High** verified in the core staking contracts (my part). Everything else is pending or
unaudited as listed above.
