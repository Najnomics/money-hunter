# Step 1 — pre-audit clone

Contest: `2023-10-ens` (final-test).
Repo: `https://github.com/code-423n4/2023-10-ens`
Pin: `ae8aea85f1b0f4965d62037946407499144184a3`.
Clone: `/tmp/ens-contest`. Findings not fetched.

Scope: `contracts/ERC20MultiDelegate.sol` only (plus inner `ERC20ProxyDelegator`).
OOS: ENSToken, MerkleProof, rest of governance.

Foundry tests compile the in-scope file against OpenZeppelin 4.x (`npm install`).
