"""
Unit Tests for macOS Focus Mode and Curve Check Simulation.
"""
import _sandbox  # noqa: F401  (temporary data folder and fixed time zone)

import unittest
from core.focus import set_macos_focus_mode
from core.curve_check import simulate_full_season_curve, run_all_paces


class TestFocusAndCurveCheck(unittest.TestCase):
    def test_focus_mode_toggle_graceful(self):
        """
        Verify that set_macos_focus_mode executes without unhandled exceptions.
        """
        res_on = set_macos_focus_mode(True)
        self.assertIn("success", res_on)
        self.assertTrue(res_on["focus_enabled"])

        res_off = set_macos_focus_mode(False)
        self.assertIn("success", res_off)
        self.assertFalse(res_off["focus_enabled"])

    def test_curve_check_all_paces_run(self):
        """
        Verify that the Section 4m curve check simulation executes for all paces.
        """
        results = run_all_paces()
        self.assertEqual(len(results), 8)

        # Higher wins/week should earn strictly more LP
        lps = [r["total_lp"] for r in results]
        self.assertEqual(lps, sorted(lps))

        # 14 wins/week (2 per day) reaches the top: Grandmaster or Challenger
        challenger_res = next(r for r in results if r["wins_per_week"] == 14)
        self.assertIn(challenger_res["tier"], ["Grandmaster", "Challenger"])


if __name__ == "__main__":
    unittest.main()
