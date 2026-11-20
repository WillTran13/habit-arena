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
        rules = load_rules()
        cfg = rules["season_reset"]
        tiers = {t["name"]: t["start_lp"] for t in rules["tiers"]}
        final = int(tiers["Diamond"] * 1.1)

        res_active = calculate_season_reset(final_lp=final, weeks_met_in_last_8=6)
        self.assertEqual(res_active.activity_level, "active")
        self.assertEqual(res_active.new_season_lp, min(int(final * 0.6), cfg["active_max_lp"]))
        self.assertEqual(res_active.placements_remaining, 5)

        res_capped = calculate_season_reset(final_lp=tiers["Grandmaster"], weeks_met_in_last_8=8)
        self.assertEqual(res_capped.new_season_lp, cfg["active_max_lp"])
        self.assertEqual(cfg["active_max_lp"], tiers["Emerald"])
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
        rules = load_rules()
        gold = next(t for t in rules["tiers"] if t["name"] == "Gold")["start_lp"]
        res_yearly = calculate_season_reset(final_lp=gold * 5, weeks_met_in_last_8=8, is_yearly_reset=True)
        self.assertEqual(res_yearly.new_season_lp, gold)
        self.assertEqual(res_yearly.new_rank.display_name, "Gold IV")
        small = calculate_season_reset(final_lp=gold * 2, weeks_met_in_last_8=8, is_yearly_reset=True)
        self.assertEqual(small.new_season_lp, int(gold * 2 * 0.25))

    def test_season_simulations_tier_progress(self):
        """
        Section 4m curve check through the real ledger: more wins per week
        never ends lower, and every spec pace lands within 2 divisions of its
        target (2 is the closest any single percentage can get; see DOCUMENTATION).
        """
        from core.curve_check import SPEC_TARGETS, _division_index, _target_index, simulate_ledger_season
        tiers = load_rules()["tiers"]
        last = -1
        for wins, target in SPEC_TARGETS:
            lp = simulate_ledger_season(wins)
            idx = _division_index(lp, tiers)
            self.assertGreaterEqual(idx, last)
            last = idx
            self.assertLessEqual(abs(idx - _target_index(target)), 2, f"{wins} wins/week -> {lp} LP")


if __name__ == "__main__":
    unittest.main()
