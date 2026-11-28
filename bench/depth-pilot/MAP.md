# System map — DODO Cross-Chain DEX (pre-audit `d4834a4`)

Sources: contest README Q&A + in-scope Solidity only. Mocks are not in-scope but describe the intended ZetaChain call graph the contracts assume.

## What the protocol is

Three upgradeable gateways glue **DODO `mixSwap`** to **ZetaChain `depositAndCall` / `withdrawAndCall` / `onRevert` / `onAbort`**:

| Contract | Chain | Role |
|---|---|---|
| `GatewaySend` | connected EVM (Eth, Polygon, Arb, Base, BNB) | User deposits ERC-20/ETH, optional DODO swap, `gateway.depositAndCall` into Zeta. Destination `onCall` swaps again and pays the receiver. `onRevert` refunds on the source chain. |
| `GatewayCrossChain` | ZetaChain (ZEVM) | Universal contract: inbound `onCall` from Zeta gateway, platform fee, DODO swap on ZEVM, `gateway.withdraw` (BTC) or `withdrawAndCall` (EVM/Solana). Failed dest legs `onRevert`/`onAbort` then `claimRefund`. |
| `GatewayTransferNative` | ZetaChain | (a) inbound `onCall` that settles **on Zeta** (same-token transfer or DODO swap to ZRC-20 / unwrap WZETA). (b) user-initiated `withdrawToNativeChain` that starts a Zeta→other-chain hop (same withdraw path as CrossChain). |

Design notes from Q&A: tokens are ZetaChain-supported assets only; Owner and Bot are trusted; EddyTreasurySafe is trusted only to collect fees; non-EOA refund receivers are meant to be processed by refund bots.

## Actors and roles

| Actor | Trust | Capabilities |
|---|---|---|
| Owner (`OwnableUpgradeable`) | Trusted | `setOwner`, `setGateway`, `setDODORouteProxy`, `setDODOApprove` (CrossChain/Native), `setFeePercent`, `setEddyTreasurySafe`, `setBot`, `setGasLimit` (Send/Native), `superWithdraw` (CrossChain/Native), UUPS `_authorizeUpgrade`. |
| Bot (`bots[addr]`) | Trusted | `claimRefund` for any `externalId` (intended for non-20-byte refund wallets). |
| EddyTreasurySafe | Trusted only to collect fees | Receives `_handleFeeTransfer` cuts and `superWithdraw` payouts. Private storage slot; no getter. |
| Zeta `GatewayEVM` / `GatewayZEVM` | Protocol dependency | Sole caller of `onCall`, `onRevert`, `onAbort` (`onlyGateway`). Pulls approved ZRC-20 on withdraw. |
| DODORouteProxy + DODOApprove | External DEX | `mixSwap` spends approved `fromToken` (or `msg.value` for ETH). Adapters in compressed swap data are attacker-chosen. |
| Uniswap V2 (hardcoded ZEVM addresses) | External AMM | Gas-token acquisition in `_swapAndSendERC20Tokens`. Factory `0x9fd9…`, Router `0x2ca7…`, WZETA `0x5F0b…`. |
| User | Untrusted | `GatewaySend.depositAndCall` (two overloads), `GatewayTransferNative.withdrawToNativeChain`, `claimRefund`, `receive`/`fallback`. Supplies packed `payload` / `swapData` / `message`. |
| Far-chain receiver | Untrusted address/bytes | Receives tokens; may be contract (ETH `.transfer` vs `safeTransferETH`). |

## State variables

### GatewaySend

| Name | Type | Mutators | Notes |
|---|---|---|---|
| `globalNonce` | `uint256` | both `depositAndCall` | Incremented before id. |
| `gasLimit` | `uint256` | `setGasLimit`, `initialize` | Copied into `RevertOptions.onRevertGasLimit`. |
| `DODORouteProxy` | `address` | owner | mixSwap target. |
| `DODOApprove` | `address` | initialize only | ERC-20 approve target. **No setter.** |
| `gateway` | `GatewayEVM` | owner | `onlyGateway` oracle. |
| ETH/ERC-20 balances | implicit | deposits, swaps, refunds, `receive`/`fallback` | Leftover inventory is live value. |

Id: `externalId = keccak256(this, sender, globalNonce, block.timestamp)`.

### GatewayCrossChain / GatewayTransferNative (shared shape)

| Name | Type | Mutators |
|---|---|---|
| `WZETA`, `UniswapRouter`, `UniswapFactory` | constants | — |
| `BITCOIN_EDDY=8332`, `SOLANA_EDDY=1399811149`, `ZETACHAIN=7000` | constants | Eddy DB ids, not necessarily EIP-155. |
| `MAX_DEADLINE=200` | constant | Uniswap deadline `block.timestamp+200`. |
| `EddyTreasurySafe` | `address private` | owner |
| `DODORouteProxy`, `DODOApprove` | `address` | owner |
| `refundInfos[bytes32]` | `RefundInfo{externalId,token,amount,walletAddress}` | `onRevert`, `onAbort`, `claimRefund` |
| `bots[address]` | `bool` | owner |
| `feePercent` | `uint256` | owner; fee = `amount * feePercent / 1000` |
| `slippage` | `uint256` | initialize **only** (no setter); Uniswap `amountInMax` bump `/1000` |
| `gasLimit` | `uint256` | Native has `setGasLimit`; CrossChain initialize only |
| `gateway` | `GatewayZEVM` | owner |
| `globalNonce` | Native only | `withdrawToNativeChain` |

`RefundInfo.externalId != bytes32(0)` is the existence flag (`claimRefund`).

## Packed encodings (trust boundary)

All user/gateway messages are **untyped packed bytes**. Length fields are `uint16`/`uint8`. No EIP-712. No checksum of credited token vs swap params.

**GatewaySend → Zeta payload:** `concatBytes(externalId, payload)` = 32-byte id || user payload.

**Zeta `decodeMessage` (CrossChain `onCall` / Native `withdrawToNativeChain`):**

```
dstChainId(4) || targetZRC20(20) || senderLen(2) || receiverLen(2) || swapDataZLen(2)
|| contractAddressLen(2) || swapDataBLen(2) || accountsLen(2) || sender || receiver
|| swapDataZ || contractAddress || swapDataB || accounts
```

Then `swapDataZ` → `MixSwapParams`.

**Native inbound `decodeNativeMessage`:**

```
targetZRC20(20) || senderLen(2) || receiverLen(2) || sender || receiver || swapData
```

**Dest-chain `buildOutputMessage` / `GatewaySend.decodePackedMessage`:**

```
externalId(32) || outputAmount(32) || receiverLen(2) || crossChainDataLen(2)
|| receiver || crossChainData
crossChainData = fromToken(20) || toToken(20) || swapDataB
```

**Compressed mixSwap:** from/to (20×2), amounts (32×3), directions, deadline, then length-prefixed adapter/pair/assetTo arrays, moreInfo, feeData.

**Solana:** `AccountEncoder.decompressAccounts` then `abi.encode(Input{accounts,data})`.

**Revert messages:**

- EVM 20-byte receiver path: `bytes.concat(externalId, bytes20(receiver))` length 52 → immediate transfer in `onRevert`.
- Longer receiver (BTC/Solana): `bytes.concat(externalId, receiver)` → stored `refundInfos`.
- Bitcoin `withdraw` uses `bytes.concat(externalId, bytes20(sender))` even when `sender` is a BTC script — truncation.

## External / public ABI (in-scope mutators)

### GatewaySend

| Function | Access | Value effect |
|---|---|---|
| `initialize(gateway, route, approve, gasLimit)` | initializer | sets owner=msg.sender |
| `setOwner` | owner | `transferOwnership` |
| `setDODORouteProxy` | owner | |
| `setGateway` | owner | |
| `setGasLimit` | owner | |
| `_authorizeUpgrade` | owner (internal) | |
| `concatBytes` | public pure | encoding helper |
| `depositAndCall(fromToken, amount, swapData, target, asset, dstChainId, payload)` payable | public | pull `amount` of `fromToken` (or require `msg.value>=amount`), `_doMixSwap(swapData)`, deposit `outputAmount` of `asset` |
| `depositAndCall(target, amount, asset, dstChainId, payload)` payable | public | no swap; ETH branch deposits **`msg.value` not `amount`** |
| `onCall(context, message)` payable | `onlyGateway` | decode packed amount/tokens/swap; `transferFrom` gateway if ERC-20; swap or passthrough; pay `bytes20(recipient)` |
| `onRevert(context)` | `onlyGateway` | `safeTransfer(context.asset, bytes20(revertMessage[32:]), context.amount)` |
| `receive` / `fallback` | payable | accept stray ETH |

Internal: `_doMixSwap`, `_handleETHDeposit`, `_handleERC20Deposit`, `_calcExternalId`, `decodePackedMessage`, `decodePackedData`.

### GatewayCrossChain

| Function | Access | Value effect |
|---|---|---|
| `initialize(...)` | initializer | feePercent, slippage, gasLimit |
| owner setters | owner | route, approve, fee, gateway, treasury, bot, owner |
| `superWithdraw(token, amount)` | owner | ETH or ZRC-20 to treasury |
| `uniswapv2PairFor` | public pure | CREATE2 pair |
| `onCall(context, zrc20, amount, message)` | `onlyGateway` | fee on `zrc20`, mixSwap, BTC withdraw or EVM/Sol withdrawAndCall |
| `onRevert` | `onlyGateway` | len==52 pay EOA else store refund |
| `onAbort` | `onlyGateway` | always store refund |
| `claimRefund(externalId)` | bot **or** decoded 20-byte wallet **or** anyone if wallet length ≠ 20 | pays `refundInfo.token/amount` |
| `receive` / `fallback` | payable | |

Internal: `_handleFeeTransfer`, `_doMixSwap`, `_swapAndSendERC20Tokens`, `_handleBitcoinWithdraw`, `_handleEvmOrSolanaWithdraw`, `withdraw`, `withdrawAndCall`, Uniswap path helpers.

### GatewayTransferNative

Same owner surface as CrossChain plus `setGasLimit` and `globalNonce`.

| Function | Access | Value effect |
|---|---|---|
| `onCall(...)` | `onlyGateway` | fee on inbound `zrc20`; same-token: pay `amount-fee`; else mixSwap then transfer target or unwrap WZETA |
| `withdrawToNativeChain(zrc20, amount, message)` payable | **public** | pull `amount` unless zrc20 is ETH sentinel; fee; mixSwap; BTC/EVM/Sol withdraw |
| `withdraw(externalId, sender, outputToken, amount)` | **public** | `gateway.withdraw` pulling `amount` of `outputToken` from **this** contract |
| `onRevert` / `onAbort` / `claimRefund` | same as CrossChain | |
| `receive` / `fallback` | payable | |

`withdraw` is `public` here and `internal` on CrossChain — different access.

## Value flows

```
EVM user
  --depositAndCall(+optional mixSwap)--> GatewaySend
      --GatewayEVM.depositAndCall--> ZEVM mints/credits ZRC20
          --onCall--> GatewayTransferNative  (settle on Zeta)
          --onCall--> GatewayCrossChain      (continue to dest)

Zeta user
  --withdrawToNativeChain(+mixSwap)--> GatewayTransferNative
      --GatewayZEVM.withdraw[AndCall]--> dest GatewaySend.onCall
          --optional mixSwap--> dest receiver

Failure
  dest revert --> source GatewaySend.onRevert (EVM)  OR
  ZEVM onRevert (len 52 pay / else refundInfos) / onAbort (always refundInfos)
      --claimRefund--> receiver or bot
```

Fee: `_handleFeeTransfer` takes `amount * feePercent / 1000` of the **input** token to `EddyTreasurySafe` **before** the Zeta-side swap (CrossChain `onCall`, Native `withdrawToNativeChain`). Native inbound `onCall` transfers the fee but, on the swap branch, still passes the **pre-fee** `amount` into `_doMixSwap`.

Gas for ZEVM withdraw: if `targetZRC20 == gasZRC20`, subtract `gasFee` and approve `outputAmount + gasFee` (Bitcoin) or `outputAmount + gasFee` (EVM same-gas). If different, Uniswap `swapTokensForExactTokens` for `gasFee`, then approve leftover target and gas token.

## `_doMixSwap` binding (inventory)

**GatewaySend:** decode swapData; `approve(DODOApprove, params.fromTokenAmount)` of `params.fromToken`; `mixSwap{value: msg.value}(..., params.fromTokenAmount, ...)`. Credited `fromToken`/`amount` from the user argument are **not** checked against params.

**CrossChain / Native:** if `swapData.length==0` return `amount`; else `approve(DODOApprove, amount)` of `params.fromToken` then `mixSwap(..., params.fromTokenAmount, ...)`. Native also forwards `{value: msg.value}`.

So three independent quantities exist: (1) tokens actually sitting on the gateway, (2) `amount` approved, (3) `fromTokenAmount` the router is told to pull. Leftover inventory family applies whenever (1) has a surplus of `params.fromToken` or ETH.

## Invariants (falsifiable)

1. **Conservation of credited asset.** Tokens pulled from a user or credited by the Zeta gateway for a hop are the only tokens a subsequent `mixSwap`/`withdraw` may spend. Surplus of any other asset on the gateway is not spendable by an unrelated user's swapData.
2. **Amount binding.** `mixSwap.fromTokenAmount` equals the credited (post-fee) amount. Approve equals that amount, then cleared or reduced to zero.
3. **Output asset binding.** Tokens deposited to Zeta / paid to the receiver are the `asset` / `toToken` / `targetZRC20` named for that hop, not a leftover of a different token.
4. **ETH value.** `msg.value` on an ERC-20 hop is not consumed by the router. ETH no-swap deposit uses `amount`, not a larger `msg.value`.
5. **Fee once, on the input, not double-counted in the swap notional.** After fee, remaining `amount - fee` is what is swapped or transferred.
6. **Refund recipient.** `onRevert`/`claimRefund` pay the original depositor (or the bot **only** when the wallet is a non-EVM encoding). A random caller cannot take a BTC/Solana refund.
7. **Refund uniqueness.** Each `externalId` pays at most once (`delete` after claim). `onRevert` overwrite of the same id can change token/amount/wallet before claim.
8. **Gateway-only callbacks.** `onCall`/`onRevert`/`onAbort` revert unless `msg.sender == gateway`.
9. **Withdraw authority.** Only the intended hop (`onCall` / `withdrawToNativeChain` internals) may `gateway.withdraw` against this contract's ZRC-20.
10. **Gas solvency.** A hop reverts rather than withdrawing more gas than `outputAmount` (`NotEnoughToPayGasFee`). Uniswap gas buy cannot spend more than `amountInMax` of the user's output.
11. **Pause/emergency.** There is no pause. Owner upgrade and `superWithdraw` are the only brakes.
12. **Empty swapData.** `swapData.length==0` means no swap; output equals credited amount (post-fee). First-hop empty pool / zero amount must not unlock foreign inventory.
13. **Receiver decoding.** `address(bytes20(recipient))` / `address(uint160(bytes20(wallet)))` must be the intended 20-byte EVM wallet, not a prefix of a longer encoding.
14. **onCall return.** Zeta Callable `onCall` is specified to return `bytes4`. Send's `return ""` is empty bytes.

## Out of scope / trusted

- Owner/bot misconfiguration, feePercent, route proxy replacement.
- EddyTreasurySafe stealing collected fees.
- ZetaChain gateway implementation (imported, not in file list) except how **this** code calls it.
- Weird ERC-20 outside Zeta's supported asset list (Q&A).
- Off-chain refund bots delaying (Q&A: assumed live except the non-EOA manual path).
