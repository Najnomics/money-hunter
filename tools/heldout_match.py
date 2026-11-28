"""Compare a blind heldout_scan JSON to published High/Medium titles.

Matching is surface-level and honest: a finding is HIT when a function or
value-var that exists on the target and appears in the finding title (or the
first 2k chars of its body) is in the scan's queued pairs. No contest-specific
aliases.
"""
from __future__ import annotations

import json
import re
from pathlib import Path
from typing import Any

# C4 reports use `## [H-01] title` or `## [[H-01] title](url)`.
HEADING_RE = re.compile(
    r"^#{1,3}\s+\[\[?([HM])-(\d+)\]\s+(.*?)\]?(?:\((?:https?://|/)[^)]+\))?\s*$"
)
# Sherlock judging READMEs: `# Issue H-1: title`
SHERLOCK_ISSUE_RE = re.compile(r"^#{1,3}\s+Issue\s+([HM])-(\d+)\s*:\s*(.+)$", re.I)
IDENT_RE = re.compile(r"`(?:[A-Za-z_][A-Za-z0-9_.]*::)?([A-Za-z_][A-Za-z0-9_]*)`")
BARE_FN_RE = re.compile(r"\b([A-Za-z_][A-Za-z0-9]{3,})\s*\(")
WORD_RE = re.compile(r"[A-Za-z_][A-Za-z0-9_]*")


def parse_findings(report_text: str) -> list[dict[str, str]]:
    lines = report_text.splitlines()
    items: list[dict[str, str]] = []
    current: dict[str, str] | None = None
    body: list[str] = []
    for line in lines:
        stripped = line.strip()
        match = HEADING_RE.match(stripped) or SHERLOCK_ISSUE_RE.match(stripped)
        if match:
            if current is not None:
                current["body"] = "\n".join(body)
                items.append(current)
            current = {
                "id": f"{match.group(1)}-{match.group(2)}",
                "sev": match.group(1),
                "title": match.group(3).strip(),
            }
            body = []
            continue
        if current is not None:
            if line.startswith("# ") or line.startswith("# Medium") or line.startswith("# Low"):
                current["body"] = "\n".join(body)
                items.append(current)
                current = None
                body = []
            else:
                body.append(line)
    if current is not None:
        current["body"] = "\n".join(body)
        items.append(current)
    return [i for i in items if i["sev"] in {"H", "M"}]


def _tokens(text: str) -> set[str]:
    names = {m.group(1) for m in IDENT_RE.finditer(text)}
    names |= {m.group(1) for m in BARE_FN_RE.finditer(text)}
    names |= {w for w in WORD_RE.findall(text) if len(w) >= 4}
    return {n.lower() for n in names}


def _title_idents(title: str) -> set[str]:
    names = {m.group(1) for m in IDENT_RE.finditer(title)}
    names |= {m.group(1) for m in BARE_FN_RE.finditer(title)}
    return {n.lower() for n in names}


def match_scan(scan: dict[str, Any], findings: list[dict[str, str]]) -> dict[str, Any]:
    queued = scan.get("queued") or []
    mutators = {str(m).lower() for m in scan.get("mutators") or []}
    q_fns = {str(row.get("function") or "").lower() for row in queued}

    rows = []
    hits = 0
    for finding in findings:
        title_ids = _title_idents(finding["title"])
        fn_hits = sorted(title_ids & mutators)
        queued_fn = sorted(set(fn_hits) & q_fns)
        # Title named a real mutator that the top-N queue actually scheduled.
        hit = bool(queued_fn)
        if hit:
            hits += 1
        rows.append(
            {
                "id": finding["id"],
                "sev": finding["sev"],
                "title": finding["title"],
                "verdict": "matched" if hit else "missed",
                "functions_in_finding": fn_hits[:12],
                "queued_functions": queued_fn[:12],
            }
        )
    n = len(findings)
    return {
        "n": n,
        "matched": hits,
        "missed": n - hits,
        "recall": (hits / n) if n else 0.0,
        "findings": rows,
    }


def main(argv: list[str] | None = None) -> int:
    import sys

    args = list(sys.argv[1:] if argv is None else argv)
    if len(args) < 2:
        print("usage: python -m tools.heldout_match SCAN.json REPORT.txt", file=sys.stderr)
        return 2
    scan = json.loads(Path(args[0]).read_text(encoding="utf-8"))
    report = Path(args[1]).read_text(encoding="utf-8")
    findings = parse_findings(report)
    out = match_scan(scan, findings)
    print(json.dumps({"scan": args[0], **{k: out[k] for k in ("n", "matched", "missed", "recall")}}, indent=2))
    Path(args[0]).with_suffix(".match.json").write_text(json.dumps(out, indent=2), encoding="utf-8")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
