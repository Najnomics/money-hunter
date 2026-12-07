# Method — WstETHReferralStaker (staker family)

One contract, 1,269 bytes, no owner, no upgrade, no storage besides two immutables and one allowance.
Pin: [PIN.md](PIN.md). Tests: [tests/Staker.t.sol](tests/Staker.t.sol), run log [RUN.txt](RUN.txt).
Fork block 26571064. Rules kept: transactions only, no storage writes, no etches, no balance overrides on protocol
contracts; role pranks used only to model the documented daily oracle report (test S11) and labelled there.

## §1 Promise list (written from the docs page and the natspec before the tests)

| # | Promise (source) | Mechanism meant to keep it |
|---|---|---|
| P1 | "stake ETH into the Lido protocol with referral address, then automatically wrap the received stETH into wstETH and transfer it back to the user in a single transaction" (docs) | `stakeETH`: `submit{value: msg.value}(_referral)` → `wrap(stethAmount)` → `wstETH.transfer(msg.sender, wstETHAmount)` |
| P2 | Returns "amount of wstETH user receives after wrap" (docs, natspec) | `return wstETHAmount` — the value just transferred |
| P3 | "not upgradable" (docs) | no proxy, no upgrade function, no storage |
| P4 | "Do not send Ether or any tokens directly to this contract address. No funds can be rescued" (docs) | `receive()` reverts with `EthTransferNotAllowed()`; no recovery function exists |
| P5 | "error on direct eth transfers to contract" (natspec) | `receive()` reverts |
| P6 | Audit: the wrap argument "may, in some cases, exceed the contract's actual stETH balance … intended to compensate for the internal rounding behavior of wrap()"; "does not cause underestimation or overestimation that could lead to reverts or leave residual dust in the contract" | `_getPooledEthBySharesRoundUp`: `Math.ceilDiv(shares * getTotalPooledEther(), getTotalShares())` |
| P7 | Audit: "user funds are processed correctly"; "does not allow user funds to be locked or stolen" | the whole flow is one call; value moves only toward `msg.sender` |
| P8 | Audit: "compact, stateless, and immutable helper" | no state variables |

## §2 Bucket table — every place value can sit

| # | Bucket | What backs it | Can a later action reverse it | Net of what it paid out | Where a residual exits |
|---|---|---|---|---|---|
| B1 | ETH in flight (`msg.value`) | the caller's balance | no — it is spent inside the call | the caller gets wstETH (B4) | reverted call returns all of it |
| B2 | stETH shares minted to the staker mid-call | Lido pool | yes, by `wrap` in the same call | all shares are pulled by `wrap` | none for 2 wei … 1,000 ETH (S7); one share stays for specific sizes (S7c) |
| B3 | stETH shares donated to the staker | donator | no | never paid out | nowhere (S2) |
| B4 | wstETH minted mid-call | the shares pulled from B2 | no | transferred to `msg.sender` | the caller |
| B5 | wstETH donated to the staker | donator | no | never paid out | nowhere (S3) |
| B6 | ETH forced into the staker | donator | only by a call from the staker itself, which nobody can make | never paid out | nowhere (S4, S5) |
| B7 | Gas refund | caller | n/a | n/a | the caller |

Hedged round trip (S10, S11): stake in and out of the contract leaves every bucket at zero; only B2 can carry one
share, and only for the deposit sizes of S7c. No bucket grows from anyone else's action.

## §3 Twin matrix

| Pair | Left | Right | Is the clamp on both sides | Do both read the same state |
|---|---|---|---|---|
| open / close | `stakeETH` | no close exists in the staker; the twin is the hand-made path `submit` + `wrap(ether balance)` | yes (S1): staker 799,295,244,034,615,791 against hand-made 799,295,244,034,615,790 in both orders | yes |
| receive / spend | `receive()` reverts | `stakeETH` spends `msg.value` only | yes (S4, S5, S6): forced ETH is never spent | yes |
| round up / round down | `_getPooledEthBySharesRoundUp` by the **total** rate, totals read **after** the deposit | `wrap` pulls `getSharesByPooledEth` by the **internal** rate, read after the deposit | upper side yes: never more than minted; lower side **no**: one share can stay (S7c) | two different rates (total vs internal) |
| approve / pull | constructor `approve(wstETH, max)` | `wstETH.wrap` pulls from `msg.sender` only | yes: only the staker's own calls pull | n/a |
| single / batch | one `stakeETH` | two calls | sum differs by Lido's own one-share mint rounding (S10) | yes |

## §4 Edge list

| Edge | Test | Result |
|---|---|---|
| zero value | S7b | `ZERO_DEPOSIT` (Lido), nothing moves |
| one wei | S7b | `submit` mints 0 shares, `wrap(0)` reverts "wstETH: can't wrap zero stETH"; the wei is returned |
| 2 wei … 1,000 ETH | S7 | payout equals `floor(value × internal shares / internal ether)` exactly; the staker holds nothing after each call |
| one share of the pool and more | S8 | Lido's stake gate rejects above the live limit (150,000 ETH) before any arithmetic is reached |
| 2^256 | S8 | the staker's product `shares × (pooled ether + deposit)` overflows from 380,614,939,334,465,941,215,697,363,397,509,306,943 wei; the gate makes the band unreachable |
| share rate below 1 | S15 | **UNTESTABLE**: needs pooled ether below total shares (the pool would have to lose about 1.94M ETH); by arithmetic `wrap` would then ask for one share more than the staker holds and the call would revert |
| division by zero (`totalShares == 0`) | — | not reachable on a live pool |
| `wrap` argument versus balance | S7c | for some deposit sizes the rounded-up argument is one wei of ether short of the internal rate and one share stays behind |

## §5 Who-controls table

| Input, call or transition | Who can move it | Which way | At what cost | Measured |
|---|---|---|---|---|
| `msg.value` | caller | any | the value itself | S7, S7b, S7c |
| `_referral` | caller | any address; Lido does not validate it on-chain | none | S9: unknown referral accepted, payout unchanged |
| `wstETH`, `stETH` | the deployer, once, at creation | fixed | — | S14 |
| Lido `submit`: pause, stake limit, mint rate | Lido role holders and the pool state | fail closed inside the staker | — | S12 (stake limit); paused branch UNTESTABLE |
| Lido share rates | oracle reports (rebase), every staker (rounding) | both directions | — | S11 |
| allowance staker → wstETH | the staker itself (no call changes it) | fixed at 2^256 − 1 | — | S14 |
| forced ETH in the staker | whoever self-destructs into it; only the staker itself could stake it | stuck | a loss to the sender | S4, S5 |
| donated stETH / wstETH | any donator | stuck | a loss to the sender | S2, S3 |
| upgrade | nobody | — | — | no proxy (P3) |

## §6 Prior audit

MixBytes, "Lido WstETH Staker Security Audit Report", September 10, 2025 (1 day, 4 auditors; audited commit
`97e0f166baf638e082a2dcf72fe2ec3ba73e5ddb`; mainnet address recorded in the report equals the address tested here).

| Item | Severity as stated | Status as stated | Re-test | Result |
|---|---|---|---|---|
| Wrap argument rounding: no revert, no residual dust | — (examined, no finding) | verified by the auditors | S7 (2 wei … 1,000 ETH), S7b (zero, one wei), S7c (chosen sizes) | holds for every size tested except the chosen sizes of S7c, which leave one share; no revert found at the live rates |
| `receive()` blocks Ether | — | verified | S6 | holds: `EthTransferNotAllowed()` (`0xd722af60`) on an empty send; `transfer`, `send`, unknown selectors all fail |
| Integration with stETH and wstETH | — | verified | S1, S10, S11, S13 | holds: return value equals the wstETH received, for EOAs and contracts, before and after a rebase |
| No locking or theft of user funds | — | confirmed | S2, S3, S4, S5, S7c | holds for third parties: nothing in the staker can be taken and no payout depends on what is already there; the depositor's own one share of S7c is stranded |
| Findings count | 0 Critical, 0 High, 0 Medium, 0 Low | — | — | — |

## §7 Leads register

Amounts are in shares of stETH = wstETH units unless marked. Expected = `floor(value × internal shares / internal ether)`.

| ID | Method | Origin | Hypothesis | Test | Observed | Control | Difference | Verdict |
|---|---|---|---|---|---|---|---|---|
| S-1 | find the twin | P1 | the staker path loses value against the hand-made path | S1, both orders | staker 799,295,244,034,615,791; hand-made 799,295,244,034,615,790 (one share left unwrapped in the wallet) | direct `submit` mints the same 791 | +1 share for the staker's user | KILLED |
| S-2 | buckets | B3 | donated stETH shares change the next payout or can be taken | S2 | payout 799,295,244,034,615,791 = expected; the 1e18 donated shares remain | payout without donation: 791 | 0 | KILLED |
| S-3 | buckets | B5 | donated wstETH changes the next payout or can be taken | S3 | payout 791 = expected; 1e18 wstETH remain | 791 | 0 | KILLED |
| S-4 | buckets | B6 | forced ETH changes the next payout or can be taken | S4 | forced 1.000577021548053172 ETH stays; payout 791 = expected | 791 | 0 | KILLED |
| S-5 | ask who controls it | B6 | a call from the staker itself moves forced ETH to someone else | S5 | the staker mints 791 wstETH **to itself**; 0.000577021548053172 ETH stay; the next user gets exactly the expected amount | next user 791 | 0 for others | KILLED (no third party can make the staker call itself) |
| S-6 | break the promises | P4, P5 | Ether can be pushed in without `stakeETH` | S6 | empty send reverts `0xd722af60`; `transfer`, `send`, unknown selector fail; staker balance 0 | — | — | KILLED (promise holds) |
| S-7 | push to the edge | P6 | small or odd sizes leave shares or pay wrong | S7 | exact at 2, 3, 5, 101 wei, 1 ETH, 1 ETH + 1 wei, 123.456 ETH, 1,000 ETH; nothing left | expected | 0 | KILLED |
| S-7b | every `== 0` test at one atom | P6 | one atom slips through | S7b | zero → `ZERO_DEPOSIT`; one wei → "wstETH: can't wrap zero stETH"; value returned | — | — | KILLED (fails closed) |
| S-7c | find the twin | P6, the two rates | the wrap argument, rounded up by the total rate, is short of the internal rate for some sizes | S7c | deposit 1.000000000029191156 ETH mints 799,295,244,057,948,143; user receives 799,295,244,057,948,142; **1 share (1.251102152131274421 stETH) stays in the staker** | one wei less: 142 of 142; one wei more: 144 of 144; the stranded share is not consumed later | −1 share to the depositor; 0 to everyone else | REAL behaviour, **no impact class**: nobody can cause it to another user and nobody can take the share |
| S-8 | every supply addition near 2^256 | B2 | the round-up overflows and mispays | S8 | 1e39 wei → `STAKE_LIMIT`, value returned, staker clean | — | — | KILLED by the gate (the overflow band lies behind the stake limit) |
| S-9 | ask who controls it | `_referral` | a crafted referral changes the payout | S9 | unknown referral accepted, payout 791 = expected; referral = the staker itself accepted | 791 | 0 | KILLED |
| S-10 | run it twice | P8 | two calls leave more behind than one | S10 | two halves 799,295,244,034,615,790; one call 791 | — | 1 share (Lido's own mint rounding, outside the staker) | KILLED |
| S-11 | run it across the boundary | P1 | a stake around a rebase is treated differently by the staker | S11 | before a +0.01% report: staker 791, hand-made 790; after (rate 1.251647278164281321088427830): staker 798,947,129,471,365,262, hand-made 261; staker clean | hand-made path | +1 share each side | KILLED |
| S-12 | ask who controls it | Lido's gate | a gate failure inside Lido strands the caller's ETH | S12 | value above the live stake limit (150,000 ETH) → `STAKE_LIMIT`; value returned; nothing minted | — | — | KILLED for the limit branch; **paused branch UNTESTABLE** (no pause role holder at the fork block) |
| S-13 | ask who controls it | P2 | a contract caller does not receive its wstETH | S13 | the calling contract receives 791 = return value | 791 | 0 | KILLED |
| S-14 | measure reality | P6, P8 | the live staker already holds residue | S14 | ETH 0, shares 0, wstETH 0 at block 26571064, after 2,307 calls | — | — | KILLED |
| S-15 | push to the edge | P6 | at a share rate below 1 the wrap argument overreaches | — | not executed | — | — | **UNTESTABLE**: pooled ether below total shares is not reachable by transactions; by arithmetic the call reverts and the value is returned |

## §8 Measure reality

- Live state at the fork block: 0 ETH, 0 shares, 0 wstETH (S14).
- Uses since deployment, from the chain: 2,307 `stakeETH` calls (blocks 23,910,935 … 26,570,543), 1,009 distinct
  recipients, 397,594.43541592103 wstETH paid out, smallest payout 81 wei, largest 27,585.63 wstETH.
- Natural chance of the S7c effect: 1 hit in 40,000,000 consecutive wei values scanned from 1 ETH (about 2.5e-8 for a
  1 ETH deposit, growing linearly with the size). Over the staker's whole life the expected number of natural hits is
  about 0.01; the chain shows 0 (S14). The effect matters only for a user who deliberately picks such a size.
- Time bounds: the contract has none. The only time-dependent input is the share rate (one daily report modelled in S11).
- Pause roles: the ACL events show Lido's `PAUSE_ROLE`, `STAKING_PAUSE_ROLE` and `RESUME_ROLE` granted to
  `0x2e59a20f205bb85a89c53f1936454680651e618e` and all revoked at block 22,817,714; no holder at the fork block.

## §9 Harness errors (kept, with their corrections)

1. Compiler CLI: `--optimizer-runs` does not exist (it is `--optimize-runs`); imports outside the base path need
   `--allow-paths`; the first comparison read `contracts[0]`, an interface with an empty runtime.
2. A first build followed the repository's override (999,999 runs): 1,510 B, not the deployed size. The deployed
   code is the 200-runs build.
3. First stranded-share size (15.193169258802568299 ETH) was computed with the totals **before** the deposit; on-chain
   nothing stayed (557 of 557). The staker reads both totals after its own `submit`. Recomputed with the totals after
   the deposit: 1.000000000029191156 ETH, confirmed on the fork.
4. The hand-made control path wrapped the share count as if it were an ether amount (638,872,887,136,356,010 instead
   of 799,295,244,034,615,790). Corrected: wrap the ether balance.
5. The hand-made control path had no wstETH allowance (`ALLOWANCE_EXCEEDED`).
6. `stETH.transfer` takes ether amounts (a "1 ether" donation moved 799,295,244,034,615,791 shares); `transferShares`
   returns the ether value of the shares moved, not a boolean.
7. `vm.expectRevert` on `send()`: `send` returns false instead of reverting.
8. The forced-ETH helper forwards gas leftovers (1.000577021548053172 ETH landed for 1 ETH sent): compare with the
   amount that actually landed.
9. A 1,000,000 ETH stake in the size sweep hit Lido's live stake limit (150,000 ETH). The sweep stops at 1,000 ETH;
   the limit has its own test (S12).
10. A 1e53 wei "overflow" test was rejected by Lido's stake gate first. The overflow band of the staker starts at about
    3.8e38 wei and lies behind the gate.
11. `getRoleMember` does not exist on Lido (an Aragon app; the call reached the fallback). Role history read from ACL
    events instead; the paused branch is stated as UNTESTABLE.
12. `getStakeLimitFullInfo` returns seven static values; a wrong interface produced an empty revert.
13. The expected-shares helper overflowed on huge values (my helper, not the protocol); replaced by a 128-bit split.
14. `reason[4:]` slicing and `uint256(bytes1)` are not allowed in Solidity 0.8.25.
15. `cast call` prints a bracketed annotation after the value; zsh does not word-split `$f`. An ACL `eth_getLogs`
    put the role in topic position 2 (it is position 3).

## Result line

**0 Critical, 0 High.** 16 leads executed on the fork with a control: 15 closed with numbers, 1 (S-7c) is a measured
behaviour without an impact class — one share (≈1.25 ETH) of the depositor's own stake stays in the staker for
specific deposit sizes; no attacker gains from it and no other user is affected. 2 branches are UNTESTABLE and stated
(S-12 paused state, S-15 share rate below 1; S-15 not executed). The prior audit's four examined guarantees were re-tested: three hold,
one ("no residual dust") holds for every tested size except the chosen sizes of S-7c. Funds at risk for third parties:
none.
