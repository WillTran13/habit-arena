import unittest
import sys
from pathlib import Path

# Add project root to path
sys.path.insert(0, str(Path(__file__).parent.parent))

from core.scoring import calculate_rank, calculate_mastery, score_match


class TestScoringAndRanks(unittest.TestCase):
    def test_rank_table_edges(self):
        """
        Verify the exact table from Section 4:
        0 -> Iron IV, 0/4 marks
        199 -> Iron I, 3/4 marks
        200 -> Bronze IV, 0/4 marks
        999 -> Silver I, 3/4 marks
        1000 -> Gold IV, 0/4 marks
        3849 -> Diamond I, 3/4 marks
        3850 -> Master 0 LP (with weekly streak >= 6)
        5599 -> Grandmaster 1099 LP
        5600 -> Challenger 0 LP
        """
        # 0 LP
        r0 = calculate_rank(0, current_weekly_streak=6)
        self.assertEqual(r0.tier, "Iron")
        self.assertEqual(r0.division, "IV")
        self.assertEqual(r0.marks, 0)
        self.assertEqual(r0.display_name, "Iron IV")

        # 199 LP
        r199 = calculate_rank(199, current_weekly_streak=6)
        self.assertEqual(r199.tier, "Iron")
        self.assertEqual(r199.division, "I")
        self.assertEqual(r199.marks, 3)
        self.assertEqual(r199.display_name, "Iron I")

        # 200 LP
        r200 = calculate_rank(200, current_weekly_streak=6)
        self.assertEqual(r200.tier, "Bronze")
        self.assertEqual(r200.division, "IV")
        self.assertEqual(r200.marks, 0)
        self.assertEqual(r200.display_name, "Bronze IV")

        # 999 LP (Silver I edge)
        r999 = calculate_rank(999, current_weekly_streak=6)
        self.assertEqual(r999.tier, "Silver")
        self.assertEqual(r999.division, "I")
        self.assertEqual(r999.marks, 3)

        # 1000 LP
        r1000 = calculate_rank(1000, current_weekly_streak=6)
        self.assertEqual(r1000.tier, "Gold")
        self.assertEqual(r1000.division, "IV")
        self.assertEqual(r1000.marks, 0)
        self.assertEqual(r1000.display_name, "Gold IV")

        # 3849 LP
        r3849 = calculate_rank(3849, current_weekly_streak=6)
        self.assertEqual(r3849.tier, "Diamond")
        self.assertEqual(r3849.division, "I")
        self.assertEqual(r3849.marks, 3)

        # 3850 LP with streak >= 6
        r3850 = calculate_rank(3850, current_weekly_streak=6)
        self.assertEqual(r3850.tier, "Master")
        self.assertIsNone(r3850.division)
        self.assertEqual(r3850.lp_above_tier, 0)
        self.assertEqual(r3850.display_name, "Master 0 LP")

        # 5599 LP
        r5599 = calculate_rank(5599, current_weekly_streak=6)
        self.assertEqual(r5599.tier, "Grandmaster")
        self.assertEqual(r5599.lp_above_tier, 1099)
        self.assertEqual(r5599.display_name, "Grandmaster 1099 LP")

        # 5600 LP
        r5600 = calculate_rank(5600, current_weekly_streak=6)
        self.assertEqual(r5600.tier, "Challenger")
        self.assertEqual(r5600.lp_above_tier, 0)
        self.assertEqual(r5600.display_name, "Challenger 0 LP")

    def test_apex_tier_streak_gate(self):
        """
        Master and higher require a weekly streak of at least 6 weeks in current season.
        If LP is >= 3850 but streak < 6, show Diamond I with label 'Master ready: keep your weekly streak'.
        """
        r_blocked = calculate_rank(4000, current_weekly_streak=5)
        self.assertEqual(r_blocked.tier, "Diamond")
        self.assertEqual(r_blocked.division, "I")
        self.assertEqual(r_blocked.marks, 3)
        self.assertTrue(r_blocked.is_master_ready)
        self.assertEqual(r_blocked.sub_label, "Master ready: keep your weekly streak")

        # Once streak reaches 6, immediately Master
        r_unlocked = calculate_rank(4000, current_weekly_streak=6)
        self.assertEqual(r_unlocked.tier, "Master")
        self.assertEqual(r_unlocked.lp_above_tier, 150)
        self.assertFalse(r_unlocked.is_master_ready)

    def test_mastery_calculation(self):
        """
        Mastery by total lifetime hours:
        M1 1h, M2 5h, M3 15h, M4 30h, M5 60h, M6 100h, M7 200h.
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
        self.assertEqual(calculate_mastery(50000), 7)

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
