# Per-mutator review — 2023-10-ens (pin `ae8aea85f1b0`)

| Mutator | Notes | Verdict |
|---|---|---|
| `delegateMulti` | Sole user path. Loop uses truncated `uint160` for proxies; `_burnBatch`/`_mintBatch` use **full** `uint256` ids. High bits ⇒ two 1155 ids, one proxy (**packed stride**). `_reimburse` has no 1155 check (relies on later burn). `amounts[:sourcesLength]` after mixed source/target lengths. `assert` on source balance (not require). CREATE2 salt 0. Proxy `approve(max)` factory. | **H** packed-stride-width; accounting if mint/burn slices desync |
| `setUri` | `onlyOwner`. | N |

Execute: high-bit vs low-bit 1155 on one proxy; owner-only URI; happy-path deposit/withdraw.
