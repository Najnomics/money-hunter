# Working template — the 8-method structural audit (apply strictly)

Every family in this campaign is audited with the same procedure. The structure is written down
BEFORE the code is read. No lead dies by argument: every lead is executed on a local fork with a
control, and the difference is stated as a number.

## The eight methods

| Method | What it does |
|---|---|
| Follow the value | trace every unit of value from where it enters to where it can leave |
| Find the twin | for every check, find the paired operation and ask whether the clamp is on both sides |
| Ask who controls it | for every input, call and transition, who can move it, which way, at what cost |
| Run it twice, in both orders, across the boundary | identity of settlement calls, order of operations, regime boundaries |
| Push to the edge | zero atoms, 2^256, division by state near zero, shared thresholds |
| Re-test the fixes | every "fixed" in prior audits, in every branch and every sibling |
| Measure reality | oracle schedule and lag, keeper latency against user-settable bounds |
| Break the promises | the starting point: quote a guarantee, then violate it with another method |

"Break the promises" is almost never the lead method but almost always the starting point.

## The practices (verbatim)

Write the promise list before you read the code.
Extract every "must, never, always, prevents, guarantees" sentence from the docs, natspec and comments.
For each one, write the mechanism meant to keep it.
Read the code asking what path the author did not think of.
Read the previous audit reports first and re-test every "fixed".
For each fix, ask whether it is applied in every branch (live and frozen, single and batch) and in every sibling contract.
A new consequence of a known issue is usually still in scope.
Keep a bucket table and keep it honest.
List every place value can sit.
For each one record what backs it, whether a later action can reverse it, whether it is net of what it paid out, and where a residual exits.
Run a hedged round trip (equal long and short): no bucket may grow.
A receivable may set a price; it must never fund a transfer.
For every check, find its twin.
The pairs: open/close, deposit/withdraw, commit/execute, live/frozen, router/engine, single/batch.
Is the clamp on one side also on the other?
Do both computations read the same snapshot of state?
Take every quantity to its edges.
Every == 0 test: what passes at one atom?
Every supply addition: what happens near 2²⁵⁶?
Every division by state: what happens as it nears zero from above, and who controls it?
Every pair of checks sharing a threshold: is there a buffer between "allowed" and "punished"?
Ask who controls every input, call and transition.
For each check, who can move each input, in which direction, at what cost?
Call every entry point as each role, including the account itself and a second account of the same person.
For every owner-only instant action, ask what it does to a pending order.
Plant one share in every queue and see who gets blocked.
Run it twice, in both orders, across the boundary.
Call every settlement function twice with no change; expect the identity.
Find every value that changes with time instead of a transaction.
Commit on one side of each regime boundary and execute on the other.
Measure the real system before you believe the model.
Read the oracle's published schedule; measure its lag.
Measure the keeper's real latency against every user-settable time bound.
Always run a control and state the difference as a number.

Why the structure comes first: "A review that starts from keywords and ranked lists of functions will
not produce these hypotheses. Each finding starts from a structure: a promise, a bucket, a pair of
twins, an edge, a caller. That structure has to be written down before the code is read."

## The seven-step workflow (built from the practices) — do them in this order

1. **Pin.** List the deployed contracts of the family with proxy and implementation addresses
   (`reference/deployed-contracts-v4.1.0.txt`). Find the source commit that matches the deployed
   bytecode (deploy artifacts in the repo that name the addresses, release tags, audit commit
   hashes in `reference/docs-audits-index.txt`). Verify the match: build the source at that commit and
   compare the runtime-bytecode keccak of the implementation; if an exact build is impossible, compare
   the full selector set. Record which level was reached. Test the deployed bytecode, not repo HEAD.
2. **Promises first.** From docs.lido.fi, READMEs, natspec of the interfaces, and the summaries of the
   previous audits, write the promise list: every must / never / always / prevents / guarantees
   sentence, each with the mechanism meant to keep it. Save the file before opening any function body.
3. **Prior audits.** Pull every previous audit PDF for the family
   (`https://raw.githubusercontent.com/lidofinance/audits/main/<area>/<file>.pdf`, `pdftotext -layout`).
   Make a table of every finding and its status. Every Resolved fix is a lead to re-test (is it applied
   in every branch and every sibling?). Every Acknowledged / Accepted risk is a lead for a NEW
   consequence.
4. **Structure.** After steps 1–3 are saved, read the code and write the bucket table, the twin
   matrix, the edge list and the who-controls table (formats below). Each row that is not obviously
   closed by inspection becomes a lead with an ID.
5. **Execute.** Every lead gets a fork test. Record the hypothesis, the test, the observed number, a
   control (the same measurement without the attack step) and the difference as a number. Verdict
   per lead: KILLED (attack yields ≤ 0 or the gate fails closed), REAL (state impact class and why),
   or UNTESTABLE (state exactly what is missing; never argue it away).
6. **Measure reality.** For every time bound a user or keeper can be measured against, read the live
   value on the fork and, where public data allows, the real latency (oracle cadence, last report
   timestamps, keeper activity).
7. **Report.** Write `METHOD.md` for the family with all of the above and an honest result line.

## Deliverable per family

```
findings/lido-full/<family>/PIN.md      contracts, addresses, source commit, bytecode-match level, fork block
findings/lido-full/<family>/METHOD.md   §1 promise list · §2 bucket table · §3 twin matrix · §4 edge list
                                        §5 who-controls table · §6 prior-audit table · §7 leads register
                                        §8 measure-reality notes · §9 harness errors · Result line
findings/lido-full/<family>/tests/      the fork tests, preserved
findings/lido-full/<family>/RUN.txt     the run log of the passing/expected-failing tests
```

Leads register columns: `ID · method · promise/bucket/twin/edge it comes from · hypothesis · test ·
observed (number) · control (number) · difference · verdict`.

## Rules for the execution

- **Local forks only.** No transaction is ever sent to mainnet or a public testnet. RPC use is
  read-only. No automated traffic against any web property.
- **Transactions only.** No `vm.store`, no `etch`, no balance override on a protocol contract. Giving
  an attacker actor tokens (deal / wrap) models owning them and is allowed. Pranking a role holder is
  allowed only to model a documented governance act, must be labelled as such, and must never be the
  exploit.
- **Never submit. Never print secrets.** No private keys, API keys or mnemonic in any output or file.
  Neutral wording.
- **No skills.** No agent skills, no pipeline. This template only.
- **Honest zeros.** A family with no Critical/High is reported as such. Do not inflate griefing.
  Impact classes and out-of-scope rules are in [SCOPE.md](SCOPE.md).
- **Harness errors are recorded**, never deleted: every false reading and its correction goes in §9.
- **Funds at risk.** For every surviving lead: what is exposed (use live TVL from the fork), for how
  long, and the reward window (1 h if pausable; 5 d Critical / 9 d otherwise if upgrade-only).

## Toolchain notes (learned on the previous campaign)

- Foundry is at `~/.foundry/bin` — `export PATH="$HOME/.foundry/bin:$PATH"` in every shell command.
- Fork source with archive state: `anvil --fork-url https://gateway.tenderly.co/public/mainnet --port <PORT> --silent`
  (run with `nohup … &`). `https://ethereum-rpc.publicnode.com` serves only ~128 blocks of archive and
  fails later reads. Use the port assigned to you; stop only your own node:
  `pkill -f "anvil.*--port <PORT>"`.
- Run fork tests with `forge test --fork-url http://127.0.0.1:<PORT> --isolate` so every top-level call
  is its own transaction (real transient-storage semantics). The repo default `isolate = false` merges a
  whole test into one transaction and produced false readings before.
- Under `--isolate`, `vm.prank` is consumed by the next call including argument evaluation — read
  balances before pranking.
- OpenZeppelin `DEFAULT_ADMIN_ROLE` is `0x00…00`, not `keccak256("DEFAULT_ADMIN_ROLE")`.
- `cast keccak` must read the code from stdin (`cast code $a | cast keccak`); hashing a file path
  hashes the path string.
- Test frame limits: reset the free-memory pointer per loop step in long in-loop campaigns; a test
  faucet must add to balances (`deal` sets them).
- A harness project that only needs `forge-std` and OpenZeppelin can copy `lib/forge-std` and
  `lib/openzeppelin-contracts` from `~/money-hunter/targets/lido-lend/lend-markets/lib/` instead of
  installing from the network.
