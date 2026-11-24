"""
tools/analytics_reference.py (SPEC 4u): the second implementation of the analytics math. Its
helpers match published test values and the shared rounding rule, and the fixtures it writes
for the Swift tests (AnalyticsTests) are current.
"""
import sys
import unittest
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
sys.path.insert(0, str(ROOT))
sys.path.insert(0, str(ROOT / "tools"))

import analytics_reference as ar  # noqa: E402


class TestAnalyticsReference(unittest.TestCase):
    def test_published_vectors(self):
        self.assertEqual(ar.SplitMix64(seed=0).next(), 0xE220A8397B1DCDAF)
        self.assertEqual(ar.fnv1a64(""), 0xCBF29CE484222325)
        self.assertEqual(ar.fnv1a64("a"), 0xAF63DC4C8601EC8C)

    def test_rounding_is_half_up(self):
        self.assertEqual(ar.round_to(0.0625, 3), 0.063)       # round() gives 0.062
        self.assertEqual(ar.round_to(2.5, 0), 3.0)
        self.assertEqual(ar.round_to(-2.5, 0), -2.0)          # half up, toward +infinity
        self.assertEqual(str(ar.round_to(-0.0004, 3)), "0.0")  # never -0.0

    def test_median_mad_quantile(self):
        self.assertIsNone(ar.median([]))
        self.assertEqual(ar.median([4, 1, 3, 2]), 2.5)
        self.assertEqual(ar.mad([1, 1, 1, 50]), 0.0)
        self.assertEqual(ar.quantile([1, 2, 3, 4], 0.5), 2.5)
        self.assertEqual(ar.quantile([1, 2, 3, 4], 1.0), 4)

    def test_draws_stay_in_range(self):
        g = ar.SplitMix64(key="test")
        draws = [g.below(7) for _ in range(2000)]
        self.assertEqual(set(draws), set(range(7)))
        u = ar.SplitMix64(key="test")
        self.assertTrue(all(0 <= u.uniform() < 1 for _ in range(2000)))

    def test_first_day_is_capped(self):
        from datetime import date, timedelta
        t = date(2026, 11, 23)
        self.assertEqual(ar.first_day([], t, 3660), t)
        self.assertEqual(ar.first_day([t + timedelta(days=3)], t, 3660), t, "a future day never starts the input")
        self.assertEqual(ar.first_day([t - timedelta(days=30), t - timedelta(days=2)], t, 3660), t - timedelta(days=30))
        self.assertEqual(ar.first_day([date(1990, 1, 1)], t, 3660), t - timedelta(days=3659))

    def test_fixtures_are_current(self):
        self.assertEqual(ar.check(), [], "run: python3 tools/analytics_reference.py --fixtures")


if __name__ == "__main__":
    unittest.main()
