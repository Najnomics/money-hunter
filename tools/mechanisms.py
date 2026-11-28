"""Protocol-agnostic mechanism classes for finding-level scoring.

No contest names. Classification is from candidate tokens and from finding
prose using the same class ids as bench/RUBRIC.md.
"""
from __future__ import annotations

import re

from tools.pair_templates import match_pair_template

# template id / family id -> mechanism class
TEMPLATE_CLASS = {
    "reclaimable-mark-in-nav": "accounting_conservation",
    "pledge-vs-redemption": "accounting_conservation",
    "fee-conservation": "fee_conservation",
    "queued-order-optionality": "delayed_optionality",
    "window-delay-bound": "delayed_optionality",
    "pending-liability-in-nav": "accounting_conservation",
    "watermark-rotation": "oracle_price",
    "first-tick-staleness": "oracle_price",
    "oracle-liveness": "oracle_price",
    "hwm-reset": "accounting_conservation",
    "false-emergency": "liquidation",
    "liquidation-incentive": "liquidation",
    "share-overflow-freeze": "overflow_freeze",
    "batch-leftover-flag": "reentrancy_ordering",
    "config-admin-mutator": "config_admin",
    "access-control-mutator": "access_control",
}

FAMILY_CLASS = {
    "refundable-receipt-in-nav": "accounting_conservation",
    "share-supply-overflow": "overflow_freeze",
    "hwm-recap-accounting": "accounting_conservation",
    "delayed-order-optionality": "delayed_optionality",
    "oracle-staleness-calendar-watermark": "oracle_price",
    "false-emergency-mode": "liquidation",
}

CLASS_PATTERNS: dict[str, re.Pattern[str]] = {
    "accounting_conservation": re.compile(
        r"(nav|share ?price|double[- ]count|conserv|rebate|receipt|pledge|"
        r"totalassets|exchange rate|leftover|drain|accumulated token|"
        r"fromTokenAmount|credited amount)",
        re.I,
    ),
    "rounding": re.compile(r"(round|truncat|precision|dust|barrier|off[- ]by)", re.I),
    "access_control": re.compile(
        r"(missing (?:an? )?`?\w*modifier|unprivileged|onlyowner|access control|"
        r"forge(?:d|ing) (?:a )?sign|impersonat|permissionless admin|"
        r"without (?:the )?intended|anyone can|missing access|no access control|"
        r"arbitrary execution|arbitrary call|inverted (?:selector|callback)|"
        r"unrevoked approval|leftover approval|does not work as intended)",
        re.I,
    ),
    "reentrancy_ordering": re.compile(
        r"(reenter|re-entr|callback|race condition|frontrun|front-run|sandwich|"
        r"ordering|before (?:a )?mint)",
        re.I,
    ),
    "oracle_price": re.compile(
        r"(oracle|stale|heartbeat|sequencer|uptime|price (?:feed|manipul)|wrong (?:source|feed))",
        re.I,
    ),
    "liquidation": re.compile(
        r"(liquidat|bad debt|bonus logic|incentive to liquidat|underwater|"
        r"partial liquidat)",
        re.I,
    ),
    "delayed_optionality": re.compile(
        r"(auction (?:end|window)|claim(?:ed)? auction|queued|commit(?:ted)? order|"
        r"execution window|1 second overlap|time overlap)",
        re.I,
    ),
    "fee_conservation": re.compile(
        r"(swap fee|fragmentation fee|dao fee|protocol fee|double(?:s| the) (?:the )?intended (?:payout|fee)|"
        r"fee (?:too low|skipped|not taken))",
        re.I,
    ),
    "overflow_freeze": re.compile(
        r"(overflow|unbounded loop|permanent dos|brick|freeze|denial.of.service)",
        re.I,
    ),
    "config_admin": re.compile(
        r"(not called during deployment|incorrect deployment|unable to call|"
        r"missing contract|unset|uninitialized)",
        re.I,
    ),
    "cross_function_state": re.compile(
        r"(multicall|leftover|does not work as intended|flag is not|"
        r"state from another)",
        re.I,
    ),
}


def candidate_mechanism(function: str, var: str, family: str = "", template: str = "") -> str:
    if template and template in TEMPLATE_CLASS:
        return TEMPLATE_CLASS[template]
    if family and family in FAMILY_CLASS:
        return FAMILY_CLASS[family]
    matched = match_pair_template(function, var)
    if matched:
        if matched.id in TEMPLATE_CLASS:
            return TEMPLATE_CLASS[matched.id]
        if matched.family in FAMILY_CLASS:
            return FAMILY_CLASS[matched.family]
    blob = f"{function} {var} {family} {template}"
    hits = finding_mechanisms(blob)
    for preferred in (
        "liquidation",
        "oracle_price",
        "reentrancy_ordering",
        "access_control",
        "accounting_conservation",
        "rounding",
        "delayed_optionality",
        "fee_conservation",
        "overflow_freeze",
        "config_admin",
        "cross_function_state",
    ):
        if preferred in hits:
            return preferred
    low = function.lower()
    if "liquidat" in low:
        return "liquidation"
    if any(part in low for part in ("deposit", "mint", "redeem", "withdraw", "harvest")):
        return "accounting_conservation"
    if any(part in low for part in ("oracle", "price", "twap")):
        return "oracle_price"
    if "pause" in low or "renounce" in low or low.startswith("set") or "only" in low:
        return "access_control"
    return ""


def finding_mechanisms(text: str) -> set[str]:
    blob = text or ""
    found = {cid for cid, pat in CLASS_PATTERNS.items() if pat.search(blob)}
    return found


def mechanisms_agree(candidate_class: str, finding_text: str) -> bool:
    if not candidate_class:
        return False
    return candidate_class in finding_mechanisms(finding_text)
