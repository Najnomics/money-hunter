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
        fn_re=_re(r"updateOracle|rotate|setFeed|heartbeat|publish"),
        var_re=_re(r"oracle|price|watermark|roundId|feed|heartbeat|maxAge"),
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
        id="liquidation-incentive",
        family="false-emergency-mode",
        fn_re=_re(r"liquidat"),
        var_re=_re(r"collateral|debt|bonus|profit|incentive|health|remainder|principal"),
        statement=(
            "`{fn}` mis-prices `{var}` so liquidation is unprofitable, skips a "
            "partial size, or leaves remainder/collateral with the wrong party."
        ),
        prediction=(
            "Create an underwater position (including a large and a dust size), "
            "call `{fn}`, and measure `{var}`. If the liquidator cannot profit "
            "or leftover collateral is stranded, the hypothesis holds."
        ),
    ),
    PairTemplate(
        id="fee-conservation",
        family="refundable-receipt-in-nav",
        fn_re=_re(r"swap|sell|buy|compensate|repay|auction|trade|harvest"),
        var_re=_re(r"fee|cash|credit|debt"),
        statement=(
            "`{fn}` realizes or skips `{var}` so protocol/DAO fees or a swap "
            "cash amount are not conserved."
        ),
        prediction=(
            "Drive `{fn}` on an exact-out and an exact-in path and snapshot "
            "`{var}`. If the fee or cash delta does not match the quoted "
            "schedule, the hypothesis holds."
        ),
    ),
    PairTemplate(
        id="oracle-liveness",
        family="oracle-staleness-calendar-watermark",
        fn_re=_re(r"getPrice|latestRound|oracle|price"),
        var_re=_re(r"sequencer|uptime|heartbeat|startedAt|answeredInRound|price"),
        statement=(
            "`{fn}` reads `{var}` without requiring the sequencer/uptime/"
            "heartbeat to be live, so a stale or L2-down tick is treated as cash."
        ),
        prediction=(
            "Force `{var}` into a down or unanswered round, then `{fn}`. If a "
            "price is still accepted, the liveness check is missing."
        ),
    ),
    PairTemplate(
        id="batch-leftover-flag",
        family="delayed-order-optionality",
        fn_re=_re(r"multicall|batch|execute"),
        var_re=_re(r"flag|lock|reentrancy|status|pending"),
        statement=(
            "`{fn}` leaves `{var}` set across calls in a batch, so later hops "
            "see a stale privilege or skip a check."
        ),
        prediction=(
            "Run a two-hop `{fn}` that should clear `{var}` between hops. If "
            "the second hop still sees the flag, the hypothesis holds."
        ),
    ),
    PairTemplate(
        id="config-admin-mutator",
        family="false-emergency-mode",
        fn_re=_re(r"set[A-Z]|reset|grant|revoke|initialize"),
        var_re=_re(r"owner|admin|role|config|vault|feed|stake"),
        statement=(
            "`{fn}` is missing on a live path, or is callable without the "
            "intended admin, so `{var}` stays default or moves under an "
            "unprivileged caller."
        ),
        prediction=(
            "Call `{fn}` as an outsider and as the documented admin; omit it "
            "from a deployment sequence. If `{var}` is wrong in either case, "
            "the hypothesis holds."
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
    PairTemplate(
        id="leftover-unbound-router",
        family="leftover-router-inventory",
        fn_re=_re(r"swap|deposit|withdraw|call|claim|route|bridge|transfer"),
        var_re=_re(r"balance|allowance|inventory|escrow|reserve|amount|token"),
        statement=(
            "`{fn}` spends `{var}` using attacker-chosen router token/amount "
            "fields instead of the asset just credited on this mutator."
        ),
        prediction=(
            "Leave surplus `{var}` on the contract, then call `{fn}` with "
            "router fields that name the surplus. If the surplus moves, the "
            "hypothesis holds. Repeat for every public caller of the helper."
        ),
    ),
    PairTemplate(
        id="native-value-unbound",
        family="native-value-binding",
        fn_re=_re(r"deposit|withdraw|swap|call|pay|bridge"),
        var_re=_re(r"balance|value|amount|fee|treasury"),
        statement=(
            "`{fn}` does not bind attached call value, the named amount, and "
            "the hop size, so `{var}` is taken from leftover native or a "
            "different token."
        ),
        prediction=(
            "Call `{fn}` with mismatched attached value vs named amount, and "
            "with a native placeholder plus leftover ERC-20 `{var}`. If the "
            "hop spends inventory or skips the fee, the hypothesis holds."
        ),
    ),
    PairTemplate(
        id="refund-slot-overwrite",
        family="mapping-slot-empty",
        fn_re=_re(r"revert|abort|refund|claim|complete|cancel"),
        var_re=_re(r"refund|receipt|pending|order|claim"),
        statement=(
            "`{fn}` writes `{var}` for an external id without requiring the "
            "slot to be empty, so a later write replaces beneficiary or amount."
        ),
        prediction=(
            "Store a receipt in `{var}`, then call `{fn}` again with the same "
            "id and a different beneficiary. If the first owner cannot claim, "
            "the hypothesis holds."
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
