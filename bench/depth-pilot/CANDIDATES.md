# Confirmed candidates — 2025-05-dodo-cross-chain-dex (depth pilot)

Pin `d4834a468f7d`. Tests run on `/tmp/dodo-contest/omni-chain-contracts` (that commit) with `forge test --match-contract DepthPilotTest --no-dynamic-test-linking`.
Harness: contest in-scope implementations + local ERC-20/ZRC-20/router doubles so Uniswap fork RPC is not required. No published findings were read.

**Rule:** only rows with a **passing** distinguishing test are confirmed. Unexecuted review notes are omitted.

Source: `bench/depth-pilot/tests/DepthPilot.t.sol` (copy of the file executed in the contest tree).

```
Ran 12 tests for test/DepthPilot.t.sol:DepthPilotTest
[PASS] test_ClaimRefundEvmWalletEnforcesReceiver
[PASS] test_ClaimRefundNonEvmWalletAnyoneCanTake
[PASS] test_CrossChainMixSwapWrongFromTokenDrainsLeftover
[PASS] test_NativeEthSentinelFeeTransferReverts
[PASS] test_NativeOnCallFeeNotSubtractedFromSwapAmount
[PASS] test_NativeOnCallMixSwapWrongFromTokenDrainsLeftover
[PASS] test_NativeWithdrawIsPublicDrain
[PASS] test_NativeWithdrawTruncatesRevertReceiverTo20Bytes
[PASS] test_SendEthDepositUsesMsgValueNotAmount
[PASS] test_SendForwardsMsgValueOnErc20Swap
[PASS] test_SendMixSwapDrainsLeftoverInventory
[PASS] test_SendOnCallMixSwapWrongFromTokenDrainsLeftover
Suite result: ok. 12 passed; 0 failed
```

`test_ClaimRefundEvmWalletEnforcesReceiver` is a control (length-52 `onRevert` pays the 20-byte wallet immediately). Not a candidate.

## C-D01 `depositAndCall`

- mechanism: `accounting_conservation`
- function: `depositAndCall` (swap overload on `GatewaySend`)
- test: `test_SendMixSwapDrainsLeftoverInventory`
- status: **confirmed**
- root cause: `_doMixSwap` approves and `mixSwap`s `params.fromToken` / `params.fromTokenAmount` from compressed `swapData`, not the `fromToken`/`amount` just pulled. Leftover ERC-20 on the gateway is drained.

## C-D02 `depositAndCall`

- mechanism: `fee_conservation`
- function: `depositAndCall` (swap overload)
- test: `test_SendForwardsMsgValueOnErc20Swap`
- status: **confirmed**
- root cause: `_doMixSwap` always calls `mixSwap{value: msg.value}`. An ERC-20 hop with stray ETH sends that ETH to the router.

## C-D03 `depositAndCall`

- mechanism: `accounting_conservation`
- function: `depositAndCall` (no-swap overload)
- test: `test_SendEthDepositUsesMsgValueNotAmount`
- status: **confirmed**
- root cause: ETH branch requires `msg.value >= amount` then `_handleETHDeposit(..., msg.value)`. Extra wei is bridged, not `amount`.

## C-D04 `onCall`

- mechanism: `accounting_conservation`
- function: `onCall` (`GatewaySend`)
- test: `test_SendOnCallMixSwapWrongFromTokenDrainsLeftover`
- status: **confirmed**
- root cause: dest `onCall` mixSwap uses packed `swapData` `fromToken`/`fromTokenAmount`. Leftover of that token on `GatewaySend` is swapped and paid to `bytes20(recipient)` even when the packed `fromToken` is a different credited asset.

## C-D05 `onCall`

- mechanism: `accounting_conservation`
- function: `onCall` (`GatewayCrossChain`)
- test: `test_CrossChainMixSwapWrongFromTokenDrainsLeftover`
- status: **confirmed**
- root cause: `_doMixSwap` approves `params.fromToken` for the inbound `amount` then `mixSwap`s `params.fromTokenAmount`. If those names are not the credited `zrc20`, leftover of `params.fromToken` up to the inbound allowance is consumed. (Approve is the inbound amount, so drain is capped by that allowance.)

## C-D06 `onCall`

- mechanism: `accounting_conservation`
- function: `onCall` (`GatewayTransferNative`)
- test: `test_NativeOnCallMixSwapWrongFromTokenDrainsLeftover`
- status: **confirmed**
- root cause: same `_doMixSwap` bind failure on the Zeta-settlement path. Credited `z1` stayed; leftover `z3` was swapped to the receiver.

## C-D07 `onCall`

- mechanism: `fee_conservation`
- function: `onCall` (`GatewayTransferNative`)
- test: `test_NativeOnCallFeeNotSubtractedFromSwapAmount`
- status: **confirmed**
- root cause: `_handleFeeTransfer` moves `amount * feePercent / 1000` of inbound `zrc20`, but the swap branch still `approve`s/`mixSwap`s the **pre-fee** `amount`. Without leftover, the hop reverts (freeze). With leftover equal to the fee, the hop succeeds by spending inventory that is not this credit.

## C-D08 `withdraw`

- mechanism: `access_control`
- function: `withdraw` (`GatewayTransferNative`)
- test: `test_NativeWithdrawIsPublicDrain`
- status: **confirmed**
- root cause: `withdraw` is `public` (internal on `GatewayCrossChain`). Anyone can `gateway.withdraw` against this contract's ZRC-20 if an allowance to the gateway remains (the Bitcoin/EVM hop path approves the gateway).

## C-D09 `claimRefund`

- mechanism: `access_control`
- function: `claimRefund` (`GatewayCrossChain` and `GatewayTransferNative`)
- test: `test_ClaimRefundNonEvmWalletAnyoneCanTake`
- status: **confirmed**
- root cause: if `walletAddress.length != 20`, `receiver` stays `msg.sender`, so `msg.sender == receiver` is always true. Any caller takes BTC/Solana (non-20-byte) refunds. Q&A said bots process non-EOA refunds; the code does not restrict to bots.

## C-D10 `withdrawToNativeChain`

- mechanism: `overflow_freeze`
- function: `withdrawToNativeChain`
- test: `test_NativeEthSentinelFeeTransferReverts`
- status: **confirmed**
- root cause: `zrc20 == 0xEeee…` skips `transferFrom`, then `_handleFeeTransfer` does `safeTransfer` on that sentinel. The call fails; a non-zero feePercent freezes the native-ETH withdraw path.

## C-D11 `withdraw`

- mechanism: `cross_function_state`
- function: `withdraw` (`GatewayTransferNative`)
- test: `test_NativeWithdrawTruncatesRevertReceiverTo20Bytes`
- status: **confirmed**
- root cause: `revertMessage = bytes.concat(externalId, bytes20(sender))` is always 52 bytes. A BTC/Solana `sender` is truncated to 20 bytes. `onRevert` treats length 52 as an EVM wallet and pays that prefix immediately instead of storing `refundInfos`.
