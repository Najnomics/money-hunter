# Packed-data stride versus read width

Family: `packed-stride-width`

Packed encodings that store a flag or short integer in N bytes but load M
bytes (or the reverse) corrupt neighboring fields. Classic shape: a 1-byte
boolean packed after a 32-byte key, then `mload` of 32 bytes for the
boolean, or a 20-byte identity taken as a prefix of a longer chain address.

Also: write stride of 1 with a 32-byte read; `bytes20(longer)` truncation
that later length-checks treat as a 20-byte wallet.

Probe:

- pack a known bit pattern, decode, compare field-by-field
- a longer-than-20-byte identity passed through a 20-byte cast
- `isWritable` / flag bytes that are always true or always the next key’s
  prefix
