# Step 1 — pre-audit clone and forge build

Contest: `2025-06-notional-exponent` (final-test / Phase 3 split).
Repo: `https://github.com/sherlock-audit/2025-06-notional-exponent`
Pin: `82c87105f6b32bb362d7523356f235b5b07509f9`.
Clone path: `/tmp/notional-contest`.
Published findings: not fetched.

Default workflow (`docs/DEPTH.md`). One target. No methodology edits.

## Scope

README Audit scope: `notional-v4/src/**` listed yield strategy, Morpho router,
oracles, withdraw managers, rewards, proxy/timelock, TokenUtils.

Out of scope: Morpho/Curve/Pendle/Ethena/EtherFi/Dinero/Origin externals except
as integrated; TradingModule as previously audited except misuse; upgradeAdmin
after delay if TimelockUpgradeableProxy is respected.

Q&A: USDT-like tokens in scope; vault share/yield solvency; escrowed shares
must not accrue fees/rewards; native vs lending-router exclusive; withdraw
request is entire balance; transients cleared after each router action.

## Build

`npm install` for OZ + forge-std. Linux is case-sensitive: imports
`ClonedCoolDownHolder.sol` vs file `ClonedCooldownHolder.sol` — local symlink
only, pin sources unchanged.

```
cd /tmp/notional-contest/notional-v4
git rev-parse HEAD
# 82c87105f6b32bb362d7523356f235b5b07509f9
forge build
# Compiler run successful (solc 0.8.29, cancun). Artifacts under out/.
```
