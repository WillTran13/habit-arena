import _sandbox  # noqa: F401  (temporary data folder and fixed time zone)
import unittest
from datetime import datetime, date, timedelta
import sys
from pathlib import Path

sys.path.insert(0, str(Path(__file__).parent.parent))

from core.streaks import (
    to_logical_day,
    to_logical_week_start,
    compute_daily_streaks,
    calculate_effective_weekly_goal,
    compute_weekly_streaks
)


class TestStreaksAndCalendar(unittest.TestCase):
    def test_0400_day_boundary(self):
        """
        Verify that 03:59 belongs to previous day and 04:00 starts the new day.
        """
        # 2026-11-19 03:59:59 should be logical day 2026-11-18
        dt_before = datetime(2026, 11, 19, 3, 59, 59)
        self.assertEqual(to_logical_day(dt_before), date(2026, 11, 18))

        # 2026-11-19 04:00:00 should be logical day 2026-11-19
        dt_after = datetime(2026, 11, 19, 4, 0, 0)
        self.assertEqual(to_logical_day(dt_after), date(2026, 11, 19))

    def test_week_boundary_monday_0400(self):
        """
        Week starts on Monday 04:00.
        2026-11-16 is Monday.
        2026-11-16 03:59 is previous week (Monday 2026-11-09).
        2026-11-16 04:00 is new week (Monday 2026-11-16).
        """
        # 2026-11-16 03:30 AM
        dt_prev_week = datetime(2026, 11, 16, 3, 30, 0)
        self.assertEqual(to_logical_week_start(dt_prev_week), date(2026, 11, 9))

        # 2026-11-16 04:15 AM
        dt_new_week = datetime(2026, 11, 16, 4, 15, 0)
        self.assertEqual(to_logical_week_start(dt_new_week), date(2026, 11, 16))

    def test_shields_and_daily_streak(self):
        """
        User earns 1 shield every 7 daily wins, up to 3 shields.
        A shield automatically covers 1 missed day.
        """
        # 7 consecutive win days
        base_day = date(2026, 11, 1)
        win_days = [base_day + timedelta(days=i) for i in range(7)]
        # win_days: Nov 1 to Nov 7 (7 wins -> 1 shield earned)

        res7 = compute_daily_streaks(win_days, today_logical=date(2026, 11, 7))
        self.assertEqual(res7.current_streak, 7)
        self.assertEqual(res7.shields_available, 1)

        # Now suppose user misses Nov 8, and wins on Nov 9.
        # Nov 8 should be covered by the 1 shield!
        win_days_with_gap = win_days + [date(2026, 11, 9)]
        res_shielded = compute_daily_streaks(win_days_with_gap, today_logical=date(2026, 11, 9))
        # Total streak: 7 + 1 (shield) + 1 (Nov 9) = 9 days!
        self.assertEqual(res_shielded.current_streak, 9)
        self.assertEqual(res_shielded.shields_used_total, 1)

    def test_busy_days_do_not_break_streak_or_use_shield(self):
        """
        Busy days never break streak and never use a shield.
        """
        base_day = date(2026, 11, 1)
        win_days = [base_day + timedelta(days=i) for i in range(3)]  # Nov 1, 2, 3
        busy_days = {date(2026, 11, 4)}  # Nov 4 is busy
        win_days.append(date(2026, 11, 5))  # Nov 5 win

        res = compute_daily_streaks(win_days, busy_dates=busy_days, today_logical=date(2026, 11, 5))
        # Streak continues across busy day: Nov 1, 2, 3, 4(busy), 5 = 4 win days + busy
        self.assertEqual(res.current_streak, 5)
        self.assertEqual(res.shields_used_total, 0)

    def test_effective_weekly_goal_scaling(self):
        """
        scale down: new goal = ceil(goal * free_days / 7), min 1.
        """
        # Goal = 4, free_days = 7 -> 4
        self.assertEqual(calculate_effective_weekly_goal(4, 7), 4)

        # Goal = 4, free_days = 5 (2 busy days) -> ceil(4 * 5 / 7) = ceil(2.85) = 3
        self.assertEqual(calculate_effective_weekly_goal(4, 5), 3)

        # Goal = 4, free_days = 1 -> ceil(4 * 1 / 7) = 1
        self.assertEqual(calculate_effective_weekly_goal(4, 1), 1)

    def test_weekly_streak_with_frozen_week(self):
        """
        Weekly streak increases when goal met, skips frozen weeks (e.g. Clash).
        """
        weeks = [
            {"week_start": date(2026, 10, 5), "goal_met": True, "is_frozen": False},
            {"week_start": date(2026, 10, 12), "goal_met": True, "is_frozen": False},
            {"week_start": date(2026, 10, 19), "goal_met": False, "is_frozen": True},  # frozen week!
            {"week_start": date(2026, 10, 26), "goal_met": True, "is_frozen": False},
        ]
        res = compute_weekly_streaks(weeks)
        # Frozen week was skipped, so streak is 3 weeks
        self.assertEqual(res.current_streak, 3)
        self.assertEqual(res.best_streak, 3)


if __name__ == "__main__":
    unittest.main()
