# Non-standard token return values

Family: `token-return-data`

`require(token.transferFrom(...))` and `require(token.transfer(...))` treat
empty return data as `false`. Tokens that return void then revert after a
successful move. Safe wrappers that accept empty data are the opposite
risk: they accept fail-open calls (see `fail-open-empty-code`).

Probe:

- a mock whose `transfer`/`transferFrom` returns no data
- a mock that returns `false`
- a mock that returns empty success via `call` to a non-contract
