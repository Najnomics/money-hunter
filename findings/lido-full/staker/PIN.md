# Pin — WstETHReferralStaker (staker family)

Fork block **26571064** (anvil on a public mainnet gateway, local port). One contract, no proxy, not upgradable.

## Contract

| Item | Value |
|---|---|
| Name | `WstETHReferralStaker` |
| Address | `0xa88f0329C2c4ce51ba3fc619BBf44efE7120Dd0d` |
| Created | block 23,255,75 by `0x63fce09e0eced85e7c91764d8f506b60b643703e` |
| Constructor argument | wstETH `0x7f39C581F595B53c5cb19bD0b3f8dA6c935E2Ca0` (the only one) |
| Immutables at the fork block | `wstETH()` = `0x7f39C581…2Ca0`, `stETH()` = `0xae7ab96520DE3A18E5e111B5EaAb095312D7fE84` (test S14) |
| Runtime size | 1,269 bytes |
| Compiler | `0.8.25+commit.b61c2a91` (metadata tail `64736f6c63430008190033`) |
| Metadata hash | IPFS `a6ff5db1a8a4184837f00e5d1894d3bf397b51d01d1a49ce181028ee0c9b5c66` |
| State at the fork block | ETH 0, stETH shares 0, wstETH 0; allowance staker → wstETH = 2^256 − 1 |

## Source

| Item | Value |
|---|---|
| Repository | `lidofinance/si-lidity`, HEAD `41dc3c2` |
| File | `si-contracts/0.8.25/wsteth-staker/WstethStaker.sol` |
| History | one squashed commit `8f565ae` (2025-09-30, "fix: comment"); the audit's commit `97e0f166…` and its path `si-contracts/0.8.25/WstethStaker.sol` are not in the history |
| Content hash | sha256 `33ee379b8e0fa0f667afe5d33007d8c59a05268789f85c4807f4a71e409cd38d`, 2,714 bytes |
| Explorer record | the verified source served by a public block explorer is the same file: same size, same sha256 |

## Bytecode match

Local build with the native `solc-0.8.25` (`0.8.25+commit.b61c2a91`): optimizer 200 runs, `evmVersion cancun`,
no viaIR, import closure = `@openzeppelin/contracts-v5.2` (= `@openzeppelin/contracts@5.2.0`, the version pinned by the
repository's `yarn.lock`; files `token/ERC20/IERC20.sol`, `utils/math/Math.sol`, `utils/Panic.sol`, `utils/math/SafeCast.sol`).

| Comparison | Result |
|---|---|
| Runtime length | 1,269 B local, 1,269 B on-chain |
| Code body (first 1,216 B) | **equal** after zeroing the two immutable words on-chain (wstETH ×3, stETH ×4) |
| Metadata (last 53 B) | differs: local `e9116d84…7927dc`, on-chain `a6ff5db1…c9b5c66` |

**Level reached: IMMUT+META.** The executable code is the repository source built with the compiler entry the repository
declares for 0.8.25. The metadata hash was not reproduced: the deployment was built by Hardhat 3.0.0-next.1 with its own
source names and output selection, and the on-chain metadata JSON could not be fetched (public IPFS gateways answered 429).

Notes, stated plainly:

- The repository config at HEAD overrides this file to optimizer runs **999,999**. That build is 1,510 B and does not
  match the deployed code. The deployed code is the **200-runs** build of the same source (the 0.8.25 compiler entry
  without the override). The deployment was therefore not built with the config at HEAD as written; the squashed
  history does not show when the override was added.
- Nothing was inferred from repository HEAD alone: the code body equality covers the OpenZeppelin closure too
  (`Math.ceilDiv`, the ERC20 interfaces).

## Scripts (scratch, not committed)

- `/tmp/lido-full-scope/cmp_staker2.py` — body comparison, immutable-aware, metadata tail excluded.
- `/tmp/lido-full-scope/staker_dust_search.py` — exact post-deposit search for deposit sizes that strand one share.
