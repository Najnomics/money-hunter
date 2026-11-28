"""Mechanism classes stay generic: function+class, not a contest ABI."""
from __future__ import annotations

import unittest

from tools.mechanisms import candidate_mechanism, finding_mechanisms, mechanisms_agree


class MechanismTests(unittest.TestCase):
    def test_deposit_shareprice_is_accounting(self):
        self.assertEqual(
            candidate_mechanism("deposit", "sharePrice", "refundable-receipt-in-nav"),
            "accounting_conservation",
        )

    def test_liquidate_collateral_is_liquidation(self):
        self.assertEqual(
            candidate_mechanism("liquidate", "collateral", "", "liquidation-incentive"),
            "liquidation",
        )

    def test_finding_needs_same_class(self):
        text = "Liquidator profit is incorrect; no incentive to liquidate dust."
        self.assertIn("liquidation", finding_mechanisms(text))
        self.assertTrue(mechanisms_agree("liquidation", text))
        self.assertFalse(mechanisms_agree("oracle_price", text))

    def test_function_and_mechanism_required_for_score(self):
        from tools.bench_eval import score_scan

        scan = {
            "mutators": ["deposit", "liquidate"],
            "queued": [
                {
                    "function": "deposit",
                    "var": "sharePrice",
                    "family": "refundable-receipt-in-nav",
                    "template": "reclaimable-mark-in-nav",
                }
            ],
        }
        findings = [
            {
                "id": "H-01",
                "sev": "H",
                "title": "`deposit()` books a reclaimable receipt into share price",
                "body": "NAV conservation breaks when a rebate sits in sharePrice.",
            },
            {
                "id": "H-02",
                "sev": "H",
                "title": "`liquidate()` bonus is wrong",
                "body": "No incentive to liquidate.",
            },
        ]
        out = score_scan(scan, findings)
        self.assertEqual(out["matched"], 1)
        self.assertEqual(out["missed"], 1)
        self.assertEqual(out["findings"][0]["verdict"], "matched")
        self.assertEqual(out["findings"][1]["verdict"], "missed")
        self.assertGreaterEqual(out["false_positives"], 0)

    def test_parse_c4_and_sherlock_headings(self):
        from tools.heldout_match import parse_findings

        c4 = "## [[H-01] `withdraw()` rounding](https://example.invalid/1)\nbody\n"
        items = parse_findings(c4)
        self.assertEqual(items[0]["id"], "H-01")
        self.assertIn("withdraw", items[0]["title"])
        sherlock = "# Issue M-2: `liquidate()` bonus is skipped\n"
        items = parse_findings(sherlock)
        self.assertEqual(items[0]["id"], "M-2")
        self.assertEqual(items[0]["sev"], "M")


if __name__ == "__main__":
    unittest.main()
