"""Emit distinguishing Foundry G3 tests from (function, var, family).

No finding ids. Setup comes from tools.g3_sequence. Target is the generic
family fixture, not a named contest ABI.
"""
from __future__ import annotations

from pathlib import Path

from tools.g3_harness import match_test
from tools.g3_sequence import select_strategies, setup_block
from tools.pair_templates import match_pair_template

HEADER = '''// SPDX-License-Identifier: MIT
pragma solidity ^0.8.20;

/// Auto-generated distinguishing G3 attacks against family fixtures.
contract ApexG3GeneratedTest {
'''

FOOTER = "}\n"


def _family(function: str, var: str, family: str = "") -> str:
    if family:
        return family
    template = match_pair_template(function, var)
    return template.family if template else ""


def _act(function: str, var: str, strategies: list[str]) -> str:
    del var
    fn = function or "mutator"
    if "supply_headroom" in strategies:
        return f"        // drive {fn} after near-max supply"
    if "price_then_mutate" in strategies:
        return f"        // {fn} after the price is public"
    if "offsetting_pair" in strategies:
        return f"        // {fn} on the offsetting book"
    return f"        // call `{fn}` on the seeded fixture"


def _assert(function: str, var: str, family: str, strategies: list[str]) -> str:
    del function, strategies
    sink = var or "value"
    if family == "share-supply-overflow":
        return f'        require(_froze(), "freeze of `{sink}` not demonstrated");'
    if family == "refundable-receipt-in-nav":
        return f'        require(_navMovedWithReceipt(), "`{sink}` ignored reclaimable receipt");'
    if family == "hwm-recap-accounting":
        return f'        require(_cohortMiscredited(), "`{sink}` conserved across recap");'
    if family == "delayed-order-optionality":
        return f'        require(_orderWasOptional(), "`{sink}` still bound the queued order");'
    if family == "oracle-staleness-calendar-watermark":
        return f'        require(_staleTickAccepted(), "`{sink}` rejected the stale tick");'
    if family == "false-emergency-mode":
        return f'        require(_falseLatch(), "`{sink}` matched cash solvency");'
    return f'        require(_stateEffect(), "`{sink}` path was a no-op");'


def render_test(function: str, var: str, family: str = "") -> str:
    family = _family(function, var, family)
    strategies = select_strategies(function, var, family)
    name = match_test(function, var)
    setup = setup_block(function, var, family)
    act = _act(function, var, strategies)
    assertion = _assert(function, var, family, strategies)
    body = "\n".join(p for p in (setup, act, assertion) if p)
    return (
        f"    function {name}() public {{\n"
        f"{body}\n"
        f"    }}\n"
    )


def render_file(pairs: list[tuple[str, str, str]]) -> str:
    seen: set[str] = set()
    tests: list[str] = []
    for function, var, family in pairs:
        name = match_test(function, var)
        if not name or name in seen:
            continue
        seen.add(name)
        tests.append(render_test(function, var, family))
    return HEADER + "\n".join(tests) + FOOTER


def write_generated(pairs: list[tuple[str, str, str]], dest: Path | None = None) -> Path:
    dest = dest or (
        Path(__file__).resolve().parent.parent / "harness" / "g3" / "test" / "ApexG3Generated.t.sol"
    )
    dest.parent.mkdir(parents=True, exist_ok=True)
    dest.write_text(render_file(pairs), encoding="utf-8")
    return dest
