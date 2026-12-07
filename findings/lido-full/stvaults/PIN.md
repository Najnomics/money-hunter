# PIN — stVaults family (Lido v4.1.0)

Fork: anvil --fork-url https://gateway.tenderly.co/public/mainnet --port 8551 (local only, read-only RPC + fork txs)
Fork block: 26,571,125 (ts 1796559731, hash 0xeb38be1c601e133e20af10517074fc38bf6a77f1001a6d83d69d44bc38a4fad3)
Pinned at start: 26,572,661 (0x1957175); drifts with fork head.
Source: ~/money-hunter/targets/lido-full/core @ v4.1.0 = 1440c830eb1d0916a436468a71cd73bc8b8deffb
Artifacts: /tmp/core-v410/artifacts/contracts/** (lead-provided canonical hardhat build of v4.1.0)

## Contracts and verification level

Verification method: eth_getCode vs artifact `deployedBytecode`; differing byte regions
enumerated and accepted ONLY if (a) artifact bytes are zero and on-chain bytes equal the
documented immutable (constructor-arg) value, or (b) the region lies in the trailing CBOR
metadata hash (build-dependent, 32 bytes). Otherwise MISMATCH. This is "exact runtime
bytecode match modulo immutables + metadata" — stronger than a selector-set match.

| Contract | Proxy | Implementation | Verification |
|---|---|---|---|
| VaultHub | 0x1d201BE093d847f6446530Efb0E8Fb426d176709 (OssifiableProxy, EXACT byte match incl. metadata) | 0x6330fE7756FBE8649adfb9A541d61C5edB8B4D70 (contracts/0.8.25/vaults/VaultHub.sol) | EXACT-mod-immutables+meta. Immutables seen on chain: Lido=0xae7ab965…FE84, Locator=0xC1d0b3DE…d2Eb, HashConsensus=0xD624B08C…0B288, MAX_RELATIVE_SHARE_LIMIT_BP=1000 |
| OperatorGrid | 0xC69685E89Cefc327b43B7234AC646451B27c544d | 0xA612E30D71d7D54aEaf4e5A21023F3F270932C2C (vaults/OperatorGrid.sol) | EXACT-mod-immutables+meta (Locator x5) |
| LazyOracle | 0x5DB427080200c235F2Ae8Cd17A7be87921f7AD6c | 0x96c9a897D116ef660086d3aA67b3af653324aB37 (vaults/LazyOracle.sol) | EXACT-mod-immutables+meta (Locator x6) |
| PredepositGuarantee | 0xF4bF42c6D6A0E38825785048124DBAD6c9eaaac3 | 0xE78717192C45736DF0E4be55c0219Ee7f9aDdd0D (vaults/predeposit_guarantee/PredepositGuarantee.sol) | EXACT-mod-immutables+meta (gIndex consts 150/40, genesis root etc. match deployed-mainnet.json ctor args) |
| StakingVaultFactory | — (no proxy) | 0x02Ca7772FF14a9F6c1a08aF385aA96bb1b34175A (vaults/VaultFactory.sol) | EXACT-mod-immutables+meta (dashboardImpl=0x294825c2…89AF3, beacon=0x5FbE8cEf…a789, Locator) |
| StakingVault (beacon 0x5FbE8cEf9CCc56ad245736D3C5bAf82ad54Ca789, `implementation()` returns 0x06A5…4553 on fork) | PinnedBeaconProxy per vault | 0x06A56487494aa080deC7Bf69128EdA9225784553 (vaults/StakingVault.sol) | EXACT-mod-immutables+meta (two 16-byte immutable constants, deterministic) |
| Dashboard | proxy per vault (deployed by factory) | 0x294825c2764c7D412dc32d87E2242c4f1D989AF3 (vaults/dashboard/Dashboard.sol) | EXACT-mod-immutables+meta (VaultHub, Lido, wstETH 0x7f39C581…2Ca0, Locator) |
| ValidatorExitDelayVerifier | — | 0xbDb567672c867DB533119C2dcD4FB9d8b44EC82f (0.8.25/ValidatorExitDelayVerifier.sol) | EXACT-mod-immutables+meta (gIndex/CL consts + Locator) |
| TopUpGateway (embeds CLValidatorVerifier as base) | 0x3FC2C71579D80790Aaa3fc7Be8B66ac39dC57374 | 0xb08dBC68C521cD7A4318dc4C807a42bEB20f1106 (0.8.25/TopUpGateway.sol) | EXACT-mod-immutables+meta. CLValidatorVerifier is NOT deployed standalone on mainnet; no address exists. |
| ValidatorConsolidationRequests | — | 0xaC4Aae7123248684C405A4b0038C1560EC7fE018 (vaults/ValidatorConsolidationRequests.sol) | EXACT-mod-immutables+meta (Locator; metadata-only + imm diffs) |
| VaultsAdapter | 0x28F9Ac198C4E0FA6A9Ad2c2f97CB38F1A3120f27 (listed in deployed-contracts-v4.1.0.txt under Vault Hub Easy Track motions) | — | UNVERIFIED: source not found in listed repos (core, aave-delivery-infrastructure = cross-chain delivery infra only, community-staking-module, etc.). Not in deployed-mainnet.json. |
| DeFi Wrapper Factory / Lido Earn Strategy Factory (StvStETHPool, stvETH) | unknown | unknown | UNVERIFIED: source NOT in the listed repositories (audited by MixBytes 01-2026, Ackee "Vault Wrapper" 01-2026, MixBytes MellowStrategyAdapter 03-2026 — target repo lidofinance/defi-wrapper is not among the 18 scope repos). No addresses in deployed-mainnet.json. Cannot fork-test; findings from those audits are recorded at literature level only. |

Related boundary contracts (owned by other researchers; read-only for me):
Lido 0xae7ab96520DE3A18E5e111B5EaAb095312D7fE84, Accounting proxy 0x23ED611be0e1a820978875C0122F92260804cdDf,
StakingRouter proxy 0xFdDf38947aFB03C621C71b06C9C70bce73f12999, Locator 0xC1d0b3DE6792Bf6b4b37EccdcC24e45978Cfd2Eb,
wstETH 0x7f39C581F595B53c5cb19bD0b3f8dA6c935E2Ca0, WithdrawalQueue 0x889edC2eDab5f40e902b864aD4d7AdE8E412F9B1.

Roles seen in deployed-contracts-v4.1.0.txt: stVaults Committee ms 0x18A1065c81b0Cc356F1b1C843ddd5E14e4AefffF
(trusted caller of OperatorGrid/VaultHub Easy Track motions: Register Groups 0x17305dB5…, Update Groups Share Limit
0xf23559De…, Register Tiers 0x6b535F44…, Alter Tiers 0x37d9B09E…, Set Jail Status 0x6a4f33F0…, Update Vaults Fees
0xDfA0bc38…, Force Validator Exits 0x6F5c0A5a…, Socialize Bad Debt 0xaf35A63a…).
