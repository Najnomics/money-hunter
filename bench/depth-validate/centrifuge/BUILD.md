# Step 1 — pre-audit clone and forge build

Contest: `2023-09-centrifuge` (final-test / Phase 3 split).
Repo: `https://github.com/code-423n4/2023-09-centrifuge`
Pin: `0048f73a05618588026e799a310c32b14cfafaac`.
Clone path: `/tmp/centrifuge-contest`.
Published findings: not fetched.

Default workflow (`docs/DEPTH.md`): one target, MAP → per-mutator table →
executed tests → candidates committed before any catalog.

## Solidity present

In-scope (README Audit Scope, excluding libraries, scripts, tests, mocks):

- `src/LiquidityPool.sol`
- `src/InvestmentManager.sol`
- `src/PoolManager.sol`
- `src/Root.sol`
- `src/Escrow.sol`
- `src/UserEscrow.sol`
- `src/admins/PauseAdmin.sol`
- `src/admins/DelayedAdmin.sol`
- `src/gateway/Gateway.sol`
- `src/gateway/Messages.sol` (encode/decode; BytesLib itself is OOS)
- `src/gateway/routers/axelar/Router.sol`
- `src/token/ERC20.sol`
- `src/token/Tranche.sol`
- `src/token/RestrictionManager.sol`
- `src/util/Auth.sol`
- `src/util/Factory.sol` (LiquidityPoolFactory, TrancheTokenFactory)
- `src/util/SafeTransferLib.sol`
- `src/util/Context.sol`

Out of scope (README): `BytesLib`, `MathLib`, XCM router, Axelar externals,
rebase/fee-on-transfer assets, malicious DelayedAdmin after delay,
restriction-lock product rules, uint128 overflow, scripts, dust rounding.

## Build

```
cd /tmp/centrifuge-contest
git rev-parse HEAD
# 0048f73a05618588026e799a310c32b14cfafaac
forge build
# Compiler run successful (solc 0.8.21, paris EVM). Lint warnings only.
```
