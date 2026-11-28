# Per-function review — DODO pre-audit `d4834a4`

Methodology: `SYSTEM_PROMPT.md` hunter families + leftover-router-inventory card. Owner/bot trusted (Q&A). Each public/external mutator checked for accounting/rounding, share/price math (N/A — no vault shares), cross-function state, ordering, reentrancy, access control, oracle/price, fees, edges (0, 1, max, empty swapData).

Published findings not read.

---

## GatewaySend

### `initialize` / owner setters / `_authorizeUpgrade`

Access: initializer + `onlyOwner`. Trusted. `DODOApprove` has no setter — frozen at init; wrong approve target is a deploy footgun, not an unprivileged bug. `setGateway` retargets `onlyGateway`. No pause family.

### `concatBytes` (public pure)

Memory copy helper. Gas-heavy loop, no value. Encoding used for `externalId || payload`. No typed hash family hit.

### `depositAndCall(fromToken, amount, swapData, target, asset, dstChainId, payload)` payable

Checklist:

- **Pull vs swap bind.** User pull is `fromToken`/`amount`. Swap is 100% `swapData` → `MixSwapParams`. No require `params.fromToken == fromToken` or `params.fromTokenAmount == amount`. **Leftover inventory.** Attacker with dust of token X on the gateway (prior failed hop, `receive`, fee-on-transfer remainder, donation) sets `fromToken=X` in swapData and drains X while depositing some other `amount` of `fromToken` (or even 0-value ETH if fromToken is ETH and msg.value>=0... require msg.value>=amount).
- **ETH value.** `_doMixSwap` always `mixSwap{value: msg.value}`. ERC-20 hop with stray `msg.value` sends ETH to the router. Family: leftover ETH / fee_conservation.
- **Output bind.** Deposit uses `outputAmount` of `asset`. Router may return token T while `asset` is a different address; `_handleERC20Deposit` then `approve+deposit` of `asset` from **this** contract's `asset` balance. Drains leftover `asset`. If `asset==ETH` but swap paid ERC-20, `_handleETHDeposit` spends `outputAmount` wei of contract ETH (donation/msg.value leftovers).
- **Empty swapData.** `decodeCompressedMixSwapParams` returns zeroed params (`fromToken=0`). Then `approve(0, 0)` and `mixSwap(0,0,0,...)` — likely revert, not passthrough. Contrast ZEVM `_doMixSwap` which short-circuits on empty data. Cross-function inconsistency; empty-pool family on the EVM send path.
- **Zero amount.** ERC-20 `transferFrom` 0 may succeed; mixSwap 0; deposit 0. Probably useless, not theft.
- **Reentrancy.** External calls: token, router, gateway. No guard. Router callback could reenter `depositAndCall` and consume the just-pulled tokens via mismatched swapData. Standard leftover/callback family.
- **Rounding.** None in this contract; router minReturn is user-supplied (slippage is the user's problem).
- **Access.** Public — intended.

### `depositAndCall(target, amount, asset, dstChainId, payload)` payable (no swap)

- ETH: `require(msg.value >= amount)` then `_handleETHDeposit(..., msg.value, ...)`. **If `msg.value > amount`, extra ETH is bridged.** User-facing overpay, or a router/multicall that attaches extra wei. Not leftover of *other users* unless the extra is not the caller's. Still an amount-binding break vs the event which logs `amount`.
- ERC-20: pull `amount`, deposit `amount`. `msg.value` is ignored (not forwarded). OK.
- Event `EddyCrossChainSend` logs `amount` even when ETH deposited is `msg.value`.

### `_doMixSwap` (internal, called from deposit and onCall)

Covered above. Approve amount = `params.fromTokenAmount`, not credited amount.

### `onCall(MessageContext, message)` onlyGateway payable

- Trusts packed `amount`, `fromToken`, `toToken`, `swapData`, `recipient` from the **message**, not from Zeta credit.
- ERC-20: `transferFrom(gateway, this, amount)` — amount is the **decoded** amount. If the gateway approved the true credit N but message says M>N, revert; if M<N, remainder stays on gateway (not this contract). If this contract already holds `fromToken`, swap can still use params.fromTokenAmount > M (leftover).
- ETH: no pull; relies on `msg.value`. Decoded `amount` unused for the ETH pull. mixSwap still `{value: msg.value}` and may use params.
- `fromToken == toToken`: `outputAmount = amount` (decoded), then transfer that much of `toToken`. If leftover `toToken` exists, decoded amount can exceed what this hop just received.
- Recipient: `address(bytes20(recipient))` — prefix of a longer bytes payload.
- Pays ETH with `.transfer` (2300 gas) — contracts that need more gas are bricked (DoS for those receivers), not theft.
- **Return value `return ""`.** Zeta `Callable.onCall` is `returns (bytes4)`. Empty return may mark the call failed depending on gateway checks — freeze of the hop. Need a test against the interface, not assumed.
- No min-output check beyond router `minReturnAmount` inside attacker-supplied swapData.

### `onRevert` onlyGateway

Pays `context.asset` of `context.amount` to `address(uint160(bytes20(revertMessage[32:])))`. Sender path sets `revertMessage = externalId || bytes20(msg.sender)`. If a **different** contract used this gateway as `revertAddress` with attacker-chosen `revertMessage`, funds sitting here for that revert pay the attacker. In-protocol Send always stamps `msg.sender`. Cross-function: any leftover `context.asset` matching a crafted revert would be taken — but `onlyGateway` and amount is what the gateway returns. Classic refund-recipient family if the far side can set `revertMessage`; Zeta docs say the **original** revertOptions are used. Treat as conditional; still write a unit that shows **unchecked recipient bytes**.

### `receive` / `fallback`

Accept ETH. Combined with `_doMixSwap{value: msg.value}` and ETH deposits of `outputAmount` from balance, this is the inventory source.

---

## GatewayCrossChain

### owner setters / `superWithdraw`

Trusted. `superWithdraw` of `_ETH_ADDRESS_` uses `safeTransferETH` to treasury. ZRC-20 uses `safeTransfer`. Can drain user-in-flight balances — owner trusted.

### `uniswapv2PairFor` / path helpers

Hardcoded init code hash (UniswapV2). `_existsPairPool` is **balance>0**, not `getReserves` or factory `getPair`. Dust in a CREATE2 address that is **not** a pair, or a drained pair with 1 wei, flips the path between direct and WZETA-hop. **Oracle/price:** thin-pool / dust-pair manipulation of the gas-buy path. Empty-pool family.

### `_handleFeeTransfer`

`fee = amount * feePercent / 1000` (truncate toward zero). Tiny amounts can pay 0 fee. No cap; owner trusted. Transfers fee **before** swap. Token with fee-on-transfer would desync (OOS weird tokens).

### `_doMixSwap(swapData, amount, params)`

Empty data: return `amount` (good passthrough). Else approve **`amount`** of **`params.fromToken`** (not `zrc20`) then mixSwap **`params.fromTokenAmount`**. If `params.fromToken != zrc20`, spends leftover of another ZRC-20. If `params.fromTokenAmount > amount`, router `transferFrom` can pull leftover of the same token. Approve is `amount` so the router cannot pull more than `amount` **via this allowance** — unless a prior allowance on DODOApprove remains. ERC-20 approve overwrites, so leftover drain of the **same** token is capped by `amount` unless the token is the inbound one and leftover ≥ `fromTokenAmount - amount`... wait: approve(`amount`) then mixSwap(`fromTokenAmount`). Router pulls `fromTokenAmount`. If `fromTokenAmount > amount`, pull fails **unless** there is already an allowance ≥ fromTokenAmount. Previous hop approved `amount_prev` then router pulled `fromTokenAmount_prev`. If they differ, leftover allowance possible.

If `fromTokenAmount <= amount` but leftover exists: router pulls `fromTokenAmount` from the credited pile; leftover stays. Inverse: `fromTokenAmount > balance` reverts — freeze.

**Testable theft:** inbound token T credited `amount`, leftover T' on the contract, params.fromToken=T', params.fromTokenAmount ≤ leftover, approve(T', amount) which may be > leftover... approve doesn't need balance. Router pulls T' leftover. User's T remains (minus fee already sent). Attacker profits T' if they are the receiver of the swap output.

### `onCall(context, zrc20, amount, message)` onlyGateway

- Fee on `zrc20` then `amount -= fee`. Swap uses decoded params vs remaining `amount`.
- `targetZRC20` / `dstChainId` fully from message. Wrong target token: withdraws leftover of that ZRC-20.
- Bitcoin: `withdrawGasFee()` (no gasLimit) vs EVM `withdrawGasFeeWithGasLimit(gasLimit)` — inconsistency, possibly wrong gas accounting.
- Bitcoin approve `outputAmount + gasFee` while withdrawing `outputAmount - gasFee`. If gateway `transferFrom`s `withdrawAmount + gasFee` = `outputAmount`, extra `gasFee` remains approved.
- `_handleBitcoinWithdraw` `revertMessage` uses `bytes20(sender)` where sender is `decoded.receiver` (BTC bytes) — 20-byte prefix. `onRevert` len==52 then pays that prefix as EVM address (burn/wrong person). If receiver length ≠ 20, CrossChain `withdraw` still concatenates `bytes20(sender)` so revert message is 52 bytes → **immediate transfer to truncated address** instead of refundInfos. **Refund routing bug.**
- EVM path `withdrawAndCall` revertMessage is `externalId || receiver` (full bytes). Good for 20-byte; longer → refundInfos.
- `_swapAndSendERC20Tokens`: `getAmountsIn` on Uniswap; `amountInMax` with slippage/1000; `require(targetAmount - amountInMax > 0)` reverts if quote ≥ target (freeze). `require(balanceOf(gasZRC20) >= gasFee)` is **global balance**, so leftover gas token makes the check pass even if this swap under-delivered (mock/router issues) — leftover gas is then approved to gateway as **this user's** gas, consuming inventory.
- No reentrancy guard; Uniswap/router callbacks.

### `onRevert` / `onAbort`

len==52: pay `bytes20(wallet)`. Else store refund. `onAbort` always stores (never immediate pay) — even for 52-byte EVM wallets. Those users must `claimRefund`. Cross-function: abort vs revert different.

Overwrite: second revert same `externalId` replaces RefundInfo; previous token stuck.

### `claimRefund`

```
receiver = msg.sender
if (walletAddress.length == 20) receiver = bytes20(wallet)
require(bots[msg.sender] || msg.sender == receiver)
require(externalId != 0)
transfer(token, receiver, amount)
delete
```

If `length != 20` (BTC/Solana), `receiver` stays `msg.sender`, so `msg.sender == receiver` is **always true**. **Any address can steal non-EVM refunds.** Q&A says bots process non-EOA refunds — the code allows everyone, not only bots. This is not owner/bot trust; it is missing the bot-only branch.

Event after `delete` logs zeroed storage (cosmetic).

Bot can also claim 20-byte refunds and the tokens go to the **user** (`receiver` overwritten), not the bot — OK. For non-20, bot and attacker both send to themselves.

---

## GatewayTransferNative

### `onCall`

- Fee transferred from inbound `zrc20` but **amount is not reduced** before `_doMixSwap` on the swap branch. Same-token branch correctly pays `amount - fee`. Swap branch approves full `amount` after fee already left the contract — relies on leftover or reverts (freeze) or `params.fromTokenAmount` ≤ remaining.
- `params.fromToken` / leftover inventory: same as CrossChain.
- WZETA branch: `IWETH9.withdraw` then `safeTransferETH` (all gas). Receiver can reenter `claimRefund` or **public `withdraw`**.
- Receiver `bytes20` prefix.

### `withdrawToNativeChain(zrc20, amount, message)` payable

- If `zrc20 != ETH_SENTINEL`, `transferFrom` user. If it **is** ETH sentinel, no pull; `_handleFeeTransfer(ETH_SENTINEL, amount)` does `token.call(transfer)` on `0xEeee…` which is not a contract → **fee transfer fails** (`success=false`) → native ETH withdraw path **frozen**. Edge: documented ETH address used as zrc20.
- `msg.value` forwarded into `_doMixSwap` (Native mixSwap is `{value: msg.value}`). ERC-20 hop with attached ETH: router takes it.
- Fee then `amount -= fee`, then mixSwap. Better than inbound onCall.
- Then same BTC/EVM withdraw internals as CrossChain (including Bitcoin `bytes20` revert truncation).

### `withdraw(externalId, sender, outputToken, amount)` **public**

No `onlyGateway`, no `onlyOwner`, no msg.sender check. Calls `gateway.withdraw(sender, amount, outputToken, revertOptions)` which `transferFrom`s this contract. **Anyone who finds ZRC-20 balance here can withdraw it to an arbitrary `sender`.** Inventory from fees-in-flight, leftover, or mid-swap. Direct access-control break.

CrossChain sibling is `internal` — the Native copy is the live ABI.

### `onRevert` / `onAbort` / `claimRefund`

Same as CrossChain, including non-20-byte claim theft.

---

## Libraries

### `SwapDataHelperLib.decodeCompressedMixSwapParams`

Empty → dummy params with `address(0)` and 1-length empty arrays. Unchecked assembly offsets: short calldata reverts on slice. No token whitelist.

`decodeMessage` always decodes mix params from `swapDataZ` even when length 0.

`buildOutputMessage` packs `bytes32(outputAmount)` — used as amount on dest `onCall`. Dest trusts it.

### `TransferHelper.safeTransfer`

Does not support tokens that return nothing incorrectly if `data.length!=0 && !decode`. Standard. `safeTransferETH` uses `.call` (reentrancy).

### `AccountEncoder.decompressAccounts`

Raw assembly; `isWritable` loads 32 bytes from a 1-byte step — messy but Solana encoding. Wrong accounts → dest fail / abort, not silent theft on ZEVM.

### `UniswapV2Library.getAmountIn`

Standard +1 rounding (Uniswap). Used only for gas buy. Rounding against the user by 1 wei per hop.

### `BytesHelperLib.bytesToAddress`

`mload(add(b, 20))` on a 20-byte copy — OK.

---

## Family coverage vs this ABI

| Family | Surfaces hit |
|---|---|
| Leftover router inventory | `_doMixSwap` × all three contracts; Native/Send `{value: msg.value}` |
| Refundable receipt / wrong recipient | `claimRefund` length≠20; Bitcoin `bytes20(receiver)` onRevert |
| Fee conservation | Native `onCall` fee not subtracted; Send ETH deposit `msg.value`; fee before swap vs params amount |
| Access control | Native `withdraw` public |
| Oracle/price | dust pair `_existsPairPool`; Uniswap gas path |
| Reentrancy | ETH `safeTransferETH` + public `withdraw` / mixSwap callback |
| Empty-pool / ±1 | empty swapData Send vs ZEVM; Uniswap getAmountIn +1 |
| Overflow freeze | `targetAmount - amountInMax` underflow revert; `feePercent*amount` |
| Delayed optionality | no queues |
| Share-price / HWM | N/A |
| Satellite pause | no pause |
| Typed hashes | packed messages, no domain separator |
| Selector wrappers | none |

---

## Plausible issues queued for distinguishing tests

1. Send `_doMixSwap` spends leftover ERC-20 chosen in swapData, not the pulled token.
2. Send `_doMixSwap` forwards `msg.value` on an ERC-20 swap.
3. Send no-swap ETH deposit uses `msg.value` not `amount`.
4. CrossChain/Native `_doMixSwap` swapData `fromToken` ≠ credited `zrc20` drains leftover.
5. Native `withdraw` public drain.
6. `claimRefund` when `walletAddress.length != 20` allows any caller.
7. Native `onCall` charges fee then swaps full `amount` (revert or leftover spend).
8. Bitcoin withdraw revertMessage `bytes20` forces 52-byte onRevert to a truncated address.
9. Dust pair balances flip Uniswap gas path (`_existsPairPool`).
10. Native ETH sentinel `withdrawToNativeChain` fee transfer to `0xEeee` reverts the hop.
