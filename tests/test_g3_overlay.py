"""Family overlays are token-selected, not finding-specific."""
from __future__ import annotations

import unittest
from pathlib import Path

from tools.g3_overlay import overlay_id

ROOT = Path(__file__).resolve().parent.parent


class OverlaySelectionTests(unittest.TestCase):
    def test_families_get_distinct_overlays(self):
        self.assertEqual(
            overlay_id("settle", "sharePrice", "refundable-receipt-in-nav"),
            "exclude_receipt",
        )
        self.assertEqual(
            overlay_id("assignResidual", "residualAssets", "hwm-recap-accounting"),
            "assign_outstanding",
        )
        self.assertEqual(overlay_id("withdraw", "freeBalance", "delayed-order-optionality"), "min_window")
        self.assertEqual(overlay_id("close", "emergencyMode", "false-emergency-mode"), "margin_backing")
        self.assertEqual(overlay_id("convertToShares", "totalSupply", "share-supply-overflow"), "overflow_headroom")
        self.assertEqual(
            overlay_id("updateOracle", "acceptedPrice", "oracle-staleness-calendar-watermark"),
            "first_tick",
        )

    def test_harness_matches_family_contracts(self):
        src = (ROOT / "tools" / "g3_harness.py").read_text(encoding="utf-8")
        self.assertIn('"--match-contract"', src)
        self.assertNotIn("ApexG3Generated", src)
        self.assertNotIn("test/apex_g3/*", src)
        self.assertIn("No tests found", src)

    def test_overlay_module_has_no_finding_ids_or_contest_files(self):
        src = (ROOT / "tools" / "g3_overlay.py").read_text(encoding="utf-8")
        for finding in ("97591", "98209", "98854", "97590", "99136", "97906"):
            self.assertNotIn(finding, src)
        self.assertNotIn("PletherOracle", src)
        self.assertNotIn("HousePool", src)
        self.assertNotIn("CfdEngine", src)

    def test_request_redeem_uses_controller_overlay(self):
        self.assertEqual(
            overlay_id("requestRedeem", "sharePrice", "refundable-receipt-in-nav"),
            "redeem_controller",
        )


if __name__ == "__main__":
    unittest.main()
