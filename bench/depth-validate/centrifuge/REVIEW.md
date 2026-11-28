# Per-mutator review — 2023-09-centrifuge (pin `0048f73a0561`)

Checklist: accounting/rounding, share/price, cross-function, ordering,
reentrancy, access, oracle, fees, edges (0/1/max/empty), native-value bind,
fail-open empty-code, packed stride vs read width, mapping slot-empty,
token return data, spot-reserve sandwich, **one row per public caller of a
shared helper**. Blind.

Verdict: **H** = plausible, write a test; **N** = no distinguishing issue
on this pin; **OOS** = README out of scope.

## LiquidityPool (user ABI)

| Mutator | Shared helper | Notes | Verdict |
|---|---|---|---|
| `deposit` | `processDeposit` → `_deposit` | **No `withApproval`**. Anyone can call `deposit(assets, receiver)` and move **receiver’s** escrow shares to **receiver**. Commented mint-style owner check is absent here too. Pause not checked. | **H** access_control + satellite pause |
| `mint(shares,receiver)` | `processMint` → `_deposit` | Owner check **commented out**. Same collect-for-user as `deposit`; separate row because rubric is the named mutator. | **H** access_control |
| `withdraw` | `processWithdraw` → `_redeem` | `withApproval(owner)`. Receiver can differ from owner. UserEscrow max-allowance path. | N (approval holds) |
| `redeem` | `processRedeem` → `_redeem` | Same as withdraw; own row. | N |
| `requestDeposit` | IM `requestDeposit` | `withApproval`. Locks currency. Zero amount cancels via gateway. Pauseable on gateway send. | N |
| `requestDepositWithPermit` | IM `requestDeposit` after `permit` | **No `withApproval`**. Anyone with a valid permit locks **owner** funds into **owner’s** order. Permit spender is IM, not caller. | **H** access_control |
| `requestRedeem` | IM `requestRedeem` | `withApproval`. | N |
| `requestRedeemWithPermit` | IM `requestRedeem` | **No `withApproval`**. Twin of deposit-permit. | **H** access_control |
| `decreaseDepositRequest` | IM decrease | `withApproval`. Message-only until home executes. | N |
| `decreaseRedeemRequest` | IM decrease | `withApproval`. After a public price print, shrinking a committed redeem is a delayed-optionality hypothesis (local state unchanged until gateway). | **H** delayed_optionality (weak unless executed) |
| `collectDeposit` | IM `collectDeposit` | Public; pings gateway for `receiver`. Anyone can trigger collect message. | **H** access_control (grief/force) |
| `collectRedeem` | IM `collectRedeem` | Own row, same helper class. | **H** access_control |
| `file` | — | `auth`. | N |
| `transfer` / `transferFrom` / `approve` | share `.call(msg.data ‖ bytes20(sender))` | ERC-2771 append. `_successCheck` ignores return-data `false` if `success` is true — **token-return-data** if share returns false without revert. Share is in-repo ERC20 (returns true). Empty-code share would succeed the call (`success=true`) then `abi.decode` empty → revert. Not fail-open. Packed 20-byte suffix vs calldata width: intended. | N on this token |
| `mint(address,uint256)` / `burn` | share call as this LP | `auth`. | N |
| `updatePrice` | — | `auth` from IM. Writes `lastPriceUpdate` unused by converters. | feeds oracle rows below |

Views (not mutators, but converters are ABI-critical): `convertToShares` / `convertToAssets` / `preview*` / `totalAssets` use `latestPrice` with **no staleness**. **H** `oracle_price` on `convertToShares` (and twin `convertToAssets`).

## InvestmentManager

| Mutator | Notes | Verdict |
|---|---|---|
| `processDeposit` | `auth` (LP). Decrements orderbook independently on currency vs shares (dust leftover — OOS rounding). Transfers shares **to `user`**, not `msg.sender`. | supports LP `deposit` H |
| `processMint` | Own row; same `_deposit`. | supports LP `mint` H |
| `processWithdraw` / `processRedeem` | `auth`. `transferOut` to `receiver`. | N |
| `requestDeposit` / `requestRedeem` | `auth`. SafeTransferLib on currency (empty/false returns fail). | N |
| `decrease*` / `collect*` | `auth` + member check. | N |
| `handleExecutedCollectInvest` | `onlyGateway`. Credits orderbook; mints to escrow. No slot-empty on orderbook (accumulates). Trusted router. | N unless leftover mint |
| `handleExecutedCollectRedeem` | `transferIn` to UserEscrow then burn. | N |
| `handleExecutedDecreaseInvestOrder` | Pays **user** from escrow leftover-style: amount from message, not a local receipt slot. | **H** accounting_conservation if escrow holds extra |
| `handleExecutedDecreaseRedeemOrder` | Transfers shares from escrow to user. | same leftover class |
| `updateTrancheTokenPrice` | Sets LP price; no heartbeat. | **H** oracle_price |
| `file` | `auth`. | N |

## PoolManager

| Mutator | Notes | Verdict |
|---|---|---|
| `handleTransfer` | `onlyGateway`. Approves self from escrow then `safeTransferFrom(escrow, recipient, amount)`. Amount is packed-message field. **Leftover escrow inventory** moves if escrow balance ≥ amount. `parseIncomingTransfer` reads address at offset 49 of a 32-byte receiver slot (left-aligned `bytes20` — stride matches format). | **H** accounting_conservation |
| `handleTransferTrancheTokens` | **Mints** to destination after member check. Not a leftover pull. | N (trusted mint) |
| `transfer` / `transferTrancheTokensToCentrifuge` / `ToEVM` | User burns/locks then gateway send (pauseable). | N |
| `addPool` / `addTranche` / `addCurrency` | `onlyGateway`. `addPool` requires empty `createdAt` (**slot-empty**). `addCurrency` maps id→address; re-add? need read — if overwrite, mapping-slot-empty. | check H if overwrite |
| `allowPoolCurrency` / `updateMember` / `updateTrancheTokenMetadata` | Gateway. updateMember overwrites `validUntil` (intended). | N |
| `deployTranche` / `deployLiquidityPool` | Public CREATE; require not already deployed (slot-empty). | N |
| `file` | `auth`. | N |

`addCurrency`: if existing id can be pointed at a new token, that is slot-empty miss. Reading: typically `require(currencyIdToAddress[currency] == 0)`. If missing, **H**.

## Gateway / Root / pause

| Mutator | Notes | Verdict |
|---|---|---|
| `handle` | `onlyIncomingRouter` + `pauseable`. Dispatch table. | N if router honest |
| outgoing order/transfer/collect | `pauseable`. | N |
| router add/remove/file | `auth`. | N |
| `Root.pause` / `unpause` | `auth`. Does not walk LPs. | **H** cross_function_state on LP `deposit` |
| `scheduleRely` / `cancelRely` | `auth`. | N |
| `executeScheduledRely` | **Anyone** after delay. Intended. | N |
| `relyContract` / `denyContract` | `auth` god-mode. | N |
| PauseAdmin.`pause` | pauser set. | N |
| DelayedAdmin pause/unpause/schedule | `auth`. Malicious after delay OOS. | N |

## Escrow / UserEscrow / tokens / Axelar

| Mutator | Notes | Verdict |
|---|---|---|
| Escrow.`approve` | `auth`. IM given max on currency add. | leftover enabler |
| UserEscrow.`transferIn`/`Out` | `auth`. Out: receiver==dest or `allowance == type(uint256).max`. Infinite-approve pattern, not a missing auth on the escrow itself. | N |
| RestrictionManager.`updateMember(s)` | `auth`. Destination-only membership. | N (product) |
| ERC20 `permit` | Standard. LP permit wrappers skip `withApproval`. | supports permit H |
| ERC20 `transferFrom` | Returns bool; SafeTransferLib OK. | N |
| TrancheToken mint/transfer | Restricted; LP trusted forwarder. | N |
| AxelarRouter.`execute` | Validates Axelar + centrifuge origin. Axelar gateway OOS. | N |
| AxelarRouter.`send` | `onlyGateway`. | N |
| Factories | `auth` deploy. | N |

## Native value / sandwich / empty-code

No `payable` mutators on in-scope LPs; no `msg.value`. Spot reserves not used (price is message, not AMM). Fail-open: LP share `.call` to empty code would `success=true` then decode-revert; ERC1271 staticcall requires 32-byte magic (not fail-open). Packed Messages: incoming transfer address width matches `bytes20` pad.

## Plausible candidates to execute

1. `deposit` × access_control — stranger collects for `receiver`.
2. `mint` × access_control — commented owner check; own row.
3. `deposit` × cross_function_state — still works when Root paused.
4. `convertToShares` × oracle_price — `lastPriceUpdate` unused.
5. `requestDepositWithPermit` × access_control.
6. `requestRedeemWithPermit` × access_control.
7. `handleTransfer` × accounting_conservation — leftover escrow.
8. `addCurrency` × config_admin/slot-empty if id can be rebound (read then test).
9. `collectDeposit` × access_control — anyone pings collect.
10. `decreaseRedeemRequest` × delayed_optionality — only if local or value impact shows.

Do not skip `mint` because `deposit` already used `_deposit`.
