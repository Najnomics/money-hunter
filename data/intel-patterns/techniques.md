# Techniques

- refundable-receipt-in-nav: Share price / NAV / exchange rate must exclude cash or credit a later action can reclaim (pending yield, rebates, refundable fees, temporary receipts).
- share-supply-overflow: Mint, fee-share, or virtual-offset arithmetic near integer max must not freeze convertToShares / convertToAssets / epoch settlement.
- hwm-recap-accounting: Repeated recapitalization, high-water-mark resets, wiped-tranche bootstrap mints, and unassigned residual buckets must not pay the wrong cohort.
- delayed-order-optionality: After a price/mark/fill is public, add-margin, withdraw, liquidation, recap, or window extension must not turn a committed order into a free option.
- oracle-staleness-calendar-watermark: Feed rotation, holiday/weekend overrides, and batch caches must still gate on the oldest component time and the calendar, not the newest tick.
- false-emergency-mode: Degraded/emergency/pause latches must track cash solvency, not hedged pairs or marked-to-market gains counted as backing.
- leftover-router-inventory: Credited deposit token/amount must equal the router fromToken/fromTokenAmount; leftover balances are attacker inventory.
- satellite-pause-bypass: Helpers that mutate hub/vault/graph state must honor hub pause.
- callback-selector-approval: ERC-721 onERC721Received must equal the selector; approvals clear on transfer.
- selector-suffix-wrapper: Hunt the unsuffixed verb behind fooAABBCCDD stubs and proxy implementations.
- typed-hash-packed-id: EIP-712 typehashes, packed message fields, and reused numeric ids.
- empty-pool-share-plusminus: ±1 share conversion and first-depositor inflation on wrappers.
- oracle-round-sequencer: Sequencer uptime and sufficient round history, not only heartbeat.
