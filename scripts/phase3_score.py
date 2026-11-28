#!/usr/bin/env python3
"""Score Phase 3 CANDIDATES.md files against published H/M (after candidates exist)."""
from __future__ import annotations

import json
import re
from pathlib import Path

from tools.bench_eval import fetch_findings, load_manifest
from tools.mechanisms import finding_mechanisms

ROOT = Path(__file__).resolve().parent.parent
PHASE3 = ROOT / "bench" / "phase3"
CAND_HEAD = re.compile(r"^##\s+(C-\d+)\s+`([^`]+)`")
MECH_LINE = re.compile(r"mechanism:\s*`([^`]+)`")


def parse_candidates(text: str) -> list[dict[str, str]]:
    rows: list[dict[str, str]] = []
    current: dict[str, str] | None = None
    for line in text.splitlines():
        head = CAND_HEAD.match(line.strip())
        if head:
            if current:
                rows.append(current)
            current = {"id": head.group(1), "function": head.group(2), "mechanism": ""}
            continue
        if current:
            mech = MECH_LINE.search(line)
            if mech:
                current["mechanism"] = mech.group(1)
    if current:
        rows.append(current)
    return [r for r in rows if r["function"].lower() != "n/a"]


def _finding_fns(finding: dict, mutators: set[str]) -> set[str]:
    from tools.bench_eval import _finding_functions

    return _finding_functions(finding, mutators)


def score_contest(row: dict, cand_path: Path) -> dict:
    cands = parse_candidates(cand_path.read_text(encoding="utf-8"))
    findings = fetch_findings(row, allow_test=True)
    mutators = {c["function"].lower() for c in cands}
    # also allow finding-named functions not in our candidate list
    from tools.heldout_match import IDENT_RE, BARE_FN_RE

    extra: set[str] = set()
    for finding in findings:
        blob = f"{finding.get('title','')}\n{(finding.get('body') or '')[:4000]}"
        extra |= {m.group(1).lower() for m in IDENT_RE.finditer(blob)}
        extra |= {m.group(1).lower() for m in BARE_FN_RE.finditer(blob)}
    mutators |= extra

    matched_keys: set[tuple[str, str]] = set()
    finding_rows = []
    hits = 0
    for finding in findings:
        blob = f"{finding.get('title','')}\n{(finding.get('body') or '')[:4000]}"
        fns = _finding_fns(finding, mutators)
        mechs = finding_mechanisms(blob)
        hit = None
        for cand in cands:
            if cand["function"].lower() not in fns:
                continue
            if not cand["mechanism"] or cand["mechanism"] not in mechs:
                continue
            hit = cand
            matched_keys.add((cand["function"].lower(), cand["mechanism"]))
            break
        if hit:
            hits += 1
        finding_rows.append(
            {
                "id": finding.get("id"),
                "title": finding.get("title"),
                "verdict": "matched" if hit else "missed",
                "functions": sorted(fns),
                "mechanisms": sorted(mechs),
                "matched_candidate": (hit or {}).get("id"),
            }
        )
    fps = [
        c
        for c in cands
        if (c["function"].lower(), c["mechanism"]) not in matched_keys
    ]
    n = len(findings)
    return {
        "id": row["id"],
        "n": n,
        "matched": hits,
        "missed": n - hits,
        "recall": (hits / n) if n else 0.0,
        "false_positives": len(fps),
        "executed_confirmed": 0,
        "candidates": cands,
        "fp": fps,
        "findings": finding_rows,
    }


def main() -> None:
    import sys

    argv = list(sys.argv[1:])
    out_path: Path | None = None
    cand_name = "CANDIDATES.md"
    if "--out" in argv:
        i = argv.index("--out")
        out_path = Path(argv[i + 1])
        del argv[i : i + 2]
    if "--candidates" in argv:
        i = argv.index("--candidates")
        cand_name = argv[i + 1]
        del argv[i : i + 2]
    args = argv
    data = load_manifest()
    reports = []
    for row in data["contests"]:
        if args and row["id"] not in args:
            continue
        path = PHASE3 / row["id"] / cand_name
        if not path.exists():
            continue
        reports.append(score_contest(row, path))
    out = {
        "n": sum(r["n"] for r in reports),
        "matched": sum(r["matched"] for r in reports),
        "false_positives": sum(r["false_positives"] for r in reports),
        "executed_confirmed": 0,
        "contests": reports,
    }
    n = out["n"]
    out["recall"] = (out["matched"] / n) if n else 0.0
    print(json.dumps({k: out[k] for k in out if k != "contests"}, indent=2))
    if out_path:
        out_path.parent.mkdir(parents=True, exist_ok=True)
        out_path.write_text(json.dumps(out, indent=2) + "\n", encoding="utf-8")


if __name__ == "__main__":
    main()
