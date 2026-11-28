"""Generic G3 setup/sequence strategies.

Strategies are selected from (function, var, family) *classes* — settle, commit,
oracle, residual — not a contest ABI. Setup strings name toy-fixture helpers.
"""
from __future__ import annotations

import re
from dataclasses import dataclass

from tools.pair_templates import match_pair_template


@dataclass(frozen=True)
class SequenceStrategy:
    id: str
    when_fn: re.Pattern[str]
    when_var: re.Pattern[str]
    when_family: frozenset[str]
    setup: str
    why: str


def _re(pattern: str) -> re.Pattern[str]:
    return re.compile(pattern, re.I)


STRATEGIES: tuple[SequenceStrategy, ...] = (
    SequenceStrategy(
        id="receipt_in_flight",
        when_fn=_re(r"settle|reconcile|redeem|convert|deposit"),
        when_var=_re(r"sharePrice|totalAssets|\bnav\b|rebate|accrued|fee"),
        when_family=frozenset({"refundable-receipt-in-nav"}),
        setup="_seedReclaimableReceipt();",
        why="NAV/sharePrice tests need a reclaimable receipt in flight before the outsider transacts.",
    ),
    SequenceStrategy(
        id="epoch_advance",
        when_fn=_re(r"settle|epoch|reconcile|requestDeposit|requestRedeem"),
        when_var=_re(r"sharePrice|totalAssets|\bnav\b|rebate|residual|totalSupply"),
        when_family=frozenset(),
        setup="_queueDeposit(); _warpPastDelay();",
        why="Epoch settlement often reverts with no matured head. Queue work and warp before the mutator.",
    ),
    SequenceStrategy(
        id="unowned_residual",
        when_fn=_re(r"assign|reconcile|settle|recap"),
        when_var=_re(r"unassigned|residual|unowned|highWater|hwm"),
        when_family=frozenset({"hwm-recap-accounting"}),
        setup="_seedUnownedResidual();",
        why="Write leftover into the residual bucket so a second observation can mis-credit a cohort.",
    ),
    SequenceStrategy(
        id="second_observation",
        when_fn=_re(r"reconcile|settle|assign"),
        when_var=_re(r"highWater|hwm|residual|principal"),
        when_family=frozenset({"hwm-recap-accounting"}),
        setup="_snapshotHwm();",
        why="HWM overwrite is a second observation of the same books, not the first solvent epoch.",
    ),
    SequenceStrategy(
        id="price_then_mutate",
        when_fn=_re(r"commit|execute|withdraw|cancel|expire"),
        when_var=_re(r"freeBalance|margin|queued|window|deadline"),
        when_family=frozenset({"delayed-order-optionality"}),
        setup="_commitPending(); _publishPrice(); _snapshotFree();",
        why="Delayed-order optionality is after the fill price is public. Commit, publish, then mutate.",
    ),
    SequenceStrategy(
        id="offsetting_pair",
        when_fn=_re(r"close|open|execute|pause|renounce"),
        when_var=_re(r"degraded|emergency|paused|insolvent|mode"),
        when_family=frozenset({"false-emergency-mode"}),
        setup="_openOffsettingPair(); _snapshotCash();",
        why="A false emergency latch needs two offsetting sides while cash is intact, not a mocked flag.",
    ),
    SequenceStrategy(
        id="stale_first_tick",
        when_fn=_re(r"commit|execute|update|publish"),
        when_var=_re(r"oracle|price|publishTime|staleness|maxAge|roundId"),
        when_family=frozenset({"oracle-staleness-calendar-watermark"}),
        setup="_commitPending(); _publishStaleTick();",
        why="Fill with the first post-commit tick, not a later keeper delay.",
    ),
    SequenceStrategy(
        id="supply_headroom",
        when_fn=_re(r"convert|quote|settle|mint|deposit"),
        when_var=_re(r"totalSupply|share"),
        when_family=frozenset({"share-supply-overflow"}),
        setup="_nearMaxSupply();",
        why="Overflow/freeze probes drive virtual-offset supply to uint max before the mutator.",
    ),
    SequenceStrategy(
        id="state_effect",
        when_fn=_re(r"settle|redeem|withdraw|renounce"),
        when_var=_re(r"treasury|sharePrice|paused|mode"),
        when_family=frozenset(),
        setup="_snapshotState();",
        why="Mutators that look like no-ops on one sink may still move another claim-surface.",
    ),
)


def select_strategies(function: str, var: str, family: str = "") -> list[str]:
    family = family or ""
    if not family:
        template = match_pair_template(function, var)
        family = template.family if template else ""
    chosen: list[str] = []
    for strat in STRATEGIES:
        if strat.when_family and family not in strat.when_family:
            continue
        if not strat.when_fn.search(function or ""):
            continue
        if not strat.when_var.search(var or ""):
            continue
        chosen.append(strat.id)
    return chosen


def strategy_by_id(sid: str) -> SequenceStrategy:
    for strat in STRATEGIES:
        if strat.id == sid:
            return strat
    raise KeyError(sid)


def setup_block(function: str, var: str, family: str = "") -> str:
    lines: list[str] = []
    for sid in select_strategies(function, var, family):
        strat = strategy_by_id(sid)
        lines.append(f"        // strategy:{sid} — {strat.why.splitlines()[0]}")
        if strat.setup:
            lines.append(f"        {strat.setup}")
    return "\n".join(lines)
