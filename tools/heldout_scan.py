"""Deterministic held-out scan: surfaces × value vars × family templates.

This is the harness run that does not need an LLM and does not read findings.
It walks Solidity (and similar) sources, enumerates public mutators and
value-bearing state, names pair templates, and emits hypotheses JSON.
"""
from __future__ import annotations

import json
import re
from pathlib import Path
from typing import Any, Iterable

from tools.pair_templates import match_pair_template
from tools.protocol_families import PROTOCOL_FAMILIES
from tools.hypothesis_seed import (
    HIGH_EV_MUTATOR_RE,
    VALUE_BEARING_RE,
    is_delay_bound_name,
    is_public_mutator,
    pair_rank,
)

FN_RE = re.compile(
    r"function\s+([A-Za-z_]\w*)\s*\([^;{]*\)\s*(?:external|public|internal|private|view|pure|payable|\s)*",
    re.M,
)
STORAGE_RE = re.compile(
    r"(?:mapping\s*\([^;{]+\)\s*|\b(?:uint256|int256|uint128|uint64|uint32|int128|bool|address)\b)\s+"
    r"(?:(?:public|internal|private|constant|immutable)\s+)*([A-Za-z_]\w*)",
)
SKIP_DIR = {
    ".git", "lib", "node_modules", "out", "cache", "artifacts", "broadcast", ".apex",
    "test", "tests", "script", "scripts", "mock", "mocks", "forge-std",
}


def iter_source(root: Path, exts: tuple[str, ...] = (".sol", ".vy")) -> Iterable[Path]:
    for path in root.rglob("*"):
        if not path.is_file() or path.suffix not in exts:
            continue
        if any(part in SKIP_DIR for part in path.parts):
            continue
        yield path


def extract_functions(text: str) -> list[str]:
    names: list[str] = []
    seen: set[str] = set()
    for match in FN_RE.finditer(text):
        name = match.group(1)
        if name.lower() in seen:
            continue
        if name.lower().startswith("test"):
            continue
        seen.add(name.lower())
        names.append(name)
    return names


def extract_vars(text: str) -> list[str]:
    names: list[str] = []
    seen: set[str] = set()
    for match in STORAGE_RE.finditer(text):
        name = match.group(1)
        if name.lower() in seen:
            continue
        if not VALUE_BEARING_RE.search(name) and not is_delay_bound_name(name):
            continue
        seen.add(name.lower())
        names.append(name)
    return names


def scan_root(root: Path, top_n: int = 80, mode: str = "cleaned") -> dict[str, Any]:
    root = Path(root).resolve()
    mutators: list[dict] = []
    variables: list[str] = []
    seen_fn: set[str] = set()
    seen_var: set[str] = set()
    files = 0
    for path in iter_source(root):
        files += 1
        text = path.read_text(encoding="utf-8", errors="ignore")
        for name in extract_functions(text):
            surface = {"name": name, "file": str(path.relative_to(root)), "kind": "function", "entry": True}
            if not is_public_mutator(surface):
                continue
            key = name.lower()
            if key in seen_fn:
                continue
            seen_fn.add(key)
            mutators.append(surface)
        for name in extract_vars(text):
            if name.lower() in seen_var:
                continue
            seen_var.add(name.lower())
            variables.append(name)

    pairs: list[dict[str, Any]] = []
    for surface in mutators:
        fn = surface["name"]
        for var in variables:
            template = None if mode == "baseline" else match_pair_template(fn, var)
            family = template.family if template else ""
            rank = pair_rank(fn, var, surface)
            if mode == "baseline":
                if not HIGH_EV_MUTATOR_RE.search(fn):
                    continue
            elif not template and not HIGH_EV_MUTATOR_RE.search(fn):
                continue
            pairs.append(
                {
                    "function": fn,
                    "var": var,
                    "family": family,
                    "template": template.id if template else "",
                    "rank": rank,
                    "file": surface.get("file"),
                }
            )
    pairs.sort(key=lambda row: -int(row["rank"]))
    queued = []
    per_fn: dict[str, int] = {}
    for row in pairs:
        fn = str(row["function"]).lower()
        if per_fn.get(fn, 0) >= 2:
            continue
        per_fn[fn] = per_fn.get(fn, 0) + 1
        queued.append(row)
        if len(queued) >= top_n:
            break

    family_hits: dict[str, int] = {fam.id: 0 for fam in PROTOCOL_FAMILIES}
    for row in queued:
        if row["family"] in family_hits:
            family_hits[row["family"]] += 1

    return {
        "root": str(root),
        "mode": mode,
        "files": files,
        "mutators": [m["name"] for m in mutators],
        "variables": variables,
        "pairs_total": len(pairs),
        "queued": queued,
        "family_hits": family_hits,
    }


def main(argv: list[str] | None = None) -> int:
    import sys

    args = list(sys.argv[1:] if argv is None else argv)
    if not args:
        print("usage: python -m tools.heldout_scan ROOT [--top N] [--out FILE]", file=sys.stderr)
        return 2
    root = Path(args[0])
    top_n = 80
    out: Path | None = None
    mode = "cleaned"
    i = 1
    while i < len(args):
        if args[i] == "--top" and i + 1 < len(args):
            top_n = int(args[i + 1])
            i += 2
            continue
        if args[i] == "--out" and i + 1 < len(args):
            out = Path(args[i + 1])
            i += 2
            continue
        if args[i] == "--baseline":
            mode = "baseline"
            i += 1
            continue
        i += 1
    report = scan_root(root, top_n=top_n, mode=mode)
    blob = json.dumps(report, indent=2)
    if out:
        out.write_text(blob, encoding="utf-8")
    else:
        print(blob)
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
