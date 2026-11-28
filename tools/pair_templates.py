"""Protocol-agnostic cartesian pair templates.

Ranked mutator × sink patterns so never-generated fill names a mechanism
(instead of a generic "fn can move var" CSV row) and Gate 3 queues it.

Templates use *classes* of names (settle, commit, delay, residual), not a
contest ABI. Delay-bound tokens are collected from the target source, not
injected from a prior contest.
"""
from __future__ import annotations

import re
from dataclasses import dataclass

from tools.protocol_families import PROTOCOL_FAMILIES


@dataclass(frozen=True)
class PairTemplate:
    id: str
    family: str
    fn_re: re.Pattern[str]
    var_re: re.Pattern[str]
    statement: str
    prediction: str


def _re(pattern: str) -> re.Pattern[str]:
    return re.compile(pattern, re.I)


# Names that *look like* delay/window bounds. Used only to classify tokens
# that already exist on the target, never to invent vocab.
DELAY_CLASS_RE = re.compile(
    r"(window|delay|deadline|timelock|minAge|maxAge|heartbeat|staleness|publishTime)",
    re.I,
)

PAIR_TEMPLATES: tuple[PairTemplate, ...] = (
    PairTemplate(
        id="reclaimable-mark-in-nav",
        family="refundable-receipt-in-nav",
        fn_re=_re(r"settle|reconcile|harvest|convert|deposit|redeem|mint"),
        var_re=_re(r"sharePrice|totalAssets|\bnav\b|rebate|accrued|fee|receipt|yield"),
        statement=(
            "`{fn}` prices shares from a NAV/`{var}` that still contains a "
            "reclaimable receipt, rebate, or mark a later action can return."
        ),
        prediction=(
            "Introduce a reclaimable mark in `{var}`, let an outsider transact "
            "through `{fn}`, then reclaim. If share price moved with the "
            "reclaimable amount, conservation broke."
        ),
    ),
    PairTemplate(
        id="pledge-vs-redemption",
        family="refundable-receipt-in-nav",
        fn_re=_re(r"settle|redeem|claim|withdraw"),
        var_re=_re(r"pledge|escrow|reserved|locked"),
        statement=(
            "Uncollected pledged or reserved value in `{var}` can fund a `{fn}` "
            "redemption of another cohort."
        ),
        prediction=(
            "Queue a pledged loss, then call `{fn}` so a competing redemption "
            "reads `{var}`. If the redemption is funded from the pledge, the "
            "hypothesis holds; if `{var}` is reserved until the pledge settles, "
            "it is false."
        ),
    ),
    PairTemplate(
        id="queued-order-optionality",
        family="delayed-order-optionality",
        fn_re=_re(r"commit|execute|cancel|expire|fill|withdraw|liquidate"),
        var_re=_re(r"freeBalance|freeAssets|locked|margin|queued|pending"),
        statement=(
            "After a price or fill is public, `{fn}` still reads live `{var}`, "
            "so a side door can void or revive a pinned order."
        ),
        prediction=(
            "Commit an order, publish the price, mutate `{var}`, then `{fn}`. "
            "If execution flips from fill to refund (or the reverse), the order "
            "was an option."
        ),
    ),
    PairTemplate(
        id="window-delay-bound",
        family="delayed-order-optionality",
        fn_re=_re(r"commit|execute|queue|schedule"),
        var_re=_re(r"window|delay|deadline|timelock|publishTime"),
        statement=(
            "Trader- or keeper-set `{var}` on `{fn}` is a free option: the fill "
            "can sit on the first eligible tick with no minimum delay, or stretch "
            "until a favorable print."
        ),
        prediction=(
            "Commit with `{var}` at its minimum, then take the first eligible "
            "tick. If that tick is stale relative to public information, or "
            "the window can be stretched after commit, the hypothesis holds."
        ),
    ),
    PairTemplate(
        id="pending-liability-in-nav",
        family="delayed-order-optionality",
        fn_re=_re(r"settle|convert|redeem"),
        var_re=_re(r"sharePrice|totalAssets|\bnav\b"),
        statement=(
            "`{fn}` prices `{var}` without the liability of committed but "
            "unexecuted actions, so an epoch can ignore a pending loss."
        ),
        prediction=(
            "Commit an open or similar liability, call `{fn}` before execution, "
            "and measure `{var}`. If NAV ignores the pending liability, the "
            "hypothesis holds."
        ),
    ),
    PairTemplate(
        id="watermark-rotation",
        family="oracle-staleness-calendar-watermark",
        fn_re=_re(r"update|rotate|config|set|apply"),
        var_re=_re(r"oracle|price|watermark|roundId|feed|basket|heartbeat|maxAge"),
        statement=(
            "`{fn}` resets or reuses `{var}` so a rotation or calendar override "
            "drops per-source watermarks or keys off the newest component time."
        ),
        prediction=(
            "Rotate or override a feed, then read `{var}` through `{fn}`. If a "
            "stale or mixed-calendar tick is accepted, the watermark is wrong."
        ),
    ),
    PairTemplate(
        id="first-tick-staleness",
        family="oracle-staleness-calendar-watermark",
        fn_re=_re(r"commit|execute|update|publish"),
        var_re=_re(r"oracle|price|publishTime|staleness|maxAge|roundId"),
        statement=(
            "`{fn}` consumes `{var}` at the first post-commit tick, which can be "
            "a scheduled-release stale print or a freeze older than commit."
        ),
        prediction=(
            "Commit, then `{fn}` on a tick that is predictably stale. If the "
            "accepted tick is older than the commit watermark, the hypothesis holds."
        ),
    ),
    PairTemplate(
        id="hwm-reset",
        family="hwm-recap-accounting",
        fn_re=_re(r"settle|reconcile|assign|recap"),
        var_re=_re(r"highWater|hwm|unassigned|residual|principal|tranche"),
        statement=(
            "`{fn}` books `{var}` gross of payouts, overwrites a high-water "
            "mark, or credits the wrong cohort after a recap or wipe."
        ),
        prediction=(
            "Recap or assign twice (including a zero-NAV bootstrap) and "
            "measure `{var}`. If the second pass moves value across cohorts, "
            "the hypothesis holds."
        ),
    ),
    PairTemplate(
        id="false-emergency",
        family="false-emergency-mode",
        fn_re=_re(r"close|open|pause|renounce|liquidate|execute"),
        var_re=_re(r"degraded|emergency|paused|insolvent|mode"),
        statement=(
            "`{fn}` latches `{var}` from marked (unrealized) gains, a hedged "
            "pair, or an ownership change without a cash solvency event."
        ),
        prediction=(
            "Open an offsetting pair or deposit marked gains as backing, then "
            "read `{var}`. If the latch fires while cash is intact (or fails "
            "when cash is gone), the trigger is false."
        ),
    ),
    PairTemplate(
        id="share-overflow-freeze",
        family="share-supply-overflow",
        fn_re=_re(r"settle|quote|convert|mint|deposit|redeem"),
        var_re=_re(r"totalSupply|share"),
        statement=(
            "`{fn}` plus virtual-offset arithmetic near integer max freezes "
            "`{var}` so later conversions revert."
        ),
        prediction=(
            "Drive `{var}` to near type max via fee-share or near-zero "
            "principal, then `{fn}`. If conversion reverts, the freeze is real."
        ),
    ),
    PairTemplate(
        id="access-control-mutator",
        family="false-emergency-mode",
        fn_re=_re(r"renounce|transferOwnership|grantRole|setAdmin|pause"),
        var_re=_re(r"owner|admin|role|paused|mode"),
        statement=(
            "`{fn}` changes `{var}` without the intended privilege or leaves a "
            "permissionless path to freeze the protocol."
        ),
        prediction=(
            "Call `{fn}` from an unprivileged actor (or after a partial "
            "renounce) and read `{var}`. If the mode or admin slot moves, the "
            "hypothesis holds."
        ),
    ),
)


def match_pair_template(function: str, var: str) -> PairTemplate | None:
    fn = function or ""
    name = var or ""
    for template in PAIR_TEMPLATES:
        if template.fn_re.search(fn) and template.var_re.search(name):
            return template
    return None


def family_sink_tokens() -> tuple[str, ...]:
    names: list[str] = []
    seen: set[str] = set()
    for family in PROTOCOL_FAMILIES:
        for token in str(family.sink_hint or "").replace(",", "/").split("/"):
            token = token.strip()
            if not token:
                continue
            key = token.lower()
            if key in seen:
                continue
            seen.add(key)
            names.append(token)
    return tuple(names)


def template_rank_bonus(function: str, var: str) -> int:
    template = match_pair_template(function, var)
    if template is None:
        return 0
    return 20


def is_delay_bound_name(name: str) -> bool:
    return bool(DELAY_CLASS_RE.search(name or ""))
