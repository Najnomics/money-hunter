# Finding-level recall rubric

Headline metric is **finding-level recall**, not surface/queue overlap.

A published High or Medium finding is **matched** only when a written
harness candidate satisfies **both** clauses. Otherwise it is **missed**.

## Same function

The candidate names a mutator that the finding names.

Accepted evidence, in order:

1. A backticked identifier in the finding title (`foo`, `Contract.foo`, `Contract::foo`).
2. A `foo(` token in the title.
3. If the title names no mutator, a backticked mutator or `foo(` token in the first 4,000 characters of the finding body that exists on the scanned ABI.
4. If still unnamed, a whole-word ABI mutator token of length ≥ 4 in the title (`withdraw`, not `executeWithdraw`).

The identifier must equal the candidate `function` after case fold. Prefixes
such as `execute` + `Foo` do not match `Foo`. `test_*` names never count.

## Same mechanism

The candidate’s template/family maps to a mechanism class, and the finding
text supports that **same** class.

Classes (protocol-agnostic):

| Class | Finding text must support |
|---|---|
| `accounting_conservation` | NAV/share price/receipt/rebate/conservation/double-count |
| `rounding` | round, truncation, precision, dust, barrier skip |
| `access_control` | missing modifier, unprivileged call, ownership, signature forge |
| `reentrancy_ordering` | reenter, callback, ordering, race, frontrun, sandwich |
| `oracle_price` | stale, heartbeat, sequencer, uptime, wrong feed, price manipulation |
| `liquidation` | liquidator profit/incentive, partial liq, bad debt, bonus |
| `delayed_optionality` | queued/commit/auction window, claim overlap, cancel after print |
| `fee_conservation` | protocol/DAO/swap/fragmentation fee skipped or doubled |
| `overflow_freeze` | overflow, DoS freeze, unbounded loop brick |
| `config_admin` | unset config, wrong deployment, admin cannot call |
| `cross_function_state` | leftover flag, multicall, state from another entrypoint |

A family hit without a matching class is not a match. A class hit on the
wrong function is not a match.

## Executed confirmation (separate column)

`executed_confirmed` is true only when a test **against the contest pre-audit
commit** demonstrates the candidate (pin PASS is not enough; the run must be
on that repo, no mocks). Toy `harness/g3` fixtures do **not** confirm a
contest finding.

If the harness cannot compile a distinguishing test for that repo, record
`executed_confirmed=false`. Do not invent PoCs.

## False positives

A candidate is a **false positive** when its `(function, mechanism)` pair does
not match any published High/Medium finding under this rubric. Queue rows
that only restate `mint`×`totalSupply` with no mechanism class still count.

## Honesty

- Do not read held-out finding bodies until `bench/RESULTS.md`.
- Do not special-case a contest name, ABI, or finding id in `tools/` or prompts.
- Surface/queue recall may be logged as a diagnostic, never as the headline.
