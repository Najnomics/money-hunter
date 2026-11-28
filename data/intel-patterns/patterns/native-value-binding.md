# Native-asset value binding

Family: `native-value-binding`

On paths that accept a native-asset placeholder (sentinel address, wrapped
native, or chain coin), three quantities must be bound to each other:

1. attached call value
2. the named amount argument
3. the amount the router or next hop is told to spend

If the placeholder skips `transferFrom`, the named amount must not become
an approve budget against a **different** token the contract already holds.
If a fee is taken from attached value, the outer `{value: …}` forwarded to
the next hop must be the **post-fee** remainder, not the original attached
value. Extra attached value on an ERC-20 hop must not be consumed by the
router.

Probe:

- named amount with zero attached value on a native placeholder
- attached value greater than named amount
- fee debit from attached value, then a hop that still forwards the original
  attached value
- ERC-20 hop with stray attached value
