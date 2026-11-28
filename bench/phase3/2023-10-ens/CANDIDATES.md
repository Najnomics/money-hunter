# Blind candidates (improved methodology) — 2023-10-ens

Pin `ae8aea85f1b0`. Scope: `ERC20MultiDelegate.sol`. Extra hunts: leftover
inventory, callback/approval, packed ids. Published report not read.
Executed: none.

## C-01 `delegateMulti`

- mechanism: `accounting_conservation`
- root cause: `_mintBatch` / `_burnBatch` use `amounts[:targetsLength]` and
  `amounts[:sourcesLength]` after a loop that already moved tokens. When
  `targets.length != sources.length`, mint/burn slices do not match the
  remaining-only transfers (`_reimburse` / `createProxyDelegatorAndTransfer`),
  so ERC-1155 balances diverge from proxy ERC-20 inventory.

## C-02 `_reimburse`

- mechanism: `access_control`
- root cause: Pulls from the CREATE2 proxy via unlimited `approve` granted
  in `ERC20ProxyDelegator` constructor to the factory (`msg.sender` at
  deploy). Any `delegateMulti` caller who still holds the source 1155 can
  reimburse to themselves; leftover approval is never decreased.

## C-03 `deployProxyDelegatorIfNeeded`

- mechanism: `cross_function_state`
- root cause: CREATE2 salt is `0`. Proxy address is a function of token +
  delegate only. A first deployer binds `token.delegate(delegate)` forever;
  later users share that proxy. Cross-user leftover balances sit in one
  address.

## C-04 `_processDelegation`

- mechanism: `rounding`
- root cause: `assert(amount <= balance)` is an assert, not a require.
  In production with optimizer, a failed assert can empty the proxy or
  skip, and the following 1155 burn still runs for `amounts[:sourcesLength]`.
