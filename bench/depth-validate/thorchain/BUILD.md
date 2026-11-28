# Step 1 — pre-audit clone and forge build

Contest: `2024-06-thorchain` (final-test).
Repo: `https://github.com/code-423n4/2024-06-thorchain`
Pin: `dc7c9db428483f283bb0c0f44794d46d0ef750de`.
Clone: `/tmp/thorchain-contest`. Findings not fetched.

## Scope

- `chain/ethereum/contracts/THORChain_Router.sol` (v5)
- `bifrost/pkg/chainclients/shared/evm/smartcontract_log_parser.go`
- `bifrost/pkg/chainclients/ethereum/ethereum_block_scanner.go`

OOS: `returnVaultAssets`, THORNode, TSS, ERC20 RUNE.

## Build

Router is a single Solidity file (`pragma 0.8.22`). Foundry tests compiled
against a local copy of that file (see tests). Parser/scanner are Go; no
forge coverage of Bifrost in this run.

```
git -C /tmp/thorchain-contest rev-parse HEAD
# dc7c9db428483f283bb0c0f44794d46d0ef750de
```
