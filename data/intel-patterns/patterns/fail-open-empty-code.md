# Low-level call to an address with no code is fail-open

Family: `fail-open-empty-code`

`addr.call(payload)` (and helpers that wrap it) return `success = true` with
empty return data when `addr` has no code. A require of the form
`success && (data.length == 0 || abi.decode(data, (bool)))` then **passes**.
That is fail-open, not a revert.

Typical harm: fee or refund “transfers” to a sentinel/placeholder address
are treated as successful no-ops, so the hop continues and the fee is
skipped, or the opposite — a later step reverts and the analyst mislabels
the root cause as freeze.

Probe:

- call a helper that `call`s a known non-contract sentinel
- assert the call **succeeds** and the intended transfer did not happen
- do not use `expectRevert` as the only distinguisher
