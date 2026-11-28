"""Held-out scanner enumerates pairs from source, never from a finding catalog."""
from __future__ import annotations

import tempfile
import unittest
from pathlib import Path

from tools.heldout_scan import scan_root


VAULT = '''
pragma solidity ^0.8.20;
contract Vault {
    uint256 public totalSupply;
    uint256 public sharePrice;
    uint256 public minDelay;
    function deposit(uint256 assets) public {}
    function redeem(uint256 shares) public {}
    function settle() public {}
    function previewDeposit(uint256 assets) public view returns (uint256) {}
}
'''


class HeldoutScanTests(unittest.TestCase):
    def test_scan_names_vault_pairs_without_injected_contest_vars(self):
        with tempfile.TemporaryDirectory() as tmp:
            root = Path(tmp)
            (root / "src").mkdir()
            (root / "src" / "Vault.sol").write_text(VAULT, encoding="utf-8")
            (root / "test").mkdir()
            (root / "test" / "Vault.t.sol").write_text(
                "contract VaultTest { function test_deposit_fuzz() public {} function harvest() public {} }\n",
                encoding="utf-8",
            )
            report = scan_root(root, top_n=20)
        names = {row["function"] for row in report["queued"]}
        self.assertIn("deposit", names)
        self.assertIn("settle", names)
        self.assertNotIn("previewDeposit", names)
        self.assertNotIn("test_deposit_fuzz", names)
        self.assertNotIn("harvest", names)
        vars_ = set(report["variables"])
        self.assertIn("sharePrice", vars_)
        self.assertIn("minDelay", vars_)
        self.assertNotIn("executionWindowSeconds", vars_)
        self.assertNotIn("minPublishTime", vars_)
        self.assertGreater(report["family_hits"]["refundable-receipt-in-nav"], 0)
        self.assertGreater(report["family_hits"]["share-supply-overflow"], 0)


if __name__ == "__main__":
    unittest.main()
