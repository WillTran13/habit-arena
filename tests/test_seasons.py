import _sandbox  # noqa: F401  (temporary data folder and fixed time zone)
import unittest
from datetime import date
import sys
from pathlib import Path

sys.path.insert(0, str(Path(__file__).parent.parent))

from core.scoring import load_rules
from core.seasons import get_season_for_date, calculate_season_reset, simulate_season


class TestSeasonsAndResets(unittest.TestCase):
    def test_season_themes_and_boundaries(self):
        """
        Season 1: Jan 1 - Apr 30 (Dawn)
        Season 2: May 1 - Aug 31 (Zenith)
        Season 3: Sep 1 - Dec 31 (Dusk)
        """
        s1 = get_season_for_date(date(2026, 2, 15))
        self.assertEqual(s1.season_number, 1)
        self.assertEqual(s1.theme, "Dawn")

        s2 = get_season_for_date(date(2026, 6, 20))
        self.assertEqual(s2.season_number, 2)
        self.assertEqual(s2.theme, "Zenith")

        s3 = get_season_for_date(date(2026, 11, 19))
        self.assertEqual(s3.season_number, 3)
        self.assertEqual(s3.theme, "Dusk")

    def test_season_reset_active_light_inactive(self):
        """
        Active (4-8 weeks): 60% of LP, at most the Emerald IV start.
        Light (1-3 weeks): 30% of LP. Inactive (0 weeks): 0 LP.
        Thresholds come from config/rules.json.
        """
        from core.scoring import tier_table
        tiers = {t["name"]: t["start_lp"] for t in tier_table("standard")}
        final = int(tiers["Diamond"] * 1.1)

        res_active = calculate_season_reset(final_lp=final, weeks_met_in_last_8=6)
        self.assertEqual(res_active.activity_level, "active")
        self.assertEqual(res_active.new_season_lp, min(int(final * 0.6), tiers["Emerald"]))
        self.assertEqual(res_active.placements_remaining, 5)

        res_capped = calculate_season_reset(final_lp=tiers["Grandmaster"], weeks_met_in_last_8=8)
        self.assertEqual(res_capped.new_season_lp, tiers["Emerald"])
        self.assertEqual(res_capped.new_rank.display_name, "Emerald IV")

        res_light = calculate_season_reset(final_lp=final, weeks_met_in_last_8=2)
        self.assertEqual(res_light.activity_level, "light")
        self.assertEqual(res_light.new_season_lp, int(final * 0.3))

        res_inact = calculate_season_reset(final_lp=final, weeks_met_in_last_8=0)
        self.assertEqual(res_inact.activity_level, "inactive")
        self.assertEqual(res_inact.new_season_lp, 0)
        self.assertEqual(res_inact.new_rank.tier, "Iron")

    def test_yearly_reset_jan_1(self):
        """Yearly reset: capped at the lower of 25% of final LP and the Gold IV start."""
        from core.scoring import tier_table
        gold = next(t for t in tier_table("standard") if t["name"] == "Gold")["start_lp"]
        res_yearly = calculate_season_reset(final_lp=gold * 5, weeks_met_in_last_8=8, is_yearly_reset=True)
        self.assertEqual(res_yearly.new_season_lp, gold)
        self.assertEqual(res_yearly.new_rank.display_name, "Gold IV")
        small = calculate_season_reset(final_lp=gold * 2, weeks_met_in_last_8=8, is_yearly_reset=True)
        self.assertEqual(small.new_season_lp, int(gold * 2 * 0.25))

    def test_season_simulations_tier_progress(self):
        """
        Section 4m curve check through the real ledger (rank revamp): more hours a week
        never ends lower, and each tier's pace ends the season in that tier (the lines
        come from this simulation, python3 -m core.curve_check --apply).
        """
        from core.curve_check import run_all_paces
        last = -1
        for r in run_all_paces(("standard",)):
            self.assertGreaterEqual(r["total_lp"], last)
            last = r["total_lp"]
            self.assertEqual(r["tier"], r["expected_tier"], r["description"])


if __name__ == "__main__":
    unittest.main()
