"""G3 tests run family fixtures, not a named contest ABI."""
from __future__ import annotations

import unittest
from pathlib import Path

from tools.g3_harness import harness_root, run_distinguishing

ROOT = Path(__file__).resolve().parent.parent


class G3FalsifyTests(unittest.TestCase):
    def test_default_harness_is_family_fixtures(self):
        src = "\n".join(p.read_text(encoding="utf-8") for p in (harness_root() / "test").glob("*.sol"))
        self.assertIn("reclaimable receipt", src.lower())
        self.assertNotIn("@plether/", src)
        self.assertNotIn("CfdTypes", src)
        self.assertNotIn("settleLpEpoch", src)

    def test_archive_is_disconnected(self):
        harness = (ROOT / "tools" / "g3_harness.py").read_text(encoding="utf-8")
        self.assertNotIn("g3_plether", harness)
        self.assertNotIn("NAMED_OPEN", harness)

    def test_random_pairs_are_inconclusive(self):
        pairs = (
            ("harvestRewards", "accruedIndex"),
            ("finalizeConfig", "highWaterMark"),
            ("approve", "sharePrice"),
        )
        for fn, var in pairs:
            with self.subTest(fn=fn, var=var):
                result = run_distinguishing(family="share-supply-overflow", function=fn, var=var)
                self.assertFalse(result["ok"])
                self.assertTrue(result.get("inconclusive"), msg=result)


if __name__ == "__main__":
    unittest.main()
