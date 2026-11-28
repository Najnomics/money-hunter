# Per-mutator review — 2024-06-thorchain (pin `dc7c9db42848`)

Shared `_transferOutV5` / `_transferOutAndCallV5` / `_deposit` get **one row
per public wrapper**.

| Mutator | Helper | Notes | Verdict |
|---|---|---|---|
| `depositWithExpiry` | `_deposit` | Expiry checked. ETH: `safeAmount = msg.value`, `amount` unused. ERC-20: `msg.value==0`, credit balance delta. `vault.send` 2300 gas. | **H** native-value-binding (ETH `amount` vs `msg.value`) |
| `transferOut` | — | ETH: spends **msg.value**, not router inventory. ERC-20: allowance then `transfer` call; empty returndata success (**fail-open empty-code**). | **H** fail-open empty-code; token-return-data |
| `transferOutV5` | `_transferOutV5` | **Own row.** ETH: `to.send(payload.amount)` from **router ETH**, no allowance, ignores `msg.value`. Anyone can drain leftover ETH. | **H** accounting_conservation + native-value-binding |
| `batchTransferOutV5` | `_transferOutV5` | **Own row.** Same ETH drain, multiple hops. | **H** accounting_conservation |
| `transferAllowance` | `_adjustAllowances` / `_routerDeposit` | Same-router: sub sender add newVault. Cross-router: approve+depositWithExpiry. `safeApprove` ignores return data. | **H** token-return-data on approve |
| `transferOutAndCall` | — | ETH only (`msg.value`). Failed aggregator: `to.send`; failed that: refund vault. Event always. Empty aggregator = fail-open call. | **H** fail-open empty-code |
| `transferOutAndCallV5` | `_transferOutAndCallV5` | ETH: `call{value: msg.value}` then on fail `target.send`. ERC-20: allowance↓, transfer to aggregator, swapOut may fail, **event still emitted**. `_dexAggSuccess` unused. | **H** accounting_conservation leftover on aggregator; event/parser desync |
| `batchTransferOutAndCallV5` | same helper | **Own row.** | **H** leftover |
| Parser `GetTxInItem` | — | Router address validated. V5 `TransferOutAndCallV5` topic **not** in the switch (only V4 hash). | **H** cross_function_state (unobserved V5 outbounds) |

## Execute on pin (Solidity)

1. `transferOutV5` ETH drain of router leftover.
2. `batchTransferOutV5` same (own row).
3. `transferOut` empty-code ERC-20 allowance burn.
4. `depositWithExpiry` ETH uses `msg.value` not `amount`.
5. `transferOutAndCallV5` ERC-20: tokens leave, aggregator reverts, event still fires.
