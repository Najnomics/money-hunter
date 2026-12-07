# Full Lido scope — campaign summary

Read-only research on the Immunefi **Lido** bug bounty (smart-contract assets). Never submitted anywhere.
Method: the 8-method structural template ([TEMPLATE.md](TEMPLATE.md)); rules and impact classes in
[SCOPE.md](SCOPE.md). This file is updated as families report; the date of each line is its commit.

## Status at a glance (2026-12-07, last update 03:55 local)

| Family | Contracts (deployed mainnet) | State | Result |
|---|---|---|---|
| **core** (my part) | Lido, stETH / StETHPermit / EIP712StETH, WstETH, WithdrawalQueue, Burner, WithdrawalVault, ELRewardsVault, DSM, StakingRouter deposit path | pin ✔ (28 of 28) · promises ✔ · structure ✔ · 21 fork tests ✔ · reality measured ✔ · 10 re-tests of earlier audit fixes ✔ · audit tables: reports 02, 03, 09–17 tabled | **0 Critical · 0 High** — 18 code leads KILLED with numbers, 2 UNTESTABLE; 10 audit-driven leads: 10 closed (7 at byte level or by measurement); 10 fix re-tests all hold ([core/METHOD.md](core/METHOD.md)) |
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

1. **Audit tables (step 3 of the template):** reports 02, 03 and 09–17 are tabled (`core/METHOD.md` §6; reports 09–17 in [core/audits-partB.md](core/audits-partB.md), 274 rows, 189 leads). For 09–17 the core-relevant Critical/High fix re-tests were executed on the fork (10 of 10 hold). Still open: reports 00–01 and 04–08 (digest [core/audits-partA.md](core/audits-partA.md) in progress) and the module-side leads of 09–17 (staking-modules family).
2. **Oracle-stack logic is not audited** (frame and timing twins, extra-data hash chain, sanity-check limits, single-member power, ExitBus internals).
3. **SRLib** — closed 2026-12-07: the native solc 0.8.25 build matches the deployed code outside two link slots.
4. **Program scope**: 12 older smart-contract assets and 11 impact items sit on pages of the program page that could not be read (client-rendered). Working scope = 18 repositories + 11 web assets ([SCOPE.md](SCOPE.md)).
5. wstETH referral staker `0xa88f0329C2c4ce51ba3fc619BBf44efE7120Dd0d` is listed in the docs but its repository was not identified.
6. All family results marked "pending" above come from background researchers; **their leads are re-verified by me (control + number) before anything is counted here.**

## Result line (campaign, so far)

**0 Critical, 0 High** verified in the core staking contracts (my part): 20 executed leads and 10 re-tests of
earlier audit fixes, all on the fork. Everything else is pending or unaudited as listed above.

Background researchers: all nine were stopped by a model-endpoint outage on 2026-12-06 (14:02–18:57 local) and
resumed on 2026-12-07 at 02:49 local with their context intact. A watchdog reads the app's event log and file
write times; a researcher with no progress for 5 minutes (outside an open model request, which gets 15) and no
running terminal command is stopped and resumed.
