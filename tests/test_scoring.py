import _sandbox  # noqa: F401  (temporary data folder and fixed time zone)
import unittest
import sys
from pathlib import Path

# Add project root to path
sys.path.insert(0, str(Path(__file__).parent.parent))

from core.scoring import load_rules, calculate_rank, calculate_mastery, score_match


class TestScoringAndRanks(unittest.TestCase):
    def test_rank_table_edges(self):
        """
        Every tier edge from config/rules.json (section 4 table; the curve
        check may raise all thresholds by one percentage, so the test reads them):
        start LP -> "<Tier> IV, 0/4 marks"; start LP - 1 -> previous tier "I, 3/4 marks";
        Master/Grandmaster/Challenger show LP above the tier start.
        """
        from core.scoring import tier_table
        tiers = tier_table("standard")  # rank revamp: the Standard ladder (Vitality keeps rules["tiers"])
        for i, t in enumerate(tiers):
            r = calculate_rank(t["start_lp"], current_weekly_streak=6)
            self.assertEqual(r.tier, t["name"])
            if t["has_divisions"]:
                self.assertEqual(r.division, "IV")
                self.assertEqual(r.marks, 0)
                self.assertEqual(r.display_name, f"{t['name']} IV")
            else:
                self.assertIsNone(r.division)
                self.assertEqual(r.lp_above_tier, 0)
                self.assertEqual(r.display_name, f"{t['name']} 0 LP")
            if i > 0:
                prev = tiers[i - 1]
                below = calculate_rank(t["start_lp"] - 1, current_weekly_streak=6)
                self.assertEqual(below.tier, prev["name"])
                if prev["has_divisions"]:
                    self.assertEqual(below.division, "I")
                    self.assertEqual(below.marks, 3)
                else:
                    self.assertEqual(below.lp_above_tier, t["start_lp"] - 1 - prev["start_lp"])
        r0 = calculate_rank(0, current_weekly_streak=6)
        self.assertEqual(r0.display_name, "Iron IV")

    def test_apex_tier_streak_gate(self):
        """
        Master and higher need a weekly streak of 6 weeks. With enough LP but a
        shorter streak, show Diamond I with "Master ready: keep your weekly streak".
        """
        from core.scoring import tier_table
        master = next(t for t in tier_table("standard") if t["name"] == "Master")["start_lp"]
        r_blocked = calculate_rank(master + 150, current_weekly_streak=5)
        self.assertEqual(r_blocked.tier, "Diamond")
        self.assertEqual(r_blocked.division, "I")
        self.assertEqual(r_blocked.marks, 3)
        self.assertTrue(r_blocked.is_master_ready)
        self.assertEqual(r_blocked.sub_label, "Master ready: keep your weekly streak")

        r_unlocked = calculate_rank(master + 150, current_weekly_streak=6)
        self.assertEqual(r_unlocked.tier, "Master")
        self.assertEqual(r_unlocked.lp_above_tier, 150)
        self.assertFalse(r_unlocked.is_master_ready)

    def test_mastery_calculation(self):
        """
        Mastery by total lifetime hours:
        M1 1h, M2 5h, M3 15h, M4 30h, M5 60h, M6 100h, M7 200h, then to M15 10,000h (rank revamp).
        """
        self.assertEqual(calculate_mastery(0), 0)
        self.assertEqual(calculate_mastery(59), 0)
        self.assertEqual(calculate_mastery(60), 1)
        self.assertEqual(calculate_mastery(300), 2)
        self.assertEqual(calculate_mastery(900), 3)
        self.assertEqual(calculate_mastery(1800), 4)
        self.assertEqual(calculate_mastery(3600), 5)
        self.assertEqual(calculate_mastery(6000), 6)
        self.assertEqual(calculate_mastery(12000), 7)
        self.assertEqual(calculate_mastery(50000), 9)   # 833 h: M9 (600 h)

    def test_match_outcomes_and_abandonment(self):
        """
        Under 10 minutes: abandoned (0 LP, not a win, no penalty).
        10+ minutes: win. Progress=20, Shipped=35, Stuck=10.
        """
        # Abandoned
        res_abandoned = score_match(9, "progress")
        self.assertFalse(res_abandoned.is_win)
        self.assertEqual(res_abandoned.total_lp, 0)
        self.assertEqual(res_abandoned.reason, "abandoned")

        # Exactly 10 minutes is a win
        res_min_win = score_match(10, "progress")
        self.assertTrue(res_min_win.is_win)
        self.assertEqual(res_min_win.total_lp, 20)

        # Normal 25 minute progress
        res_prog = score_match(25, "progress")
        self.assertTrue(res_prog.is_win)
        self.assertEqual(res_prog.total_lp, 20)

        # Shipped outcome: 35 LP
        res_ship = score_match(25, "shipped")
        self.assertTrue(res_ship.is_win)
        self.assertEqual(res_ship.total_lp, 35)

        # Stuck outcome: 10 LP
        res_stuck = score_match(25, "stuck")
        self.assertTrue(res_stuck.is_win)
        self.assertEqual(res_stuck.total_lp, 10)

    def test_first_win_and_placements(self):
        # First win of the day gives +5 LP
        res_first = score_match(25, "progress", is_first_win_of_day=True)
        self.assertEqual(res_first.total_lp, 25)

        # Placements: first 5 wins give 2x LP
        res_placement = score_match(25, "shipped", is_first_win_of_day=True, is_placement=True)
        # (35 + 5) * 2 = 80 LP
        self.assertEqual(res_placement.total_lp, 80)

    def test_limits_and_guards(self):
        # Daily cap: 3 wins per Champion per day
        res_capped = score_match(25, "progress", champion_today_wins_so_far=3)
        self.assertTrue(res_capped.is_win)
        self.assertEqual(res_capped.total_lp, 0)
        self.assertTrue(res_capped.applied_daily_cap)

        # Daily focus limit: 4 hours (240 min)
        res_focus = score_match(25, "progress", daily_focus_minutes_so_far=240)
        self.assertTrue(res_focus.is_win)
        self.assertEqual(res_focus.total_lp, 0)
        self.assertTrue(res_focus.applied_focus_limit)

        # Sleep window guard
        res_sleep = score_match(25, "progress", is_within_sleep_window=True)
        self.assertTrue(res_sleep.is_win)
        self.assertEqual(res_sleep.total_lp, 0)
        self.assertTrue(res_sleep.applied_sleep_limit)


if __name__ == "__main__":
    unittest.main()
