import unittest
from datetime import date
import sys
from pathlib import Path

sys.path.insert(0, str(Path(__file__).parent.parent))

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
        Active (4-8 weeks): 60% of LP, max 2150 (Emerald IV).
        Light (1-3 weeks): 30% of LP.
        Inactive (0 weeks): 0 LP.
        """
        # Active: Diamond II (approx 3400 LP) -> 60% is 2040 (Platinum I)
        res_active = calculate_season_reset(final_lp=3400, weeks_met_in_last_8=6)
        self.assertEqual(res_active.activity_level, "active")
        self.assertEqual(res_active.new_season_lp, 2040)
        self.assertEqual(res_active.new_rank.tier, "Platinum")
        self.assertEqual(res_active.new_rank.division, "I")
        self.assertEqual(res_active.placements_remaining, 5)

        # Active cap check: Grandmaster (5000 LP) -> 60% is 3000, but capped at 2150 (Emerald IV)
        res_capped = calculate_season_reset(final_lp=5000, weeks_met_in_last_8=8)
        self.assertEqual(res_capped.new_season_lp, 2150)
        self.assertEqual(res_capped.new_rank.tier, "Emerald")
        self.assertEqual(res_capped.new_rank.division, "IV")

        # Light: 3400 LP -> 30% is 1020 (Gold IV)
        res_light = calculate_season_reset(final_lp=3400, weeks_met_in_last_8=2)
        self.assertEqual(res_light.activity_level, "light")
        self.assertEqual(res_light.new_season_lp, 1020)
        self.assertEqual(res_light.new_rank.tier, "Gold")

        # Inactive: 0 LP
        res_inact = calculate_season_reset(final_lp=3400, weeks_met_in_last_8=0)
        self.assertEqual(res_inact.activity_level, "inactive")
        self.assertEqual(res_inact.new_season_lp, 0)
        self.assertEqual(res_inact.new_rank.tier, "Iron")

    def test_yearly_reset_jan_1(self):
        """
        Yearly reset: capped at min(25% of final LP, 1000 [Gold IV]).
        """
        res_yearly = calculate_season_reset(
            final_lp=5000,
            weeks_met_in_last_8=8,
            is_yearly_reset=True
        )
        # 25% of 5000 is 1250, capped at 1000
        self.assertEqual(res_yearly.new_season_lp, 1000)
        self.assertEqual(res_yearly.new_rank.tier, "Gold")
        self.assertEqual(res_yearly.new_rank.division, "IV")

    def test_season_simulations_tier_progress(self):
        """
        Verify that higher win rates progress through the expected tiers:
        2 wins/wk ends in Gold
        4 wins/wk ends in Emerald
        7 wins/wk ends in Diamond
        10 wins/wk reaches Apex / Grandmaster
        14 wins/wk reaches Challenger
        """
        lp2, r2 = simulate_season(wins_per_week=2)
        self.assertEqual(r2.tier, "Gold")

        lp4, r4 = simulate_season(wins_per_week=4)
        self.assertEqual(r4.tier, "Emerald")

        lp7, r7 = simulate_season(wins_per_week=7)
        self.assertEqual(r7.tier, "Diamond")

        lp10, r10 = simulate_season(wins_per_week=10)
        self.assertIn(r10.tier, ["Master", "Grandmaster"])

        lp14, r14 = simulate_season(wins_per_week=14)
        self.assertEqual(r14.tier, "Challenger")


if __name__ == "__main__":
    unittest.main()
