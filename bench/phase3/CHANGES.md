# Phase 3 methodology changes (generic)

Tune-test recall was 0/72. Misses were reasoning gaps, not missing
`scan_root` rows. Changes below name no contest, pin, or finding id.

## Gaps

1. Router/gateway leftover inventory: credited token and amount must equal
   the router `fromToken` / `fromTokenAmount`. Approve(amount) vs swap(params)
   divergence drains prior balances.
2. Satellite modules that write hub/graph state while the hub is paused.
3. ERC-721: `onERC721Received` must **equal** the selector; approvals must
   clear on transfer.
4. Selector-suffixed wrappers (`fooAABBCCDD`): review the unsuffixed verb
   (`foo`) and the implementation body, not only the Solidity stub.
5. EIP-712 typehashes, packed cross-chain fields, and ID-as-identity
   (re-org / reused ids) were outside the six vault families.
6. Share conversion that does `± 1` or empty-pool division, including
   wrapper tokens, not only the main vault.
7. Oracle: sequencer uptime and insufficient round history, not only
   heartbeat vs `latestRoundData`.
8. Mechanism labels: inverted callbacks are access-control; “does not work
   as intended” is not a license to skip the selector check.

## Edits

- `SYSTEM_PROMPT.md` — extra required hunts (leftover inventory, satellite
  pause, ERC-721 callback/approval, selector suffixes, typed hashes, empty
  pool ±1, sequencer/round history).
- `data/intel-patterns/techniques.md` — matching bullets.
- `data/intel-patterns/patterns/leftover-router-inventory.md` — new card.
- `tools/mechanisms.py` — drainage/leftover → `accounting_conservation`;
  inverted selector / leftover approval → `access_control`.

Keep only if leakage tests still pass. No contest names in harness files.
