"""Finding-level bench runner. Does not fetch held-out reports."""
from __future__ import annotations

import json
import os
import re
import subprocess
import urllib.request
from pathlib import Path
from typing import Any

from tools.heldout_match import IDENT_RE, BARE_FN_RE, parse_findings
from tools.heldout_scan import scan_root
from tools.mechanisms import candidate_mechanism, finding_mechanisms

ROOT = Path(__file__).resolve().parent.parent
MANIFEST = ROOT / "bench" / "manifest.json"
CACHE = Path(os.environ.get("APEX_BENCH_CACHE", "/tmp/bench-cache"))
REPOS = Path(os.environ.get("APEX_BENCH_REPOS", "/tmp/bench-repos"))

SHERLOCK_HEADING = re.compile(r"^#{1,3}\s+\**\s*(High|Medium|H|M)\s*[:\-]\s*(.+)$", re.I)


def load_manifest() -> dict[str, Any]:
    return json.loads(MANIFEST.read_text(encoding="utf-8"))


def contests_for(split: str) -> list[dict[str, Any]]:
    data = load_manifest()
    if split == "train+validation":
        allow = {"train", "validation"}
        return [c for c in data["contests"] if c["split"] in allow]
    return [c for c in data["contests"] if c["split"] == split]


def clone_contest(row: dict[str, Any]) -> Path:
    dest = REPOS / row["id"]
    dest.parent.mkdir(parents=True, exist_ok=True)
    env = {**os.environ, "GIT_LFS_SKIP_SMUDGE": "1"}
    if not (dest / ".git").exists():
        subprocess.run(
            ["git", "clone", "--depth", "1", row["repo"], str(dest)],
            check=True,
            timeout=180,
            env=env,
        )
    head = subprocess.run(
        ["git", "rev-parse", "HEAD"],
        cwd=dest,
        capture_output=True,
        text=True,
        check=True,
    ).stdout.strip()
    if head != row["commit"]:
        subprocess.run(["git", "fetch", "--depth", "1", "origin", row["commit"]], cwd=dest, timeout=180)
        subprocess.run(["git", "checkout", row["commit"]], cwd=dest, check=False, timeout=60)
    return dest


def _download(url: str) -> str:
    req = urllib.request.Request(url, headers={"User-Agent": "money-hunter-bench"})
    with urllib.request.urlopen(req, timeout=60) as resp:
        return resp.read().decode("utf-8", errors="replace")


def _candidate_urls(row: dict[str, Any]) -> list[str]:
    cid = row["id"]
    urls = [row["findings_url"]]
    if row.get("platform") == "code4rena":
        urls.append(f"https://raw.githubusercontent.com/code-423n4/{cid}-findings/main/report.md")
    else:
        urls.append(f"https://raw.githubusercontent.com/sherlock-audit/{cid}-judging/main/README.md")
    # unique preserve order
    seen: set[str] = set()
    out: list[str] = []
    for url in urls:
        if url in seen:
            continue
        seen.add(url)
        out.append(url)
    return out


def fetch_findings(row: dict[str, Any], *, allow_test: bool) -> list[dict[str, str]]:
    if row["split"] == "test" and not allow_test:
        raise RuntimeError(f"refusing to fetch held-out findings for {row['id']}")
    CACHE.mkdir(parents=True, exist_ok=True)
    path = CACHE / f"{row['id']}.md"
    text = path.read_text(encoding="utf-8") if path.exists() else ""
    if text.lstrip()[:15].lower().startswith("<!doctype html") or text.lstrip().startswith("<html"):
        text = ""
    if not text:
        last_err: Exception | None = None
        for url in _candidate_urls(row):
            try:
                blob = _download(url)
            except Exception as exc:  # noqa: BLE001 — try next published URL
                last_err = exc
                continue
            if blob.lstrip()[:15].lower().startswith("<!doctype html"):
                last_err = RuntimeError(f"html page at {url}")
                continue
            text = blob
            break
        if not text:
            raise RuntimeError(f"could not fetch findings for {row['id']}: {last_err}")
        path.write_text(text, encoding="utf-8")
    items = parse_findings(text)
    if items:
        return items
    # Sherlock judging pages / markdown dumps.
    alt: list[dict[str, str]] = []
    for line in text.splitlines():
        match = SHERLOCK_HEADING.match(line.strip())
        if not match:
            continue
        sev = match.group(1)[0].upper()
        if sev not in {"H", "M"}:
            continue
        alt.append(
            {
                "id": f"{sev}-{len(alt)+1:02d}",
                "sev": sev,
                "title": match.group(2).strip(),
                "body": "",
            }
        )
    return alt


def _finding_functions(finding: dict[str, str], mutators: set[str]) -> set[str]:
    title = finding.get("title") or ""
    names = {m.group(1).lower() for m in IDENT_RE.finditer(title)}
    names |= {m.group(1).lower() for m in BARE_FN_RE.finditer(title)}
    names &= mutators
    if names:
        return names
    # Title names an ABI mutator as a whole token (`withdraw`, not `executeWithdraw`).
    titled: set[str] = set()
    for fn in mutators:
        if len(fn) < 4:
            continue
        if re.search(rf"\b{re.escape(fn)}\b", title, re.I):
            titled.add(fn)
    if titled:
        return titled
    body = (finding.get("body") or "")[:4000]
    names = {m.group(1).lower() for m in IDENT_RE.finditer(body)}
    names |= {m.group(1).lower() for m in BARE_FN_RE.finditer(body)}
    return names & mutators


def score_scan(scan: dict[str, Any], findings: list[dict[str, str]]) -> dict[str, Any]:
    mutators = {str(m).lower() for m in scan.get("mutators") or []}
    candidates: list[dict[str, Any]] = []
    seen: set[tuple[str, str]] = set()
    for row in scan.get("queued") or []:
        fn = str(row.get("function") or "")
        var = str(row.get("var") or "")
        family = str(row.get("family") or "")
        template = str(row.get("template") or "")
        mech = candidate_mechanism(fn, var, family, template)
        key = (fn.lower(), mech)
        if not fn or key in seen:
            continue
        seen.add(key)
        candidates.append(
            {
                "function": fn,
                "var": var,
                "family": family,
                "template": template,
                "mechanism": mech,
            }
        )

    matched_keys: set[tuple[str, str]] = set()
    rows = []
    hits = 0
    for finding in findings:
        blob = f"{finding.get('title','')}\n{finding.get('body','')}"
        fns = _finding_functions(finding, mutators)
        mechs = finding_mechanisms(blob)
        hit_cand = None
        for cand in candidates:
            if cand["function"].lower() not in fns:
                continue
            if not cand["mechanism"] or cand["mechanism"] not in mechs:
                continue
            hit_cand = cand
            matched_keys.add((cand["function"].lower(), cand["mechanism"]))
            break
        if hit_cand:
            hits += 1
        rows.append(
            {
                "id": finding.get("id"),
                "sev": finding.get("sev"),
                "title": finding.get("title"),
                "verdict": "matched" if hit_cand else "missed",
                "functions": sorted(fns),
                "mechanisms": sorted(mechs),
                "matched_function": (hit_cand or {}).get("function"),
                "matched_mechanism": (hit_cand or {}).get("mechanism"),
                "executed_confirmed": False,
            }
        )
    fps = [
        c
        for c in candidates
        if (c["function"].lower(), c["mechanism"]) not in matched_keys
    ]
    n = len(findings)
    return {
        "n": n,
        "matched": hits,
        "missed": n - hits,
        "recall": (hits / n) if n else 0.0,
        "false_positives": len(fps),
        "executed_confirmed": 0,
        "findings": rows,
        "fp_examples": fps[:12],
        "candidates": len(candidates),
    }


def run_split(split: str, *, mode: str, allow_test: bool = False) -> dict[str, Any]:
    if split == "test" and not allow_test:
        rows = contests_for("test")
        return {
            "split": "test",
            "mode": mode,
            "held_out_unfetched": True,
            "contests": [c["id"] for c in rows],
        }
    results = []
    totals = {"n": 0, "matched": 0, "false_positives": 0}
    for row in contests_for(split):
        try:
            repo = clone_contest(row)
            scan = scan_root(repo, top_n=120, mode=mode)
            findings = fetch_findings(row, allow_test=allow_test)
            scored = score_scan(scan, findings)
        except Exception as exc:  # noqa: BLE001 — keep the rest of the split
            scored = {
                "n": 0,
                "matched": 0,
                "missed": 0,
                "recall": 0.0,
                "false_positives": 0,
                "executed_confirmed": 0,
                "error": str(exc),
                "findings": [],
                "fp_examples": [],
                "candidates": 0,
            }
        scored["id"] = row["id"]
        scored["kind"] = row["kind"]
        scored["split"] = row["split"]
        results.append(scored)
        totals["n"] += scored["n"]
        totals["matched"] += scored["matched"]
        totals["false_positives"] += scored["false_positives"]
    n = totals["n"]
    return {
        "split": split,
        "mode": mode,
        "n": n,
        "matched": totals["matched"],
        "missed": n - totals["matched"],
        "recall": (totals["matched"] / n) if n else 0.0,
        "false_positives": totals["false_positives"],
        "executed_confirmed": 0,
        "contests": results,
    }


def main(argv: list[str] | None = None) -> int:
    import sys

    args = list(sys.argv[1:] if argv is None else argv)
    split = args[0] if args else "train"
    mode = "cleaned"
    allow_test = False
    out: Path | None = None
    i = 1
    while i < len(args):
        if args[i] == "--baseline":
            mode = "baseline"
            i += 1
            continue
        if args[i] == "--allow-test":
            allow_test = True
            i += 1
            continue
        if args[i] == "--out" and i + 1 < len(args):
            out = Path(args[i + 1])
            i += 2
            continue
        i += 1
    report = run_split(split, mode=mode, allow_test=allow_test)
    blob = json.dumps(report, indent=2)
    if out:
        out.parent.mkdir(parents=True, exist_ok=True)
        out.write_text(blob, encoding="utf-8")
    print(
        json.dumps(
            {k: report[k] for k in report if k != "contests"},
            indent=2,
        )
    )
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
