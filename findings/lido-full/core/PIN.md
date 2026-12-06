# Core family — pin (step 1 of the template)

**Object under test:** the deployed mainnet bytecode. Source is read only to understand it.

| Item | Value |
|---|---|
| Source pin | `lidofinance/core` (formerly `lido-dao`), tag **`v4.1.0`** = `1440c830eb1d0916a436468a71cd73bc8b8deffb` |
| Clone (read-only) | `targets/lido-full/core` at that tag |
| Canonical build | `npx @yarnpkg/cli-dist@4.9.2 install --frozen-lockfile && hardhat compile` in a private worktree at the tag; 493 files, solc 0.4.24 / 0.6.12 / 0.8.9 / 0.8.25 (native binaries), settings from `hardhat.config.ts` (optimizer 200 runs; 0.8.25 via `viaIR`, `cancun`) |
| Fork used for the pin | anvil on `https://gateway.tenderly.co/public/mainnet`, **block 26571064** |
| Address references | docs.lido.fi deployed-contracts page (`reference/deployed-contracts-v4.1.0.txt`) and `deployed-mainnet.json` at the tag |

## Match levels

| Level | Meaning |
|---|---|
| **EXACT** | runtime bytecode byte-for-byte equal to the build at the tag |
| **IMMUT** | every differing byte is a zero-filled `PUSH` operand in the local build that carries a constructor immutable on-chain (checked: the 32-byte on-chain operands are the known constructor arguments — Lido `0xae7a…`, LidoLocator `0xC1d0…`, DAO Agent `0x3e40…`, deposit contract `0x0000…00219ab5…`, EIP-712 domain separators, name hashes, version strings, frame constants); **left-over differing bytes: 0** for every contract |
| **IMMUT+META** | as IMMUT, plus the trailing CBOR metadata hash (31–32 bytes) differs; code identical otherwise |
| **PARTIAL** | not byte-resolved — see note |

## Implementation bytecode vs. build at `v4.1.0` (block 26571064)

| Contract | Implementation | Runtime bytes | Level | Differing bytes | Note |
|---|---|---|---|---|---|
| Lido | `0x028271E30a695c0527A0C50cA30603feD004cDb0` | 23855 | EXACT | 0 (0 imm / 0 meta) | 0.4.24/Lido.sol |
| WstETH | `0x7f39C581F595B53c5cb19bD0b3f8dA6c935E2Ca0` | 6492 | IMMUT+META | 192 (161 imm / 31 meta) | 0.6.12/WstETH.sol |
| EIP712StETH | `0x8F73e4C2A6D852bb4ab2A45E6a9CF5715b3228B7` | 942 | IMMUT | 148 (148 imm / 0 meta) | 0.8.9/EIP712StETH.sol |
| Accounting | `0x3aa937Ac2ab89CDd363EdC6b5A4d4A42dF5bc043` | 8481 | IMMUT | 320 (320 imm / 0 meta) | 0.8.9/Accounting.sol |
| StakingRouter | `0xDD76927045435C7605cf6f5F978cfb8CABDb5F80` | 21087 | IMMUT | 295 (295 imm / 0 meta) | linked 24 refs to 2 libs |
| SRLib | `0xc0be9942Fd8f54aB126A5F0Ba649A90049ccad14` | 12461 | **PARTIAL** (see note) | 1,266 | external library; dispatcher identical, CBOR metadata hash identical; middle copy-helper region differs |
| BeaconChainDepositor | `0xf98AC162eAB766bDB9507c3584c00C535B8F6216` | 3076 | IMMUT | 20 (20 imm / 0 meta) | 0.8.25/lib/BeaconChainDepositor.sol |
| DepositSecurityModule | `0x39BB5d491e98A44D1bfe8047A737a81E296a63E0` | 8343 | IMMUT | 362 (362 imm / 0 meta) | 0.8.9/DepositSecurityModule.sol |
| LidoExecutionLayerRewardsVault | `0x388C818CA8B9251b393131C08a736A67ccB19297` | 2019 | IMMUT+META | 151 (120 imm / 31 meta) | 0.8.9/LidoExecutionLayerRewardsVault.sol |
| WithdrawalQueueERC721 | `0xe42c659dc09109566720ea8b2de186c2be7d94d9` | 24190 | IMMUT | 215 (215 imm / 0 meta) | 0.8.9/WithdrawalQueueERC721.sol |
| WithdrawalVault | `0xfB4521BD151BFB45DB6045D2d07e58e0f597e340` | 5088 | IMMUT | 295 (295 imm / 0 meta) | 0.8.9/WithdrawalVault.sol |
| Burner | `0xEe1E3B4f047122650086985f794f0dB5f10Ae49D` | 10516 | IMMUT+META | 492 (460 imm / 32 meta) | 0.8.9/Burner.sol |
| AccountingOracle | `0xe4f03D1107d1905B6F2A28FCb6Af221E0CE19136` | 17757 | IMMUT | 256 (256 imm / 0 meta) | 0.8.9/oracle/AccountingOracle.sol |
| HashConsensus (accounting) | `0xD624B08C83bAECF0807Dd2c6880C3154a5F0B288` | 13199 | IMMUT | 21 (21 imm / 0 meta) | 0.8.9/oracle/HashConsensus.sol |
| ValidatorsExitBusOracle | `0x2C3386b39db89eef0F362A3BE0C05a6811E809E3` | 20203 | IMMUT | 110 (110 imm / 0 meta) | 0.8.9/oracle/ValidatorsExitBusOracle.sol |
| HashConsensus (exit bus) | `0x7FaDB6358950c5fAA66Cb5EB8eE5147De3df355a` | 13199 | IMMUT | 21 (21 imm / 0 meta) | 0.8.9/oracle/HashConsensus.sol |
| OracleReportSanityChecker | `0x147f8d3cf3004FAf9Bf94E88B54b6C06De507be9` | 23676 | IMMUT | 220 (220 imm / 0 meta) | 0.8.9/sanity_checks/OracleReportSanityChecker.sol |
| OracleDaemonConfig | `0xbf05A929c3D7885a6aeAd833a992dA6E5ac23b09` | 5737 | EXACT | 0 (0 imm / 0 meta) | 0.8.9/OracleDaemonConfig.sol |
| LidoLocator | `0x60E09F1791F1168d0450E4F100616B4a3F95119C` | 1984 | IMMUT | 728 (728 imm / 0 meta) | 0.8.9/LidoLocator.sol |
| TriggerableWithdrawalsGateway | `0xDC00116a0D3E064427dA2600449cfD2566B3037B` | 8128 | IMMUT | 40 (40 imm / 0 meta) | 0.8.9/TriggerableWithdrawalsGateway.sol |
| ValidatorExitDelayVerifier | `0xbDb567672c867DB533119C2dcD4FB9d8b44EC82f` | 6744 | IMMUT | 123 (123 imm / 0 meta) | 0.8.25/ValidatorExitDelayVerifier.sol |
| TokenRateNotifier | `0xbe05d12Fd10919F1881125006523452F6aFF791b` | 3580 | IMMUT | 40 (40 imm / 0 meta) | 0.8.9/TokenRateNotifier.sol |
| VaultHub | `0x6330fE7756FBE8649adfb9A541d61C5edB8B4D70` | 24156 | IMMUT+META | 704 (672 imm / 32 meta) | 0.8.25/vaults/VaultHub.sol |
| OperatorGrid | `0xA612E30D71d7D54aEaf4e5A21023F3F270932C2C` | 14909 | IMMUT+META | 132 (100 imm / 32 meta) | 0.8.25/vaults/OperatorGrid.sol |
| LazyOracle | `0x96c9a897D116ef660086d3aA67b3af653324aB37` | 12092 | IMMUT+META | 152 (120 imm / 32 meta) | 0.8.25/vaults/LazyOracle.sol |
| PredepositGuarantee | `0xE78717192C45736DF0E4be55c0219Ee7f9aDdd0D` | 19782 | IMMUT+META | 132 (100 imm / 32 meta) | 0.8.25/vaults/predeposit_guarantee/PredepositGuarantee.sol |
| TopUpGateway | `0xb08dBc68C521cD7A4318dc4C807a42bEB20f1106` | 9868 | IMMUT | 37 (37 imm / 0 meta) | 0.8.25/TopUpGateway.sol |
| MinFirstAllocationStrategy | `0x98F1da239a199574A4F7f371fD8fc0a872022c73` | 1013 | EXACT | 0 (0 imm / 0 meta) | |

Result: **27 of 28** contracts of the family are byte-identical to the tag (3 EXACT, 17 IMMUT, 7 IMMUT+META); 1 external library is PARTIAL (SRLib).

### SRLib — the one PARTIAL

`SRLib` (`0xc0be9942Fd8f54aB126A5F0Ba649A90049ccad14`, external library, called by `DELEGATECALL` from
StakingRouter at 21 sites) is **12,461** bytes on-chain and **13,727** bytes in the local build.

| Measurement | Value |
|---|---|
| CBOR metadata hash (IPFS multihash of compiler version + settings + 257 source hashes) | identical: `6d54d5f0b2a1f537b34f8410c9c50ad303b6e6b7d5bd75acad40bc9b3128497c`, solc `0.8.25` |
| Function dispatcher (selectors → jump targets: `16cfb08d`, `2dedadea`, `3ba5b397`, …) | identical |
| Common prefix, jump targets masked | 7,745 bytes |
| Common suffix, jump targets masked | 2,561 bytes |
| Differing middle (memory-copy helper region: local build has extra size cases such as 160 bytes) | 3,368 bytes local vs. 2,102 on-chain |

The deployed library and the tag come from the same compiler version, settings and sources (metadata
hash), but were not produced by the same compiler run as the local build; the cause was not
established (see harness errors). Consequence for this audit: SRLib logic is read from the tag's
`contracts/0.8.25/sr/SRLib.sol`; the differing region has **not** been mapped to source, so a
finding that depends on code in that middle region cannot be claimed as verified against the
deployed bytes.

## Proxies → implementation (read on the fork)

| Proxy | Address | Implementation |
|---|---|---|
| Lido | `0xae7ab96520DE3A18E5e111B5EaAb095312D7fE84 | `0x028271E30a695c0527A0C50cA30603feD004cDb0` (via `implementation()`; Aragon app proxy, EIP-1967 slot empty) |
| Accounting | `0x23ED611be0e1a820978875C0122F92260804cdDf` | `0x3aa937ac2ab89cdd363edc6b5a4d4a42df5bc043` |
| StakingRouter | `0xFdDf38947aFB03C621C71b06C9C70bce73f12999` | `0xdd76927045435c7605cf6f5f978cfb8cabdb5f80` |
| WithdrawalQueueERC721 | `0x889edC2eDab5f40e902b864aD4d7AdE8E412F9B1` | `0xe42c659dc09109566720ea8b2de186c2be7d94d9` |
| WithdrawalVault | `0xb9d7934878b5fb9610b3fe8a5e441e8fad7e293f` | `0xfb4521bd151bfb45db6045d2d07e58e0f597e340` |
| Burner | `0xE76c52750019b80B43E36DF30bf4060EB73F573a` | `0xee1e3b4f047122650086985f794f0db5f10ae49d` |
| AccountingOracle | `0x852deD011285fe67063a08005c71a85690503Cee` | `0xe4f03d1107d1905b6f2a28fcb6af221e0ce19136` |
| ValidatorsExitBusOracle | `0x0De4Ea0184c2ad0BacA7183356Aea5B8d5Bf5c6e` | `0x2c3386b39db89eef0f362a3be0c05a6811e809e3` |
| LidoLocator | `0xC1d0b3DE6792Bf6b4b37EccdcC24e45978Cfd2Eb` | `0x60e09f1791f1168d0450e4f100616b4a3f95119c` |
| VaultHub | `0x1d201BE093d847f6446530Efb0E8Fb426d176709` | `0x6330fe7756fbe8649adfb9a541d61c5edb8b4d70` |
| OperatorGrid | `0xC69685E89Cefc327b43B7234AC646451B27c544d` | `0xa612e30d71d7d54aeaf4e5a21023f3f270932c2c` |
| LazyOracle | `0x5DB427080200c235F2Ae8Cd17A7be87921f7AD6c` | `0x96c9a897d116ef660086d3aa67b3af653324ab37` |
| PredepositGuarantee | `0xF4bF42c6D6A0E38825785048124DBAD6c9eaaac3` | `0xe78717192c45736df0e4be55c0219ee7f9addd0d` |
| TopUpGateway | `0x3FC2C71579D80790Aaa3fc7Be8B66ac39dC57374` | `0xb08dbc68c521cd7a4318dc4c807a42beb20f1106` |

All proxies are OZ ERC-1967 (implementation at slot
`0x360894…2bbc`) except Lido, which is an Aragon app proxy read through `implementation()`. Every
implementation address in this table is the one verified above.

## Contracts of other families reached from the core (not verified here)

- MEV Boost Relay Allowed List `0xF95f069F9AD107938F6ba802a3da87892298610E` — periphery family
  (own repository; not in the core build).
- DelegationFactory `0xD990770eB2B4b6062EDdB06892fF179C693b46e6` — governance family (EDF).
- Staking Vault Factory / Beacon / Implementation, DeFi Wrapper Factory, Consolidation Bus / Gateway
  / Migrators — stvaults and modules families.
- CSModule and its stack — modules family.
- Aragon apps (Voting, Token Manager, Finance, Agent, ACL, EVMScriptRegistry), Easy Track, Dual
  Governance stack, Circuit Breaker — governance family.
- wstETH referral staker `0xa88f0329C2c4ce51ba3fc619BBf44efE7120Dd0d` — listed in the docs, not in
  the core build at the tag; repository not identified (open, see SUMMARY).
