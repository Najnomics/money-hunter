"""Generic G3 PoC generator: strategies in, finding ids out."""
from __future__ import annotations

import unittest
from pathlib import Path

from tools.g3_poc_generator import render_file, render_test

ROOT = Path(__file__).resolve().parent.parent
GEN = ROOT / "tools" / "g3_poc_generator.py"


class G3PocGeneratorTests(unittest.TestCase):
    def test_settle_shareprice_emits_receipt_strategy(self):
        src = render_test("settle", "sharePrice", "refundable-receipt-in-nav")
        self.assertIn("function test_attack_settle_sharePrice", src)
        self.assertIn("receipt_in_flight", src)
        self.assertIn("_seedReclaimableReceipt", src)
        self.assertIn("_navMovedWithReceipt", src)

    def test_assign_residual_emits_hwm_strategies(self):
        src = render_test("assignResidual", "residualAssets", "hwm-recap-accounting")
        self.assertIn("_seedUnownedResidual", src)
        self.assertIn("_cohortMiscredited", src)

    def test_commit_window_uses_price_then_mutate(self):
        src = render_test("commit", "executionWindow", "delayed-order-optionality")
        self.assertIn("price_then_mutate", src)
        self.assertIn("_publishPrice", src)

    def test_close_emergency_uses_offsetting_pair(self):
        src = render_test("close", "emergencyMode", "false-emergency-mode")
        self.assertIn("offsetting_pair", src)
        self.assertIn("_openOffsettingPair", src)

    def test_generator_source_has_no_finding_ids_or_contest_abi(self):
        src = GEN.read_text(encoding="utf-8")
        for finding in ("97591", "98209", "98854", "97590", "99136", "97906"):
            self.assertNotIn(finding, src)
        self.assertNotIn("@plether", src)
        self.assertNotIn("CfdTypes", src)
        self.assertNotIn("findings/plether-key", src)
        self.assertNotIn("settleLpEpoch", src)

    def test_render_file_dedupes_same_pair(self):
        src = render_file(
            [
                ("settle", "sharePrice", "refundable-receipt-in-nav"),
                ("settle", "sharePrice", "refundable-receipt-in-nav"),
            ]
        )
        self.assertEqual(src.count("function test_attack_settle_sharePrice"), 1)

    def test_deposit_total_supply_uses_overflow_family(self):
        src = render_test("deposit", "totalSupply", "share-supply-overflow")
        self.assertIn("supply_headroom", src)
        self.assertIn("_froze", src)


if __name__ == "__main__":
    unittest.main()
