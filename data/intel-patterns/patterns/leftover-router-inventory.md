# Leftover inventory on routers and gateways

Family: `leftover-router-inventory`

Cross-chain senders, DEX aggregators, and vault routers often pull token A
then call a mix-swap with attacker-chosen `fromToken` / `fromTokenAmount`.
If those fields are not bound to the credited asset and amount, the router
spends leftover inventory from a previous user. An `approve(creditedAmount)`
followed by `swap(params.fromTokenAmount)` is the same bug when the numbers
differ.

Probe:

- credited token ≠ router `fromToken`
- credited amount ≠ `fromTokenAmount`
- ETH `msg.value` forwarded on an ERC-20 swap
- withdraw/claim refunds that do not check the original depositor
- empty payload that skips the swap still paying a **different** output
  token from inventory
- each public mutator that calls the unbound helper, not one representative hop
