"""Generic G3 sequences for invariant classes. No contest-specific PoCs."""
from __future__ import annotations

import unittest
from pathlib import Path

from tools.g3_sequence import select_strategies, setup_block

ROOT = Path(__file__).resolve().parent.parent


class SequenceSelectionTests(unittest.TestCase):
    def test_settle_shareprice_needs_receipt_and_epoch(self):
        chosen = select_strategies("settle", "sharePrice", "refundable-receipt-in-nav")
        self.assertIn("epoch_advance", chosen)
        self.assertIn("receipt_in_flight", chosen)
        src = setup_block("settle", "sharePrice", "refundable-receipt-in-nav")
        self.assertIn("_queueDeposit", src)
        self.assertIn("_seedReclaimableReceipt", src)

    def test_reconcile_hwm_seeds_residual_and_second_look(self):
        chosen = select_strategies("reconcile", "highWaterMark", "hwm-recap-accounting")
        self.assertIn("unowned_residual", chosen)
        self.assertIn("second_observation", chosen)
        src = setup_block("reconcile", "highWaterMark", "hwm-recap-accounting")
        self.assertIn("_seedUnownedResidual", src)
        self.assertIn("_snapshotHwm", src)

    def test_commit_free_balance_prints_then_snapshots(self):
        chosen = select_strategies("commit", "freeBalance", "delayed-order-optionality")
        self.assertIn("price_then_mutate", chosen)
        src = setup_block("commit", "freeBalance", "delayed-order-optionality")
        self.assertIn("_publishPrice", src)
        self.assertIn("_snapshotFree", src)

    def test_close_emergency_needs_offsetting_pair(self):
        chosen = select_strategies("close", "emergencyMode", "false-emergency-mode")
        self.assertIn("offsetting_pair", chosen)
        src = setup_block("close", "emergencyMode", "false-emergency-mode")
        self.assertIn("_openOffsettingPair", src)

    def test_random_deposit_total_supply_is_overflow_not_hedge(self):
        chosen = select_strategies("deposit", "totalSupply", "share-supply-overflow")
        self.assertIn("supply_headroom", chosen)
        self.assertNotIn("offsetting_pair", chosen)

    def test_sequence_module_has_no_contest_abi(self):
        src = (ROOT / "tools" / "g3_sequence.py").read_text(encoding="utf-8")
        self.assertNotIn("settleLpEpoch", src)
        self.assertNotIn("vpiRebate", src)
        self.assertNotIn("traderClaim", src)
        self.assertNotIn("executeLiquidationBatch", src)
        self.assertNotIn("97591", src)


if __name__ == "__main__":
    unittest.main()
