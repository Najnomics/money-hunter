# SC pass 8 — manual dig (no harness, body-by-body, 2026-12-01)

**Never submit.** Neutral ledger. Mandate: probe every part manually until
something breaks. Result: **0 broken** — every in-scope surface was read in
full and matched its specification; live config and invariants verified onchain.

## Surfaces read in full this pass (first-time bodies unless noted)

| Surface | File(s) | Verdict |
|---|---|---|
| Guardian daemon scan cycle | `src/core/guardian.ts` (1188 ln) | clean: canonical-block checks around every walk, chain-evidence heartbeat recovery (event args cross-checked against headers), staleness gates, digest binds anchors+bounds+chain+registry+guardian |
| Daemon digest + log order | `digest.ts`, `log-order.ts` | clean; onchain impact ceiling is zero anyway — the heartbeat payload is neither validated nor stored by the registry |
| Daemon contract wrapper | `contracts/guardian-signals.ts` | honest timestamps from canonical headers; hint blocks verified before use |
| LidoLendOwner facade | `periphery/LidoLendOwner.sol` | every dispatch role-gated; targets resolved via core; no capability slip |
| RiskStewardDashboard | `periphery/RiskStewardDashboard.sol` | tighten-only checks correct (monotone >=); no loosen path |
| GuardianSignals (full) | `src/GuardianSignals.sol` | `_isSenderAuthorized` on all reports; prune removes departed-only flags, latches survivors, never lifts a latch; unflag latches first; frontier recompute guard is conservative (stale-low only delays maturation; `syncQuorumFrontier` permissionless fallback); suspect snapshot inclusive-at-expiry matches docs |
| SettlementQueueLib | `src/libs/SettlementQueueLib.sol` | quote math = docs (full-close clamp, budget shrink rounds against caller, seizure-floor reported as no-cut, dust promotion root-only) |
| MaxHeapLib | `src/libs/MaxHeapLib.sol` | standard binary heap; slot map consistent through swap/remove; sift-down-then-up delete correct |
| Controller settle hook | `controllers/LidoLendMarketController.sol` | execution table row-for-row = docs (root bad-debt gate, P/R/T ordering, settleable supply via live reads) |
| Controller seize path | `_reducePosition` + `CollateralActivationLib.seize` | active→dust→activating; timer cleared at zero; inflow decrement conservative |
| Core fork delta | `LidoLend.sol` initialize/createMarket/accrueInterest | one-shot init guard; controller external call before state writes; accrual upstream-identical |
| ExitBookBase place/ramp/fees | `periphery/ExitBookBase.sol` | ramp continuous, caps enforced (10%/25%), deadlines validated |
| Concrete books | `Erc4626ExitBook.sol`, `MorphoExitBook.sol` | placement quotes with expected balances (fee-share aware), live auth checks, exact-asset withdraw + delta==F |
| Adapter Lido legs | `adapters/EthereumGeneralAdapter1.sol` | stETH submit credits 1:1 with transferred amount; wrap/unwrap transfer exact receipts |

## Live-state probes (2026-12-01, mainnet)

- **Market is now created and configured** (pin's "not activated" note is
  stale): controller bound, settlement enabled, LLTV = 98%, oracle =
  satellite WstEthRateOracle (price 1.2503e36), IRM = IrmRouter.
- Actual TVL: **0.0032 WETH** rehearsal deposit (core supply shares 3.2e21 at
  supply assets 3.2e15 — early virtual-share ratio); vault holds 99.98% of the
  core position.
- Executed invariants on live state: vault backing exact
  (`managedSupplyShares` 3.1999e21 ≤ core total supply shares 3.20006e21);
  `convertToAssets` 1:1 at current scale; totalSupplyAssets ≥
  totalBorrowAssets (=0); fee global getter unaffected.
- Config: minActivation 2h, maxActivation 8h, maxDelayInflow 1000 WETH,
  minDeposit 1 WETH, lock 0, minActivation 10 WETH, quorum-fallback 2d,
  12h/strike, 12h/suspect; settlement 1% / 10 WETH floor / 10 wstETH
  full-cut / 1% step; supply cap 5000 WETH; instant activation none.
- Roles: MANAGER 2 (facade+dashboard), FREEZER 1 (dashboard), PAUSER 2
  (CircuitBreaker+Reseal), RESUMER 1, UNFREEZER 1; registry
  ACCESS_LIMITER 0, ACCESS_RESTORER 1 — exactly roles.md.
- Exit books: Erc4626 book does not allowlist the vault yet (`isVaultAllowed`
  false); books remain inert.

## Model-level result (stronger than the docs)

The documented S1 warning (tied `riskKey` + personal opt-in + full-collateral
partial cut → zero-collateral residual debt) is not merely "extremely rare" —
it is **unprofitable**: the core's health check caps debt at
LLTV × full collateral (98% here), and `repay`/`settle` cannot raise debt, so
an attacker who surrenders collateral worth C can shed at most ≤ C of debt.
Net attacker P&L ≤ 0 before gas in every construction tried, including the
LIF-blind window (S2): settle preserves LTV at the 100% boundary, so no
socialized loss exceeds the documented ≤1-unit rounding.

## Verdict

0 keeps, 0 verified. The implementation is unusually faithful to its specs;
every divergence candidate this pass collapsed to a documented behavior, a
trusted-actor path, or a fail-closed revert. No `FINDING-*.md` written.
