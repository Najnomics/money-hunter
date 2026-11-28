# Confirmed candidates — 2023-09-centrifuge (depth-validate, blind)

Pin `0048f73a05618588026e799a310c32b14cfafaac`. Tests run on `/tmp/centrifuge-contest`
with `forge test --match-contract DepthValidateTest --no-dynamic-test-linking`.
No published findings were read.

**Rule:** only rows with a **passing** distinguishing test are confirmed.

Source: `bench/depth-validate/centrifuge/tests/DepthValidate.t.sol` (copy of the
file executed in the contest tree).

```
Ran 8 tests for test/DepthValidate.t.sol:DepthValidateTest
[PASS] test_AnyoneCanCollectDepositForInvestor
[PASS] test_ConvertToSharesIgnoresLastPriceUpdateAge
[PASS] test_DepositSucceedsWhileRootPaused
[PASS] test_HandleTransferDrainsLeftoverEscrow
[PASS] test_RequestDepositWithPermitAnyoneCanLockOwner
[PASS] test_RequestRedeemWithPermitAnyoneCanLockOwnerShares
[PASS] test_StrangerDepositCollectsInvestorSharesToInvestor
[PASS] test_StrangerMintCollectsInvestorSharesToInvestor
Suite result: ok. 8 passed; 0 failed
```

## C-C01 `deposit`

- mechanism: `access_control`
- function: `deposit`
- test: `test_StrangerDepositCollectsInvestorSharesToInvestor`
- status: **confirmed**
- root cause: `deposit` has no `withApproval`. Anyone can `deposit(assets, receiver)`
  and move that receiver’s fulfilled epoch shares from escrow to the receiver.
  The caller cannot redirect shares to themselves unless they are the receiver
  and already own `maxDeposit`.

## C-C02 `mint`

- mechanism: `access_control`
- function: `mint`
- test: `test_StrangerMintCollectsInvestorSharesToInvestor`
- status: **confirmed**
- root cause: Same `_deposit` helper as `deposit`, but this is its **own** ABI
  mutator. The `receiver == msg.sender` require is commented out.

## C-C03 `deposit`

- mechanism: `cross_function_state`
- function: `deposit`
- test: `test_DepositSucceedsWhileRootPaused`
- status: **confirmed**
- root cause: `Root.pause` gates Gateway in/out only. After pause,
  `collectDeposit` reverts `Gateway/paused` while `deposit` still pays the
  receiver from escrow.

## C-C04 `convertToShares`

- mechanism: `oracle_price`
- function: `convertToShares`
- test: `test_ConvertToSharesIgnoresLastPriceUpdateAge`
- status: **confirmed**
- root cause: `updatePrice` writes `lastPriceUpdate` but converters divide by
  `latestPrice` with no heartbeat/staleness gate. After a 365-day warp the
  quote is unchanged.

## C-C05 `requestDepositWithPermit`

- mechanism: `access_control`
- function: `requestDepositWithPermit`
- test: `test_RequestDepositWithPermitAnyoneCanLockOwner`
- status: **confirmed**
- root cause: No `withApproval`. A stranger who observes a permit locks the
  owner’s currency into the owner’s invest order (spender is InvestmentManager).

## C-C06 `requestRedeemWithPermit`

- mechanism: `access_control`
- function: `requestRedeemWithPermit`
- test: `test_RequestRedeemWithPermitAnyoneCanLockOwnerShares`
- status: **confirmed**
- root cause: Twin of C-C05 on the redeem mutator (own row; shared
  `requestRedeem` helper).

## C-C07 `handleTransfer`

- mechanism: `accounting_conservation`
- function: `handleTransfer`
- test: `test_HandleTransferDrainsLeftoverEscrow`
- status: **confirmed**
- root cause: Inbound transfer amount is taken from escrow with no local
  receipt slot. Extra ERC-20 sitting in escrow (no matching outgoing lock in
  this test) is paid to the message recipient. Relies on a trusted incoming
  router to submit the message.

## C-C08 `collectDeposit`

- mechanism: `access_control`
- function: `collectDeposit`
- test: `test_AnyoneCanCollectDepositForInvestor`
- status: **confirmed**
- root cause: Public; anyone can ping collect for a member. Own row versus
  `deposit`/`mint` which settle locally.
