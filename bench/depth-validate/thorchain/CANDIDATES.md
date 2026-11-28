# Confirmed candidates — 2024-06-thorchain (depth-validate, blind)

Pin `dc7c9db428483f283bb0c0f44794d46d0ef750de`. Tests run in `/tmp/thor-forge`
against a copy of `chain/ethereum/contracts/THORChain_Router.sol` from that
commit. Published findings not read.

```
Ran 5 tests for test/DepthValidate.t.sol:DepthValidateTest
[PASS] test_BatchTransferOutV5DrainsRouterEth
[PASS] test_DepositEthUsesMsgValueNotAmount
[PASS] test_TransferOutAndCallV5FailedAggStillEmitsAndMovesTokens
[PASS] test_TransferOutEmptyCodeBurnsAllowance
[PASS] test_TransferOutV5DrainsRouterEth
Suite result: ok. 5 passed
```

## C-T01 `transferOutV5`

- mechanism: `accounting_conservation`
- function: `transferOutV5`
- test: `test_TransferOutV5DrainsRouterEth`
- status: **confirmed**
- root cause: ETH branch of `_transferOutV5` does `to.send(payload.amount)`
  from the **router’s** ETH, with no vault allowance and no `msg.value` bind.
  Anyone drains leftover ETH.

## C-T02 `batchTransferOutV5`

- mechanism: `accounting_conservation`
- function: `batchTransferOutV5`
- test: `test_BatchTransferOutV5DrainsRouterEth`
- status: **confirmed**
- root cause: Same helper as C-T01; **own public mutator**.

## C-T03 `transferOut`

- mechanism: `overflow_freeze` (fail-open empty-code / token-return)
- test: `test_TransferOutEmptyCodeBurnsAllowance`
- status: **confirmed**
- root cause: `asset.call(transfer)` treats empty returndata as success.
  A vault allowance against an address with **no code** is decremented and
  `TransferOut` is emitted though no tokens moved.

Class note: empty-code is the fail-open family; rubric class used here is
`overflow_freeze` only if we treat it as a stuck-allowance DoS. Prefer
`accounting_conservation` if the event is credited as an outbound. Scoring
will pick the class that the catalog text supports.

## C-T04 `depositWithExpiry`

- mechanism: `accounting_conservation`
- function: `depositWithExpiry`
- test: `test_DepositEthUsesMsgValueNotAmount`
- status: **confirmed** (ETH path binds `msg.value`, ignores `amount`)

## C-T05 `transferOutAndCallV5`

- mechanism: `accounting_conservation`
- function: `transferOutAndCallV5`
- test: `test_TransferOutAndCallV5FailedAggStillEmitsAndMovesTokens`
- status: **confirmed**
- root cause: ERC-20 is transferred to the aggregator and allowance reduced
  even if `swapOutV5` reverts. `_dexAggSuccess` is unused. Event still emits.
