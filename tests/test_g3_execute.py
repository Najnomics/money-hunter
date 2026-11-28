"""execute_queued_g3 requires execute=true; exact tests only on family fixtures."""
from __future__ import annotations

import tempfile
import unittest
from pathlib import Path

from runtime import ToolError
from schemas.phase5 import ExecuteQueuedInput
from tests.helpers import make_ctx
from tools.g3_harness import run_distinguishing
from tools.phase5_sandbox import execute_queued_g3

execute_queued_g3 = execute_queued_g3.handler


class ExecuteQueuedG3Tests(unittest.TestCase):
    def test_execute_false_is_rejected(self):
        with tempfile.TemporaryDirectory() as tmp:
            ctx = make_ctx(Path(tmp))
            with self.assertRaises(ToolError):
                execute_queued_g3(ctx, ExecuteQueuedInput(execute=False))

    def test_random_pair_without_exact_test_is_inconclusive(self):
        result = run_distinguishing(
            family="share-supply-overflow",
            function="harvestRewards",
            var="accruedIndex",
        )
        self.assertFalse(result["ok"])
        self.assertTrue(result.get("inconclusive"), msg=result)

    def test_family_fallback_does_not_pass_unrelated_pair(self):
        result = run_distinguishing(
            family="refundable-receipt-in-nav",
            function="finalizeConfig",
            var="highWaterMark",
        )
        self.assertFalse(result["ok"])
        self.assertTrue(result.get("inconclusive"), msg=result)

    def test_known_family_fixture_is_not_inconclusive(self):
        result = run_distinguishing(
            family="share-supply-overflow",
            function="convertToShares",
            var="totalSupply",
        )
        if result.get("stderr") and "forge not found" in result["stderr"]:
            self.skipTest("forge not installed")
        self.assertFalse(result.get("inconclusive"), msg=result)
        self.assertTrue(result["ok"], msg=result)


if __name__ == "__main__":
    unittest.main()
