"""Harness code must not mention bench contests, pins, or finding catalogs."""
from __future__ import annotations

import json
import unittest
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
MANIFEST = ROOT / "bench" / "manifest.json"
SCAN_DIRS = (
    ROOT / "tools",
    ROOT / "harness" / "g3",
    ROOT / "adapters",
    ROOT / "schemas",
)
SCAN_FILES = (
    ROOT / "SYSTEM_PROMPT.md",
    ROOT / "main.py",
    ROOT / "registry.py",
)


def _harness_text() -> str:
    chunks: list[str] = []
    for path in SCAN_FILES:
        if path.exists():
            chunks.append(path.read_text(encoding="utf-8"))
    for folder in SCAN_DIRS:
        if not folder.exists():
            continue
        for path in folder.rglob("*"):
            if not path.is_file():
                continue
            if path.suffix.lower() not in {".py", ".md", ".sol", ".txt"}:
                continue
            if path.name == "heldout_scan.py" or path.name.startswith("bench_"):
                # Bench runner may name splits, not contests.
                if path.name == "bench_eval.py":
                    continue
            chunks.append(path.read_text(encoding="utf-8", errors="ignore"))
    return "\n".join(chunks)


class NoLeakageTests(unittest.TestCase):
    def test_manifest_contests_are_absent_from_harness(self):
        data = json.loads(MANIFEST.read_text(encoding="utf-8"))
        blob = _harness_text()
        lowered = blob.lower()
        for row in data["contests"]:
            cid = row["id"]
            self.assertNotIn(cid, blob, msg=f"contest id leaked: {cid}")
            self.assertNotIn(row["commit"], blob, msg=f"pin leaked: {row['id']}")
            repo_tail = row["repo"].rstrip("/").split("/")[-1]
            if repo_tail != cid:
                self.assertNotIn(
                    repo_tail.lower(),
                    lowered,
                    msg=f"repo name leaked: {repo_tail}",
                )
        self.assertNotRegex(blob.lower(), r"\bplether\b")

    def test_harness_denies_named_contest_surface_tokens(self):
        """Keep methodology generic: no contest contract/event/role ids."""
        blob = _harness_text().lower()
        denied = (
            "gatewaysend",
            "gatewaycrosschain",
            "gatewaytransfernative",
            "eddytreasurysafe",
            "eddycrosschain",
            "bitcoin_eddy",
            "solana_eddy",
            "dodorouteproxy",
            "dodoapprove",
            "_domixswap",
            "omni-chain-contracts",
            "dodo-cross-chain",
            "d4834a46",
        )
        for token in denied:
            self.assertNotIn(token, blob, msg=f"contest surface leaked: {token}")

    def test_harness_has_no_immunefi_finding_ids(self):
        blob = _harness_text()
        self.assertNotRegex(blob, r"\b99[0-9]{3}\b")
        self.assertNotIn("a82d4fe", blob)


if __name__ == "__main__":
    unittest.main()
