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


if __name__ == "__main__":
    unittest.main()
