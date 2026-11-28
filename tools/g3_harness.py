"""Local Foundry distinguishing-attack harness (protocol-agnostic family fixtures).

Gate 3 execute=true runs these tests with forge against `harness/g3`. A passing
attack is evidence that the family's distinguishing prediction holds on the
*toy fixture*. It is not a contest submission and is not scored against any
named protocol.
"""
from __future__ import annotations

import os
import re
import shutil
from pathlib import Path

from fsutil import run_command

PAIR_MARK = "pair:"
FAMILY_CONTRACT: dict[str, str] = {
    "refundable-receipt-in-nav": "NavReceiptAttack",
    "share-supply-overflow": "OverflowFreezeAttack",
    "hwm-recap-accounting": "HwmRecapAttack",
    "delayed-order-optionality": "DelayedOrderAttack",
    "oracle-staleness-calendar-watermark": "OracleStaleAttack",
    "false-emergency-mode": "FalseEmergencyAttack",
}


def harness_root() -> Path:
    return Path(__file__).resolve().parent.parent / "harness" / "g3"


def forge_bin() -> str:
    found = shutil.which("forge")
    if found:
        return found
    home = Path.home() / ".foundry" / "bin" / "forge"
    if home.exists():
        return str(home)
    raise FileNotFoundError("forge not found on PATH or ~/.foundry/bin")


def parse_pair(blob: str) -> tuple[str, str]:
    match = re.search(rf"{re.escape(PAIR_MARK)}([A-Za-z_]\w*)::([A-Za-z_]\w*)", blob or "")
    if match:
        return match.group(1), match.group(2)
    return "", ""


def contract_for(family: str, function: str = "", var: str = "") -> str:
    if family in FAMILY_CONTRACT:
        return FAMILY_CONTRACT[family]
    from tools.pair_templates import match_pair_template

    template = match_pair_template(function, var) if function and var else None
    if template and template.family in FAMILY_CONTRACT:
        return FAMILY_CONTRACT[template.family]
    return ""


def match_test(function: str, var: str) -> str:
    fn = re.sub(r"[^A-Za-z0-9]+", "_", function or "").strip("_")
    sink = re.sub(r"[^A-Za-z0-9]+", "_", var or "").strip("_")
    if fn and sink:
        return f"test_attack_{fn}_{sink}"
    return ""


def _test_exists(test_name: str) -> bool:
    root = harness_root() / "test"
    if not root.exists():
        return False
    for path in root.glob("*.sol"):
        if f"function {test_name}(" in path.read_text(encoding="utf-8"):
            return True
    return False


def run_distinguishing(
    *,
    family: str,
    function: str,
    var: str,
    timeout_seconds: int = 120,
) -> dict:
    """Run test_attack_<fn>_<var> on the generic family fixture. No contest pin."""
    test_name = match_test(function, var)
    contract = contract_for(family, function, var) or "NavReceiptAttack"
    empty = {
        "ok": False,
        "returncode": 2,
        "stdout": "",
        "stderr": "",
        "command": "",
        "contract": contract,
        "timed_out": False,
        "inconclusive": True,
    }
    if not test_name:
        empty["stderr"] = f"no exact test for {function}::{var}"
        return empty
    if not _test_exists(test_name):
        empty["stderr"] = f"no exact test source for {test_name}"
        return empty
    root = harness_root()
    if not (root / "foundry.toml").exists():
        empty["stderr"] = f"g3 harness root missing: {root}"
        return empty
    try:
        forge = forge_bin()
    except FileNotFoundError as exc:
        empty["stderr"] = str(exc)
        return empty
    env = os.environ.copy()
    env["PATH"] = str(Path(forge).parent) + os.pathsep + env.get("PATH", "")
    command = [
        forge,
        "test",
        "--root",
        str(root),
        "--match-contract",
        contract,
        "--match-test",
        test_name,
        "-vv",
    ]
    result = run_command(command, cwd=root, timeout_seconds=timeout_seconds, env=env)
    stdout = result.stdout or ""
    stderr = result.stderr or ""
    blob = stdout + stderr
    no_match = (
        "No tests found" in blob
        or "No tests match" in blob
        or ("0 tests" in blob and "[PASS]" not in stdout and "[FAIL" not in stdout)
    )
    if no_match or ("[PASS]" not in stdout and "[FAIL" not in stdout):
        return {
            "ok": False,
            "returncode": result.returncode,
            "stdout": stdout,
            "stderr": stderr or f"no exact test {test_name}",
            "command": " ".join(command),
            "contract": contract,
            "timed_out": result.timed_out,
            "inconclusive": True,
        }
    passed = result.returncode == 0 and "[FAIL" not in stdout
    return {
        "ok": passed and not result.timed_out,
        "returncode": result.returncode,
        "stdout": stdout,
        "stderr": stderr,
        "command": " ".join(command),
        "contract": contract,
        "timed_out": result.timed_out,
        "inconclusive": False,
    }
