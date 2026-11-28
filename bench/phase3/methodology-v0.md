# Methodology snapshot (pre-improvement)

Copied from the harness at the start of Phase 3 so two final-test contests
can be reviewed with the **unimproved** checklists after tune-test scoring.

## Four gates

- **G1** — named, falsifiable hypothesis with a mutator and a value sink.
- **G2** — mapped to in-scope functions; “wrong protocol” kills require a
  mapped surface.
- **G3** — distinguishing executed test (not happy-path, not code-fact).
- **G4** — disprove first; overflow/revert that freezes a value flow is
  impact, not unreachable; family kills are per variant.

## Required hunter families

1. Refundable receipts or fees counted in share price.
2. Share-supply overflow / virtual-offset freeze.
3. High-water-mark and recapitalization accounting.
4. Delayed-order optionality after the price print.
5. Oracle staleness, calendar, or watermark.
6. False degraded / emergency-mode trigger.

## Cartesian

Every public/external mutator × value-bearing state var needs a hypothesis.
Delay-bound vars are injected. ABI entrypoints outrank internals.

## Review loop used on tune-test

Phase 0 scope → Phase 1 docs (no impl) → Phase 2 flows/invariants → Phase 3
divergences → Phase 4 family battery + trust/state/dimensional lenses →
Phase 5 distinguishing test if the contest repo compiles → write candidates
before any published report.
