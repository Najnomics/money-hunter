# One row per public mutator, even shared helpers

Family: `per-entrypoint-helper`

An internal helper that does not bind credited token/amount, encode a
receiver, or take a fee is not “covered” because one ABI entrypoint was
tested. Every public/external mutator that calls it is a separate surface.
Scoring matches the **named mutator**, not the helper.

Probe:

- list callers of the helper
- emit a hypothesis (and, if plausible, a test) per caller
- do not reuse a callback-path test as coverage of a user-facing withdraw
  path, or the reverse
