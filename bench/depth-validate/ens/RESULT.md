# Depth-validate result — 2023-10-ens (final-test)

Candidates committed in `a902979` **before** this fetch. Scoring: `bench/RUBRIC.md`.
Published: C4 report, **0 High + 1 Medium = 1** (same `n` as Phase 3).

Pin tests on `ae8aea85f1b0f4965d62037946407499144184a3` (`/tmp/ens-forge`,
solc 0.8.7, OZ 4.3.1). Five tests passed; two are distinguishing candidates
and three are controls.

## Phase 3 vs depth

| | Matched / n | Recall | FP | Executed-confirmed |
|---|---:|---:|---:|---:|
| Phase 3 improved | 0 / 1 | 0.000 | 4 | 0 |
| Depth-validate | **0 / 1** | **0.000** | **2** | **0** |

Packed-stride 1155 vs uint160 CREATE2 is a real, executed bug on the pin.
It is **not** the published Medium. The catalog issue is unchecked
`transferFrom` that returns `false` (free 1155 mint, then drain proxies).

## Matches

None.

## False positives (2)

| Candidate | Pair | Why FP |
|---|---|---|
| C-E01 | `delegateMulti` × `accounting_conservation` | Two 1155 ids share one proxy (`address(uint160)` vs full id). M-01 is **false-returning** `transferFrom` on a non-reverting `ERC20Votes`, not packed stride. Same mutator, different family (Thorchain-style: class collision is not a match). |
| C-E02 | `delegateMulti` × `overflow_freeze` | High-bit id hits `assert` in `_processDelegation` because `getBalanceForDelegate` reads the truncated 1155 id. Catalog lists that `assert` as **L-01** (no info on throw), not a Medium. |

## Misses (1)

- **M-01** `delegateMulti` × `accounting_conservation` (token-return-data):
  a mock `ERC20Votes` whose `transferFrom` returns `false` lets the caller
  mint arbitrary 1155, then `_reimburse` drains every proxy that approved
  the factory. Title has no ABI mutator; the first 4,000 characters name
  `transferFrom` on the **token**, not `delegateMulti`. Later PoC steps
  call `delegateMulti()`. Depth never instantiated a false-returning
  votes token.

**Generic step (already in intel, not retuned here):** for every
`transfer`/`transferFrom` that is not wrapped in `require` / `SafeERC20`,
run one test where the token returns `false` instead of reverting.

Controls (`setUri` owner-only, amounts-length require, clean uint160
round-trip) are not candidates.
