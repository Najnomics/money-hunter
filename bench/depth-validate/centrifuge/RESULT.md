# Depth-validate result — 2023-09-centrifuge (final-test)

Candidates committed in `e8fae9e` **before** this fetch. Scoring uses
`bench/RUBRIC.md` (same function name **and** same mechanism class). Honesty
over headline score.

Published catalog: C4 report, **8 Medium, 0 High** (`n = 8`, same as Phase 3).

Default workflow: MAP → per-mutator table (including shared-helper callers) →
executed forge tests on pin `0048f73a05618588026e799a310c32b14cfafaac` →
candidates → then catalog.

Wall clock: clone/build already on disk from this run; map/review/test/score
continued in this session with on the order of **~80–110 tool calls** for the
Centrifuge half (build, map, review, test compile/fix, fetch, score). Phase 3
Centrifuge had **no** executed tests.

## Phase 3 vs depth (this contest)

| | Matched / n | Recall | FP candidates | Executed-confirmed (matched findings whose test is the same root cause) |
|---|---:|---:|---:|---:|
| Phase 3 (improved methodology) | 1 / 8 | 0.125 | 5 | 0 |
| Depth-validate (default workflow) | **1 / 8** | **0.125** | **7** | **1** |

Recall is unchanged. Executed-confirmed moved **0 → 1** (M-04). FP rose because
every plausible mutator row that passed a test was committed (mint, pause,
permit twins, leftover `handleTransfer`, public `collectDeposit`) instead of
keeping a short unexecuted queue.

Phase 3 match was already M-04 via `deposit` / `access_control` with no test.

## Matches (1)

| Finding | Function (rubric) | Class | Candidate | Executed-confirmed |
|---|---|---|---|---|
| M-04 stranger can `deposit` for another user (1-wei leftover DoS) | `deposit` | `access_control` | C-C01 | **true** (`test_StrangerDepositCollectsInvestorSharesToInvestor`) — unprivileged collect of `receiver`’s orderbook. The 1-wei remainder-DoS is the published impact; the missing `withApproval` is the mechanism. |

## False positives (7)

| Candidate | Pair | Why FP |
|---|---|---|
| C-C02 | `mint` × `access_control` | M-04’s **title** names `deposit`. Rubric does not let a `mint` row ride the same finding even though the body also shows `mint`. |
| C-C03 | `deposit` × `cross_function_state` | No published H/M that pause bypasses LP `deposit`. |
| C-C04 | `convertToShares` × `oracle_price` | Same Phase 3 miss/FP: converters have no staleness gate; not in the 8. |
| C-C05 | `requestDepositWithPermit` × `access_control` | M-02 is `requestRedeemWithPermit` × front-run/cross-pool (`reentrancy_ordering`). Wrong function. |
| C-C06 | `requestRedeemWithPermit` × `access_control` | Same function as M-02, **wrong class**: published issue is permit reuse on a **different** LP (ordering/race), not missing `withApproval` on the intended pool. Test is same-pool lock. |
| C-C07 | `handleTransfer` × `accounting_conservation` | Leftover escrow pull via trusted router. Not in the 8. |
| C-C08 | `collectDeposit` × `access_control` | Public collect ping. Not in the 8. |

C-C01 is the M-04 match (not FP).

## Misses (7) and the generic step that would have caught them

### M-01 — Axelar `execute` requires `msg.sender == axelarGateway` (`execute` × `config_admin`)

REVIEW noted Axelar origin checks as N if the router is honest. Did not test
whether the **official** gateway ever calls `execute` (integration vs in-repo
mock).

**Generic step:** for each adapter that binds `msg.sender` to an external
gateway, compare that requirement to the **external** gateway’s call graph, not
only to in-repo mocks.

### M-02 — permit valid on any vault sharing the token (`requestRedeemWithPermit` × `reentrancy_ordering`)

Permit rows checked “stranger can submit the signature,” not “signature is
unbound to **this** entrypoint when several vaults share one token.”

**Generic step:** when permit/`DOMAIN_SEPARATOR` is on a **shared** token, cartesian
every public wrapper × every other wrapper that spends the same allowance.

### M-03 — cached `DOMAIN_SEPARATOR` vs token `name` (`permit` × `config_admin`)

No row for “separator hashed at construct with empty `name`, then `file`.”

**Generic step:** if `name`/`version` are mutable after deployment, recompute
whether EIP-712 caches were bound too early.

### M-05 — `deposit` average-price rounding starves later claimers (`deposit` × `rounding`)

`deposit` was scored as access_control only. Shared helper `_deposit` also
needs a **rounding** row when `maxDeposit`/`maxMint` come from **several**
epochs.

**Generic step:** for each collect/claim mutator, execute partial claims after
**two** price prints, not one.

### M-06 — DelayedAdmin missing `removePauser` (`removePauser` × `config_admin`)

Admin docs vs ABI: did not check that the documented recovery call exists on
the delayed admin.

**Generic step:** for each documented emergency action, confirm the **named**
admin contract exposes that mutator (missing function is a finding).

### M-07 — withdraw share amount rounded down (`processWithdraw` / `withdraw` × `rounding`)

Rounding direction on 4626 withdraw was marked OOS (README dust) and not
tested. Published finding is specifically round-down vs round-up on withdraw.

**Generic step:** 4626 claim paths: round **in favor of the vault** on withdraw
preview/process even when the README waves dust.

### M-08 — restriction checks destination only (`detectTransferRestriction` × `access_control`)

MAP noted destination-only membership as product. Published finding is
sender-not-checked (blacklist bypass via transfer to a member).

**Generic step:** for allow/deny lists, test **both** `from` and `to` after
membership expires, not only inbound membership.

## Generic workflow changes (already default; this run used them)

From `docs/DEPTH.md` / `SYSTEM_PROMPT.md` (no contest identifiers):

1. One target per run.
2. MAP before hunt (contracts, every public/external mutator, roles, value flows, invariants).
3. Per-function table: **every** public mutator is its own row, including callers of a shared helper.
4. Executed distinguishing test per plausible candidate on the pin.
5. Candidates committed **before** any published catalog.
6. Checklist extras: bind `msg.value`/amount params on native-token paths; low-level call to an address with no code is fail-open; packed-data stride vs read width; check slot-empty before writing mappings keyed by external ids; non-standard `transferFrom` return values; spot-reserve reads are sandwichable.
