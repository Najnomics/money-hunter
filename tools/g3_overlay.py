"""Family overlays for the generic G3 fixtures. Never a named protocol.

Each overlay is selected from family (and generic sink class) tokens. Apply one
family at a time so a delay-window patch cannot break an unrelated NAV setup.
"""
from __future__ import annotations

from pathlib import Path

from tools.g3_harness import harness_root


def src_root() -> Path:
    return harness_root() / "test"


def overlay_id(function: str, var: str, family: str = "") -> str:
    var_l = (var or "").lower()
    fn_l = (function or "").lower()
    if family == "share-supply-overflow" or var_l in {"totalsupply", "shares"}:
        return "overflow_headroom"
    if family == "oracle-staleness-calendar-watermark" or "oracle" in var_l or "maxage" in var_l:
        return "first_tick"
    if family == "delayed-order-optionality" or "window" in var_l or "deadline" in var_l:
        return "min_window"
    if family == "hwm-recap-accounting" or "highwater" in var_l or "residual" in var_l:
        return "assign_outstanding"
    if family == "false-emergency-mode" or "emergency" in var_l or "paused" in var_l or "degraded" in var_l:
        return "margin_backing"
    if "redeem" in fn_l or "controller" in var_l:
        return "redeem_controller"
    if family == "refundable-receipt-in-nav" or var_l in {"shareprice", "nav", "totalassets", "rebate"}:
        return "exclude_receipt"
    return ""


def _patches() -> dict[str, list[tuple[str, str, str]]]:
    """String replacements on the toy fixtures only."""
    return {
        "min_window": [
            (
                "DelayedOrderAttack.t.sol",
                "executionWindow = window; // no minimum delay",
                "require(window >= 15, \"window too short\"); executionWindow = window;",
            )
        ],
        "first_tick": [
            (
                "OracleStaleAttack.t.sol",
                "minPublishTime = commitTime + 1;",
                "minPublishTime = commitTime + 15;",
            )
        ],
        "overflow_headroom": [
            (
                "OverflowFreezeAttack.t.sol",
                "return (assets * (totalSupply + VIRTUAL_SHARES)) / (totalAssets + 1);",
                "if (totalSupply > type(uint256).max - VIRTUAL_SHARES) { return 0; }\n"
                "        return (assets * (totalSupply + VIRTUAL_SHARES)) / (totalAssets + 1);",
            )
        ],
        "assign_outstanding": [
            (
                "HwmRecapAttack.t.sol",
                "highWaterMark = 0;",
                "if (highWaterMark < lastCredit) { highWaterMark = lastCredit; }",
            )
        ],
        "margin_backing": [
            (
                "FalseEmergencyAttack.t.sol",
                "if (cash > 0) {\n            emergencyMode = true; // false latch: solvency intact\n        }",
                "if (cash == 0) {\n            emergencyMode = true;\n        }",
            )
        ],
        "exclude_receipt": [
            (
                "NavReceiptAttack.t.sol",
                "nav = nav + rebateReserve;",
                "nav = nav; // overlay: reclaimable rebate is not NAV",
            )
        ],
        "redeem_controller": [
            (
                "NavReceiptAttack.t.sol",
                "function reclaim() public {",
                "function reclaim() public { require(msg.sender == address(this), \"controller\");",
            )
        ],
    }


def apply_overlay(overlay: str, dest: Path | None = None) -> list[str]:
    dest = dest or src_root()
    applied: list[str] = []
    for rel, old, new in _patches().get(overlay, []):
        path = dest / rel
        if not path.exists():
            continue
        text = path.read_text(encoding="utf-8")
        if old not in text:
            continue
        path.write_text(text.replace(old, new, 1), encoding="utf-8")
        applied.append(rel)
    return applied
