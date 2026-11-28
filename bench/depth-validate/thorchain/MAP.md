# MAP — 2024-06-thorchain (pin `dc7c9db42848`)

Blind. EVM router v5 + Bifrost log parser. Whitelist of caller contracts is
being removed; vaults are TSS Asgard addresses. ERC-20s sit on the router
with per-vault `_vaultAllowance`. ETH is forwarded to the vault on deposit.

## Modules

| Module | Role |
|---|---|
| `THORChain_Router` | deposit, vault outbounds, allowance churn, aggregator swapOut |
| `smartcontract_log_parser.GetTxInItem` | Only logs whose `Address` passes `addressValidator` (the router). Topic switch: Deposit, TransferOut, TransferAllowance, VaultTransfer (ignored), TransferOutAndCall (V4 hash). |
| `ethereum_block_scanner` | Feeds logs to the parser; whitelist currently still in tree for this pin. |

## Mutators (each is a review row)

`depositWithExpiry`, `transferAllowance`, `transferOut`, `transferOutV5`,
`batchTransferOutV5`, `transferOutAndCall`, `transferOutAndCallV5`,
`batchTransferOutAndCallV5`. (`returnVaultAssets` OOS.)

Helpers: `_deposit`, `_transferOutV5`, `_transferOutAndCallV5`,
`safeTransferFrom`, `_adjustAllowances`, `_routerDeposit`, `safeApprove`.

## Roles / state

- Anyone may call every public function (README). Vault identity is
  `msg.sender` vs `_vaultAllowance[msg.sender][asset]`. ETH has **no**
  allowance map.
- `_vaultAllowance[vault][asset]` uint, unchecked sub on 0.8+ reverts.
- `_status` reentrancy guard on deposit and all outs. `_transferOutV5` is
  **unprotected** except via wrappers (`transferOutV5` / `batchTransferOutV5`).

## Value flows

- ERC-20 in: `safeTransferFrom` credits **balance delta** (fee-on-transfer).
- ETH in: `vault.send(msg.value)`; `amount` ignored.
- ERC-20 out: decrement allowance then `token.call(transfer)`. Empty return OK.
- ETH out v4 `transferOut`: `to.send(msg.value)`; failure refunds **vault**.
- ETH out v5 `_transferOutV5`: `to.send(payload.amount)` from **router
  balance**, not `msg.value`. Failure refunds vault.
- Aggregator: ETH `call{value}` swapOut; on fail send to recipient (v4) or
  `target` (v5 ETH). ERC-20 v5 transfers tokens to aggregator then
  best-effort swapOut; event always emitted.

## Invariants

- I1: `depositWithExpiry` after `expiration` reverts.
- I2: ERC-20 out only if vault allowance covers amount and transfer succeeds.
- I3: Allowance churn only moves existing `msg.sender` credit.
- I4: ETH deposit uses `msg.value`, not `amount`.
- I5: Router ETH leftover is not spendable by an unprivileged `transferOutV5`.
- I6: Empty-code `transfer` must not decrement allowance (fail-open).
- I7: Parser must not credit a Deposit from a non-router address.
- I8: Each batch wrapper is its own mutator vs the inner helper.
