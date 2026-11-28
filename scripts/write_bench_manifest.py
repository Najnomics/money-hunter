#!/usr/bin/env python3
"""Write bench/manifest.json. Contest metadata only; no finding bodies."""
from __future__ import annotations

import hashlib
import json
from pathlib import Path

# Previously-read reports from EVAL-HELDOUT.md must not land in held-out test.
PRIOR_READ = {
    "2024-06-size",
    "2024-07-reserve",
    "2024-04-dyad",
    "2023-10-nextgen",
}
# Accidental 80-byte title peeks while probing fetch URLs. Keep them out of test.
PEEKED_TITLES = {
    "2025-06-superfluid-locker-system",
    "2025-07-cap",
    "2025-05-yearn-ybold",
    "2025-02-yieldoor",
}
BLOCK_TEST = PRIOR_READ | PEEKED_TITLES

SEED = [
    ("code4rena", "2024-06-size", "lending", "https://github.com/code-423n4/2024-06-size", "https://raw.githubusercontent.com/code-423n4/2024-06-size-findings/main/report.md"),
    ("code4rena", "2024-07-reserve", "stablecoin", "https://github.com/code-423n4/2024-07-reserve", "https://code4rena.com/reports/2024-07-reserve"),
    ("code4rena", "2024-04-dyad", "cdp", "https://github.com/code-423n4/2024-04-dyad", "https://code4rena.com/reports/2024-04-dyad"),
    ("code4rena", "2023-10-nextgen", "nft", "https://github.com/code-423n4/2023-10-nextgen", "https://code4rena.com/reports/2023-10-nextgen"),
    ("code4rena", "2023-11-kelp", "lst", "https://github.com/code-423n4/2023-11-kelp", "https://code4rena.com/reports/2023-11-kelp"),
    ("code4rena", "2024-02-wise-lending", "lending", "https://github.com/code-423n4/2024-02-wise-lending", "https://code4rena.com/reports/2024-02-wise-lending"),
    ("code4rena", "2023-12-ethereumcreditguild", "lending", "https://github.com/code-423n4/2023-12-ethereumcreditguild", "https://code4rena.com/reports/2023-12-ethereumcreditguild"),
    ("code4rena", "2024-03-revert-lend", "lending", "https://github.com/code-423n4/2024-03-revert-lend", "https://code4rena.com/reports/2024-03-revert-lend"),
    ("code4rena", "2023-08-dopex", "options", "https://github.com/code-423n4/2023-08-dopex", "https://code4rena.com/reports/2023-08-dopex"),
    ("code4rena", "2023-07-lens", "social", "https://github.com/code-423n4/2023-07-lens", "https://code4rena.com/reports/2023-07-lens"),
    ("code4rena", "2024-04-noya", "vault", "https://github.com/code-423n4/2024-04-noya", "https://code4rena.com/reports/2024-04-noya"),
    ("code4rena", "2023-09-maia", "crosschain", "https://github.com/code-423n4/2023-09-maia", "https://code4rena.com/reports/2023-09-maia"),
    ("code4rena", "2023-10-ens", "identity", "https://github.com/code-423n4/2023-10-ens", "https://code4rena.com/reports/2023-10-ens"),
    ("code4rena", "2024-01-curves", "socialfi", "https://github.com/code-423n4/2024-01-curves", "https://code4rena.com/reports/2024-01-curves"),
    ("code4rena", "2023-06-lybra", "lst", "https://github.com/code-423n4/2023-06-lybra", "https://code4rena.com/reports/2023-06-lybra"),
    ("code4rena", "2023-07-pooltogether", "lottery", "https://github.com/code-423n4/2023-07-pooltogether", "https://code4rena.com/reports/2023-07-pooltogether"),
    ("code4rena", "2024-02-hydradx", "dex", "https://github.com/code-423n4/2024-02-hydradx", "https://code4rena.com/reports/2024-02-hydradx"),
    ("code4rena", "2024-05-munchables", "nft", "https://github.com/code-423n4/2024-05-munchables", "https://code4rena.com/reports/2024-05-munchables"),
    ("code4rena", "2023-04-rubicon", "dex", "https://github.com/code-423n4/2023-04-rubicon", "https://code4rena.com/reports/2023-04-rubicon"),
    ("code4rena", "2024-06-thorchain", "crosschain", "https://github.com/code-423n4/2024-06-thorchain", "https://code4rena.com/reports/2024-06-thorchain"),
    ("code4rena", "2023-08-goodentry", "perps", "https://github.com/code-423n4/2023-08-goodentry", "https://code4rena.com/reports/2023-08-goodentry"),
    ("code4rena", "2023-12-revolutionprotocol", "dao", "https://github.com/code-423n4/2023-12-revolutionprotocol", "https://code4rena.com/reports/2023-12-revolutionprotocol"),
    ("code4rena", "2023-08-verwa", "options", "https://github.com/code-423n4/2023-08-verwa", "https://code4rena.com/reports/2023-08-verwa"),
    ("code4rena", "2024-05-bakerfi", "vault", "https://github.com/code-423n4/2024-05-bakerfi", "https://code4rena.com/reports/2024-05-bakerfi"),
    ("code4rena", "2024-03-pooltogether", "lottery", "https://github.com/code-423n4/2024-03-pooltogether", "https://code4rena.com/reports/2024-03-pooltogether"),
    ("code4rena", "2023-04-caviar", "nft", "https://github.com/code-423n4/2023-04-caviar", "https://code4rena.com/reports/2023-04-caviar"),
    ("code4rena", "2024-08-superposition", "dex", "https://github.com/code-423n4/2024-08-superposition", "https://code4rena.com/reports/2024-08-superposition"),
    ("code4rena", "2023-05-juicebox", "dao", "https://github.com/code-423n4/2023-05-juicebox", "https://raw.githubusercontent.com/code-423n4/2023-05-juicebox-findings/main/report.md"),
    ("code4rena", "2024-07-loopfi", "lending", "https://github.com/code-423n4/2024-07-loopfi", "https://raw.githubusercontent.com/code-423n4/2024-07-loopfi-findings/main/report.md"),
    ("code4rena", "2024-04-renzo", "lst", "https://github.com/code-423n4/2024-04-renzo", "https://raw.githubusercontent.com/code-423n4/2024-04-renzo-findings/main/report.md"),
    ("code4rena", "2023-09-centrifuge", "rwa", "https://github.com/code-423n4/2023-09-centrifuge", "https://raw.githubusercontent.com/code-423n4/2023-09-centrifuge-findings/main/report.md"),
    ("sherlock", "2024-12-plaza-finance", "yield", "https://github.com/sherlock-audit/2024-12-plaza-finance", "https://github.com/sherlock-audit/2024-12-plaza-finance-judging"),
    ("sherlock", "2025-05-yearn-ybold", "vault", "https://github.com/sherlock-audit/2025-05-yearn-ybold", "https://github.com/sherlock-audit/2025-05-yearn-ybold-judging"),
    ("sherlock", "2025-04-burve", "dex", "https://github.com/sherlock-audit/2025-04-burve", "https://github.com/sherlock-audit/2025-04-burve-judging"),
    ("sherlock", "2025-07-mellow-flexible-vaults", "vault", "https://github.com/sherlock-audit/2025-07-mellow-flexible-vaults", "https://github.com/sherlock-audit/2025-07-mellow-flexible-vaults-judging"),
    ("sherlock", "2025-06-notional-exponent", "lending", "https://github.com/sherlock-audit/2025-06-notional-exponent", "https://github.com/sherlock-audit/2025-06-notional-exponent-judging"),
    ("sherlock", "2025-05-dodo-cross-chain-dex", "dex", "https://github.com/sherlock-audit/2025-05-dodo-cross-chain-dex", "https://github.com/sherlock-audit/2025-05-dodo-cross-chain-dex-judging"),
    ("sherlock", "2025-07-cap", "stablecoin", "https://github.com/sherlock-audit/2025-07-cap", "https://github.com/sherlock-audit/2025-07-cap-judging"),
    ("sherlock", "2025-02-yieldoor", "yield", "https://github.com/sherlock-audit/2025-02-yieldoor", "https://github.com/sherlock-audit/2025-02-yieldoor-judging"),
    ("sherlock", "2025-06-superfluid-locker-system", "streaming", "https://github.com/sherlock-audit/2025-06-superfluid-locker-system", "https://github.com/sherlock-audit/2025-06-superfluid-locker-system-judging"),
]


def _digest(contest_id: str) -> str:
    return hashlib.sha256(f"money-hunter-bench-v1:{contest_id}".encode()).hexdigest()


def _findings_url(platform: str, cid: str) -> str:
    if platform == "code4rena":
        return f"https://raw.githubusercontent.com/code-423n4/{cid}-findings/main/report.md"
    return f"https://raw.githubusercontent.com/sherlock-audit/{cid}-judging/main/README.md"


def main() -> None:
    import subprocess

    rows = []
    for platform, cid, kind, repo, _legacy_url in SEED:
        proc = subprocess.run(["git", "ls-remote", repo, "HEAD"], capture_output=True, text=True, timeout=30)
        commit = (proc.stdout.split() or [""])[0][:40]
        if proc.returncode != 0 or len(commit) != 40:
            raise SystemExit(f"missing pin for {cid}")
        rows.append(
            {
                "id": cid,
                "platform": platform,
                "kind": kind,
                "repo": repo,
                "commit": commit,
                "findings_url": _findings_url(platform, cid),
                "findings_fetched": False,
            }
        )
    assert len(rows) == 40, len(rows)
    ordered = sorted(rows, key=lambda r: _digest(r["id"]))
    for i, row in enumerate(ordered):
        if i < 25:
            row["split"] = "train"
        elif i < 30:
            row["split"] = "validation"
        else:
            row["split"] = "test"
    # Keep already-read / accidentally-peeked reports out of held-out.
    train = [r for r in ordered if r["split"] == "train"]
    test = [r for r in ordered if r["split"] == "test"]
    for row in list(test):
        if row["id"] not in BLOCK_TEST:
            continue
        swap = next(t for t in train if t["id"] not in BLOCK_TEST)
        row["split"], swap["split"] = "train", "test"
        why = "EVAL-HELDOUT.md" if row["id"] in PRIOR_READ else "title peek during URL probe"
        row["split_note"] = f"moved from test: {why}"
        swap["split_note"] = f"moved from train to keep {row['id']} out of held-out"
        train = [r for r in ordered if r["split"] == "train"]
        test = [r for r in ordered if r["split"] == "test"]
    payload = {
        "version": 1,
        "split_seed": "money-hunter-bench-v1",
        "exclude": ["plether"],
        "notes": "No Cantina contests: no public cloneable pre-audit repo plus published High/Medium markdown.",
        "counts": {
            "train": sum(1 for r in ordered if r["split"] == "train"),
            "validation": sum(1 for r in ordered if r["split"] == "validation"),
            "test": sum(1 for r in ordered if r["split"] == "test"),
        },
        "contests": ordered,
    }
    dest = Path(__file__).resolve().parent.parent / "bench" / "manifest.json"
    dest.write_text(json.dumps(payload, indent=2) + "\n", encoding="utf-8")
    print(json.dumps(payload["counts"]))


if __name__ == "__main__":
    main()
