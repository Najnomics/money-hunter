# Confirmed candidates — 2023-10-ens (depth-validate, blind)

Pin `ae8aea85f1b0f4965d62037946407499144184a3`. Tests run in `/tmp/ens-forge`
against a copy of `contracts/ERC20MultiDelegate.sol` from that commit
(solc 0.8.7, OZ 4.3.1). Published findings not read.

**Rule:** only rows with a **passing** distinguishing test are confirmed.
Controls that show an invariant holds (`setUri` owner-only, amounts-length
require, deposit/withdraw round-trip on a clean uint160 id) are omitted.

```
Ran 5 tests for test/DepthValidate.t.sol:DepthValidateTest
[PASS] test_AmountLengthMustMatchMaxSide
[PASS] test_DepositAndWithdrawRoundTrip
[PASS] test_HighBitIdCannotProcessDelegation
[PASS] test_PackedIdHighBitsShareProxy
[PASS] test_SetUriOnlyOwner
Suite result: ok. 5 passed
```

## C-E01 `delegateMulti`

- mechanism: `accounting_conservation`
- function: `delegateMulti`
- test: `test_PackedIdHighBitsShareProxy`
- status: **confirmed**
- root cause: proxy CREATE2 key and `address(uint160(id))` drop bits 160+;
  `_mintBatch`/`_burnBatch` keep the full uint256. Two ERC-1155 ids mint
  against one proxy. `_reimburse` pulls from that shared proxy using only
  the truncated address, then burns the caller’s packed id.

## C-E02 `delegateMulti`

- mechanism: `overflow_freeze`
- function: `delegateMulti`
- test: `test_HighBitIdCannotProcessDelegation`
- status: **confirmed**
- root cause: `_processDelegation` → `getBalanceForDelegate` reads
  `balanceOf(msg.sender, uint256(uint160(source)))`. A holder of only the
  high-bit 1155 hits `assert(amount <= balance)` and cannot move the
  proxy’s votes to another delegate. Withdraw via `_reimburse` still works.
