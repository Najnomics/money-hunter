# MAP — 2023-10-ens (pin `ae8aea85f1b0`)

Blind. One in-scope contract: ERC-20Votes multi-delegation via CREATE2
proxy per delegate, ERC-1155 receipts per user.

## Modules

| Contract | Role |
|---|---|
| `ERC20MultiDelegate` | `delegateMulti`, `setUri`; ERC-1155 of delegate ids. |
| `ERC20ProxyDelegator` | CREATE2; infinite-approves the factory; `token.delegate(_delegate)`. |

## Mutators

- `delegateMulti(sources, targets, amounts)` — only user value path.
- `setUri` — owner metadata.

Internal helpers (not ABI, but called from the one public path):
`_processDelegation`, `_reimburse`, `createProxyDelegatorAndTransfer`,
`transferBetweenDelegators`, `deployProxyDelegatorIfNeeded`.

## State / flows

- Proxy address = CREATE2(factory, salt=0, bytecode(token, delegate)).
- Deposit: pull ERC-20 from user to proxy(target); mint 1155 id=`targets[i]`.
- Move: `transferFrom` proxy(source)→proxy(target); later burn 1155 sources
  and mint 1155 targets.
- Withdraw: `_reimburse` pulls proxy→user; burn 1155 sources.
- Array rule: `amounts.length == max(sources, targets)`.

## Invariants

- I1: 1155 id should be the **same** 160-bit delegate as the CREATE2 proxy.
- I2: User 1155 balance of a delegate equals tokens in that proxy attributable
  to the user (shared proxy).
- I3: `amounts[:sourcesLength]` burn vs `amounts[:targetsLength]` mint must
  not mint a claim without a matching lock.
- I4: Only owner `setUri`.
- I5: Packed uint256→uint160: high bits must not fork ids from proxies.
