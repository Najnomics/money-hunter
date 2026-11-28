# Check slot-empty before writing mappings keyed by external ids

Family: `mapping-slot-empty`

Receipts, refunds, orders, or fills stored as `mapping(bytes32 => Record)`
keyed by a user- or message-supplied id must refuse a second write if the
slot is occupied. Blind overwrite lets a later callback replace token,
amount, or beneficiary and steal the first user’s in-flight balance, or
brick their claim.

Probe:

- write record A for id X
- write record B for the same id from a second path (revert, abort, replay)
- claim: beneficiary and amount must still be A, or the second write must
  revert
