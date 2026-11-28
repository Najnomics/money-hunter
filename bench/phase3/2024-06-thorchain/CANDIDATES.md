# Blind candidates (improved methodology) — 2024-06-thorchain

Pin `dc7c9db42848`. Extra hunts: leftover inventory, 2300-gas satellite, packed memo.
Published report not read. Executed: none.

Includes v0 leads plus leftover-allowance and ETH amount-ignore.

## C-01 `depositWithExpiry`

- mechanism: `delayed_optionality`
- root cause: Expiry is a one-shot check. After Deposit is public,
  `transferAllowance` can move credited ERC-20 to another vault before
  observation.

## C-02 `transferOut`

- mechanism: `reentrancy_ordering`
- root cause: ETH `send` (2300 gas) on failure refunds the vault but still
  emits TransferOut, so observers can treat a failed outbound as filled.

## C-03 `transferOutAndCall`

- mechanism: `oracle_price`
- root cause: Aggregator swap uses `amountOutMin` and full `msg.value`; a
  failed aggregator call can desync memo observation from actual ETH.

## C-04 `_deposit`

- mechanism: `accounting_conservation`
- root cause: ETH path credits `msg.value` and ignores `amount`, so the
  emitted Deposit amount can disagree with the memo observers parse.

## C-05 `transferAllowance`

- mechanism: `accounting_conservation`
- root cause: Vault leftover inventory: `_adjustAllowances` moves ERC-20
  credit without pulling tokens again. A vault whose allowance exceeds
  router balance (fee-on-transfer deposit vs credited `safeAmount` if those
  diverge, or failed outbound that already decremented) can be drained by
  a later transferOut of a different memo.
