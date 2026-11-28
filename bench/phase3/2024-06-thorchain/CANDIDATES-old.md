# Blind candidates (methodology-v0) — 2024-06-thorchain

Pin `dc7c9db42848`. Router only. Old six families + four gates.
Published report not read. Executed: none.

## C-01 `depositWithExpiry`

- mechanism: `delayed_optionality`
- root cause: Expiry is checked once at entry. After a deposit event is
  public, nothing in the router binds the memo to a committed vault/asset
  pair; a later `transferAllowance` can move the credited ERC-20 to a new
  vault before Bifrost observes the original memo.

## C-02 `transferOut`

- mechanism: `reentrancy_ordering`
- root cause: ETH `to.send` uses 2300 gas and on failure refunds
  `msg.sender` while still emitting `TransferOut`. A contract recipient can
  fail the send, bounce ETH to the vault, and still look settled on-chain.

## C-03 `transferOutAndCall`

- mechanism: `oracle_price`
- root cause: Aggregator `swapOut` is called with user `amountOutMin` and
  the full `msg.value`. If the aggregator call fails, the ETH refund path
  (see source after the call) can leave the vault / router split from the
  memo the observers already treated as outbound.

## C-04 `_deposit`

- mechanism: `accounting_conservation`
- root cause: ERC-20 credit is `safeTransferFrom` actual received, but ETH
  credits `msg.value` with no amount parameter check against `amount`. A
  caller can emit a Deposit memo for a different `amount` than the ETH sent
  if those fields diverge in `_deposit` (ETH ignores `amount`).
