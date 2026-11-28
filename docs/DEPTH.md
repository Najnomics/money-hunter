# Default review workflow (one target per run)

This is the default campaign shape. Shallow ABI dumps and family-keyword
sweeps are not a review. One target per run; do not batch contests.

The CLI (`./bin/money-hunter --workflow`) prints this file. Agents follow
`SYSTEM_PROMPT.md`, which points here.

## Order

1. **Ground the pin.** Clone the in-scope commit only. Confirm sources exist
   and the profile sandbox builds (forge, cargo, go test, …). Install the
   toolchain if missing. Do **not** open published finding catalogs yet.
2. **MAP.** Write a system map before hunting: every in-scope module, every
   public/external mutator, state variables, roles, value flows, and
   falsifiable invariants.
3. **Per-mutator table.** Review **every** public/external mutator as its
   **own row**, including entrypoints that only call a shared helper. A
   finding on helper `H` via mutator `A` does not cover mutator `B` that
   also calls `H`. Rubric match is the named mutator, not the helper.
4. **Checklist pass** on each row: accounting and rounding direction,
   share/price math, cross-function state, ordering, reentrancy, access
   control, oracle/price, fee logic, edge values (0, 1, max, empty pool /
   empty payload), plus the generic families in `SYSTEM_PROMPT.md` and
   `data/intel-patterns/`.
5. **Execute.** For each plausible issue, write and **run** a distinguishing
   regression on that pin. Only candidates with a passing demonstrating
   test are confirmed. Happy-path round-trips and source reads are not
   evidence.
6. **Commit candidates** (map, review table, tests, candidate list) **before**
   fetching any external finding body, answer key, or judging README.
7. **Then** score, if a catalog exists, with `bench/RUBRIC.md`. Honesty over
   score. Do not hardcode findings into tools or prompts.

## Shared helpers

When several ABI entrypoints call one internal swap, settle, convert, or
encode helper, emit **one hypothesis per public mutator**. Binding a credit
on the inbound callback does not bind the user-facing withdraw path, and
the reverse is also false.

## Native-asset and packed-data extras

See intel cards:

- `native-value-binding` — attach-value, named amount, and router amount
- `fail-open-empty-code` — low-level call to an address with no code
- `packed-stride-width` — write stride versus read width
- `mapping-slot-empty` — write keyed receipts only into empty slots
- `token-return-data` — non-standard token return values
- `spot-reserve-sandwich` — spot reserve reads are sandwichable
