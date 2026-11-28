# Step 1 — pre-audit clone and forge build

Contest: `2025-05-dodo-cross-chain-dex` (tune-test / Phase 3 split).
Repo: `https://github.com/sherlock-audit/2025-05-dodo-cross-chain-dex`
Pin: `d4834a468f7dad56b007b4450397289d4f767757` (`Update README.md`).
Clone path: `/tmp/dodo-contest`.
Published findings: not fetched.

## Solidity present

25 `.sol` files. In-scope (README Audit scope):

- `omni-chain-contracts/contracts/GatewaySend.sol`
- `omni-chain-contracts/contracts/GatewayCrossChain.sol`
- `omni-chain-contracts/contracts/GatewayTransferNative.sol`
- `omni-chain-contracts/contracts/interfaces/{IDODORouteProxy,IUniswapV2Factory,IUniswapV2Router01,IWETH9}.sol`
- `omni-chain-contracts/contracts/libraries/{AccountEncoder,BytesHelperLib,SafeMath,SwapDataHelperLib,TransferHelper,UniswapV2Library}.sol`

Mocks, tests, and scripts are out of contest scope but used as the local forge harness.

## Build

Foundry was missing; installed `forge 1.10.1`. Submodule `lib/forge-std` initialized. npm deps installed with `--legacy-peer-deps`; `@openzeppelin/contracts` and `@openzeppelin/contracts-upgradeable` pinned to `5.3.0` so ZetaChain protocol-contracts resolve `ReentrancyGuardUpgradeable` (the npm tree otherwise pulled OZ 3.4.2-solc-0.7 for `contracts` and OZ 5.6.1 upgradeable without that file).

```
cd /tmp/dodo-contest/omni-chain-contracts
forge build --force
# Compiler run successful!  (solc 0.8.26, via-ir)
```

Artifacts: `artifacts/GatewaySend.sol/GatewaySend.json`, `GatewayCrossChain.json`, `GatewayTransferNative.json`.
