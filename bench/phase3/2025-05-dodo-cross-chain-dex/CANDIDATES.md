# Blind candidates — 2025-05-dodo-cross-chain-dex

Pin `d4834a468f7d`. GatewaySend / GatewayCrossChain / GatewayTransferNative.
Methodology-v0. Published report not read. Executed: none.

## C-01 `_doMixSwap`

- mechanism: `accounting_conservation`
- root cause: `GatewaySend._doMixSwap` approves and swaps
  `params.fromToken` / `params.fromTokenAmount` from compressed swap data,
  not the `fromToken`/`amount` just pulled from the user. Leftover inventory
  on the gateway can be drained; a swap can spend a different asset than the
  deposit.

## C-02 `depositAndCall`

- mechanism: `fee_conservation`
- root cause: The ERC-20 `depositAndCall` still forwards `{value: msg.value}`
  into `mixSwap`. Stray ETH on the call (or the full `msg.value` when the
  swap is ERC-20) is taken by the router. The ETH `depositAndCall` without
  swap sends `msg.value` to the gateway even when `amount` is smaller.

## C-03 `onCall`

- mechanism: `accounting_conservation`
- root cause: `GatewaySend.onCall` trusts `amount` and `swapData` from the
  packed message. It does not require `outputAmount >=` a user min, nor that
  `params.fromToken` equals the token the gateway just sent. A crafted
  payload (if the gateway message is attacker-influenced on the far chain)
  swaps an unrelated approval.

## C-04 `GatewayCrossChain._doMixSwap`

- mechanism: `accounting_conservation`
- root cause: Approves `amount` of `params.fromToken` but calls `mixSwap`
  with `params.fromTokenAmount`. If those differ, the router can pull more
  than the credited `onCall` amount from prior balances. `fromToken` is not
  checked against the `zrc20` argument.

## C-05 `onRevert`

- mechanism: `access_control`
- root cause: `onRevert` pays `context.asset` to `bytes20(revertMessage[32:])`
  with no check that that address was the original depositor beyond the
  message bytes the sending path stuffed in. If a revert path lets the far
  side choose `revertMessage`, refunds go to an attacker.
