import _sandbox  # noqa: F401  (temporary data folder and fixed time zone)
import unittest
from datetime import datetime, timezone, timedelta, date
import tempfile
import shutil
from pathlib import Path
import json
import sys

sys.path.insert(0, str(Path(__file__).parent.parent))

from core.clock import now_utc
from core.database import init_db
from core.events import create_event, append_event, rebuild_database
from core.deadlines import (
    calculate_deadline_pace,
    check_capacity,
    start_clash,
    finish_clash,
    toggle_busy_day,
    get_active_clash_info,
    is_in_recovery_week
)
from core.streaks import calculate_effective_weekly_goal


class TestDeadlinesAndClash(unittest.TestCase):
    def setUp(self):
        self.test_dir = tempfile.mkdtemp()
        self.db_path = str(Path(self.test_dir) / "test_clash.db")
        self.events_dir = str(Path(self.test_dir) / "events")
        Path(self.events_dir).mkdir(parents=True, exist_ok=True)
        init_db(self.db_path)

        # Create 2 champions
        ev_c1 = create_event("champion_created", {
            "id": "c_cs7643", "name": "Deep Learning", "role": "School", "weekly_goal": 4
        }, device="mac")
        ev_c2 = create_event("champion_created", {
            "id": "c_french", "name": "French", "role": "Personal", "weekly_goal": 3
        }, device="mac")
        append_event(ev_c1, device="mac", events_dir=self.events_dir)
        append_event(ev_c2, device="mac", events_dir=self.events_dir)
        rebuild_database(events_dir=self.events_dir, db_path=self.db_path)

    def tearDown(self):
        shutil.rmtree(self.test_dir)

    def test_deadline_pace_calculation(self):
        """
        Verify pace line calculation from Section 4q:
        1 buffer day at end, estimate in matches, returns Ahead / On pace / Behind
        with "X matches this week keeps you on pace."
        """
        today = date(2026, 11, 20)
        due_date = "2026-11-27" # 7 days away -> 6 available days after 1 buffer day
        estimate = 6

        # 0 finished out of 6 matches in 6 available days -> 1 match/day -> 6 matches this week
        pace = calculate_deadline_pace(due_date, estimate, completed_matches=0, today=today)
        self.assertEqual(pace["days_remaining"], 7)
        self.assertEqual(pace["matches_needed"], 6)
        self.assertIn("matches this week", pace["status_message"])

        # If already finished 5 out of 6 matches -> Ahead
        pace_ahead = calculate_deadline_pace(due_date, estimate, completed_matches=5, today=today)
        self.assertEqual(pace_ahead["status"], "Ahead")

        # If due in 2 days with 6 matches left -> Behind
        pace_behind = calculate_deadline_pace("2026-11-22", estimate, completed_matches=0, today=today)
        self.assertEqual(pace_behind["status"], "Behind")

    def test_busy_days_scale_weekly_goals(self):
        """
        Section 4q: Busy day scales weekly goals down:
        new goal = ceil(goal * free_days / 7), min 1.
        """
        # Goal = 4, 2 busy days -> 5 free days
        scaled_goal = calculate_effective_weekly_goal(base_goal=4, free_days=5)
        # 4 * 5 / 7 = 2.85 -> ceil = 3
        self.assertEqual(scaled_goal, 3)

        # Toggle busy day in database
        res = toggle_busy_day("2026-11-21", reason="Family visit", events_dir=self.events_dir, db_path=self.db_path)
        self.assertTrue(res["is_busy"])

        # Toggle off
        res_off = toggle_busy_day("2026-11-21", events_dir=self.events_dir, db_path=self.db_path)
        self.assertFalse(res_off["is_busy"])

    def test_capacity_check(self):
        """
        Section 4q: Capacity check warns if planned matches > weekly capacity.
        """
        # Goals: [4, 3], Deadline needs: [2] -> Total 9 <= 10 (not over)
        check1 = check_capacity([4, 3], [2], capacity=10)
        self.assertFalse(check1["is_over"])
        self.assertEqual(check1["total_planned"], 9)

        # Goals: [4, 4], Deadline needs: [4] -> Total 12 > 10 (over capacity!)
        check2 = check_capacity([4, 4], [4], capacity=10)
        self.assertTrue(check2["is_over"])
        self.assertEqual(check2["total_planned"], 12)
        self.assertIn("Planned 12 matches", check2["warning"])

    def test_clash_lifecycle_and_recovery_week(self):
        """
        Section 4q: Clash crunch mode (max 14 days, 1 Clash at a time).
        Deliver on time = Clash Victory badge + 50 LP bonus.
        Always followed by Recovery Week: 2x CP, weekly goals 50%.
        """
        # 1. Create a deadline for c_cs7643
        ev_dl = create_event("deadline_created", {
            "id": "dl_assignment3",
            "champion_id": "c_cs7643",
            "title": "CS 7643 Assignment 3",
            "due_date": (now_utc().date() + timedelta(days=10)).isoformat(),
            "estimate_matches": 8,
            "next_action": "Open PyTorch notebook"
        }, device="mac")
        append_event(ev_dl, device="mac", events_dir=self.events_dir)
        rebuild_database(events_dir=self.events_dir, db_path=self.db_path)

        # 2. Start Clash
        clash_res = start_clash("dl_assignment3", "c_cs7643", events_dir=self.events_dir, db_path=self.db_path)
        self.assertTrue(clash_res["success"])

        # Check Clash is active
        clash_info = get_active_clash_info(db_path=self.db_path)
        self.assertIsNotNone(clash_info)
        self.assertEqual(clash_info["champion_id"], "c_cs7643")

        # 3. Finish Clash with victory (+50 LP)
        finish_res = finish_clash(clash_info["id"], is_victorious=True, events_dir=self.events_dir, db_path=self.db_path)
        self.assertTrue(finish_res["success"])
        self.assertTrue(finish_res["is_victorious"])
        self.assertEqual(finish_res["bonus_lp"], 50)

        # 4. Recovery week is now active!
        self.assertTrue(is_in_recovery_week(db_path=self.db_path))


if __name__ == "__main__":
    unittest.main()
