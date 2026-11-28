# Depth pilot result — 2025-05-dodo-cross-chain-dex

Candidates committed in `792ff1c` **before** this fetch. Scoring uses `bench/RUBRIC.md` (same function name **and** same mechanism class). Honesty over headline score.

Published catalog: Sherlock judging README, 5 High + 12 Medium = **17** (same `n` as Phase 3).

Wall clock (clone → score): **~15 minutes** (session start 19:00 UTC, score 19:10 UTC). Tool-call volume: **on the order of 90–110** (clone/build, map, review, test compile/fix loop, then fetch). Phase 3 shallow DODO was minutes with **no** executed tests.

## Shallow vs deep

| | Matched / n | Recall | FP candidates | Executed-confirmed (matched findings whose test is the same root cause) |
|---|---:|---:|---:|---:|
| Phase 3 shallow | 0 / 17 | 0.000 | 5 | 0 |
| Depth pilot | **6 / 17** | **0.353** | **3** | **3** |

Phase 3 near-miss (not counted then): M-3 `onCall` with candidate class `accounting_conservation`. Depth reclassified that surface as `fee_conservation` and **matched M-3**.

## Matches (6)

| Finding | Function (rubric) | Class | Candidate | Executed-confirmed |
|---|---|---|---|---|
| H-1 leftover swap vs withdraw token | `onCall` | `accounting_conservation` | C-D05 (also C-D04/C-D06 same pair) | **false** — test drains `params.fromToken` leftover; report drains `decoded.targetZRC20` after a swap to a different `toToken` |
| H-3 empty `swapData` still pays `targetZRC20` | `onCall` | `accounting_conservation` | C-D06 | **false** — test is wrong-`fromToken` leftover, not empty-`swapData` skip |
| H-5 non-EVM `claimRefund` | `claimRefund` | `access_control` | C-D09 | **true** (`test_ClaimRefundNonEvmWalletAnyoneCanTake`) |
| M-1 extra gateway allowance + public `withdraw` | `withdraw` | `access_control` | C-D08 | **true** (`test_NativeWithdrawIsPublicDrain`) — public drain; extra `gasFee` allowance from a prior hop was not separately shown |
| M-3 `onCall` fee not subtracted before swap | `onCall` | `fee_conservation` | C-D07 | **true** (`test_NativeOnCallFeeNotSubtractedFromSwapAmount`) |
| M-10 BTC receiver `bytes20` in revert options | `withdraw` | `cross_function_state` | C-D11 | **false** for CrossChain-internal `withdraw`; test is Native **public** `withdraw` truncation. Same encoding helper. Counted as function+class match, not as a dest-chain PoC of `_handleBitcoinWithdraw` |

## False positives (3)

| Candidate | Pair | Why FP |
|---|---|---|
| C-D01 | `depositAndCall` × `accounting_conservation` | GatewaySend leftover mixSwap. No published H/M titles that mutator with this class (H-4 is `withdrawToNativeChain`). |
| C-D02 | `depositAndCall` × `fee_conservation` | Stray `msg.value` on ERC-20 mixSwap. Not in the 17. |
| C-D03 | `depositAndCall` × `accounting_conservation` | ETH no-swap uses `msg.value` not `amount`. Published analog is H-2 on `withdrawToNativeChain`. |

C-D04/C-D05/C-D06 share `onCall` × `accounting_conservation` (not FP). C-D10 (`withdrawToNativeChain` × `overflow_freeze`) is **not counted as a match**: the passing `expectRevert` was not shown to be the ETH-sentinel fee/`approve` (empty `swapData` skips mixSwap; dummy Uniswap path reverts). Treating it as a match would inflate freeze recall. It is also not counted as FP against M-2/M-5 because the **intended** class was freeze on that mutator; it is recorded as **unscored / weak execution**.

## Misses (11) and the generic step that would have caught them

### H-2 — ETH sentinel `amount` without `msg.value` drains other ZRC-20 (`withdrawToNativeChain` × `accounting_conservation`)

Review noted the sentinel skip of `transferFrom` but tested it as a fee revert, not as “`amount` is still the mixSwap approve budget against leftover ZRC-20.”

**Generic step:** for every native-asset placeholder, bind **three** quantities: `msg.value`, the named `amount`, and the router `fromTokenAmount`, then ask whether `amount` can approve a **different** token the contract already holds.

### H-4 — `withdrawToNativeChain` leftover `params.fromToken` (`withdrawToNativeChain` × `accounting_conservation`)

`_doMixSwap` leftover was tested on `onCall` and `depositAndCall`, not on this mutator. Rubric requires the **same function**.

**Generic step:** cartesian: **each** public mutator that calls an unbound helper gets its **own** candidate, not one representative hop.

### H-3 empty `swapData` (matched function+class, not executed)

REVIEW saw ZEVM `_doMixSwap` return `amount` on empty data. No test with `targetZRC20 != zrc20` and empty `swapData`.

**Generic step:** empty-payload × “output token ≠ credited token” is a required edge, not a subcase of leftover `fromToken`.

### M-2 — `approve` on the ETH placeholder in `_doMixSwap` (`withdrawToNativeChain` freeze)

Would have been caught by calling mixSwap with **non-empty** `swapData` and `fromToken = 0xEeee…`.

**Generic step:** do not use empty `swapData` when the hypothesis is “approve(fromToken)”; force the approve branch.

### M-4 — `AccountEncoder.decompressAccounts` `isWritable` loads 32 bytes after a 1-byte step

REVIEW called the assembly “messy” and stopped.

**Generic step:** for packed bool/flag fields, compute **byte stride vs mload width**; a 1-byte store with a 32-byte load is a distinguishing test, not a style note.

### M-5 — `mixSwap{value: msg.value}` after native fee

Same mutator as H-2/M-2/M-6; fee vs value split was not isolated.

**Generic step:** after a fee debit from `msg.value`, assert the **outer** `{value: …}` equals the **post-fee** remainder, not the original `msg.value`.

### M-6 — native fee `safeTransfer` to `0xEeee…` succeeds as a no-op (`fee_conservation`)

C-D10 assumed revert. Empty-account `call` returns success with empty data; TransferHelper treats that as OK. Users skip the fee.

**Generic step:** classify `token.call` to a **non-contract** as fail-open vs fail-closed; `expectRevert` is the wrong distinguisher when success is empty.

### M-7 — `onRevert` overwrites `refundInfos[externalId]` (`onRevert` × `cross_function_state`)

REVIEW wrote the overwrite note; no test.

**Generic step:** every `mapping(id => receipt)` write without “slot empty” is a candidate: second writer, same id, different token/amount/wallet.

### M-8 — `_existsPairPool` uses `balanceOf` not `getReserves` / code size (`oracle_price`)

Noted; skipped because Uniswap fork RPC 429’d.

**Generic step:** dust-donate both tokens to the CREATE2 pair address and show `getPathForTokens` flips to a 2-hop that is not a pair.

### M-9 — `GatewaySend.onRevert` `safeTransfer` of ETH sentinel (`onRevert` freeze)

Same TransferHelper-on-sentinel family as M-6, different mutator.

**Generic step:** refund/claim paths must branch native vs ERC-20 the same way deposits do; test `context.asset == ETH_PLACEHOLDER`.

### M-11 — `require(IERC20.transferFrom(...))` vs void-returning tokens (`depositAndCall` freeze)

Not in the family checklist as “return-data empty means false.”

**Generic step:** every `require(token.transferFrom)` is a token-compatibility freeze; use a void-return token mock.

### M-12 — Uniswap `getAmountsIn` spot price in `_swapAndSendERC20Tokens` (`oracle_price`)

Noted thin-pool / leftover gas; no sandwich test.

**Generic step:** gas-buy helper that reads spot reserves is a sandwich family even when the main swap is DODO.

## What depth changed

- Shallow Phase 3: leftover-router family only as five unexecuted rows; **0/17**.
- Depth: mapped every mutator, wrote 11 executed rows, **6/17** by rubric, **3** with a same-root-cause passing test.
- Remaining miss mass is (1) **same helper, wrong mutator name** (H-2/H-4 vs `onCall`), (2) **encoding/assembly** (M-4, M-10 execution gap), (3) **fail-open `call` to EOA** (M-6/M-9), (4) **receipt overwrite** (M-7), (5) **spot AMM gas buy** (M-8/M-12), (6) **ERC-20 return data** (M-11).
- Depth did **not** recover a majority of the catalog in 15 minutes. It moved DODO from 0 to 6 matches and from 0 to 3 executed same-cause confirms. That is a real improvement and still too shallow to claim the contest is “covered.”

## Tooling notes

Forge build of the pin succeeded after OZ 5.3 pin. Contest `BaseTest` needs a Zeta Uniswap fork; depth tests used a local fixture so they still execute **in-scope bytecode** of the three gateways on that commit.
