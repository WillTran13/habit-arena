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
from core.queries import get_current_app_state
from core.deadlines import (
    calculate_deadline_pace,
    check_capacity,
    start_clash,
    finish_clash,
    toggle_busy_day,
    is_in_recovery_week
)


class TestStage7EndToEnd(unittest.TestCase):
    def setUp(self):
        self.test_dir = tempfile.mkdtemp()
        self.db_path = str(Path(self.test_dir) / "test_stage7.db")
        self.events_dir = str(Path(self.test_dir) / "events")
        Path(self.events_dir).mkdir(parents=True, exist_ok=True)
        init_db(self.db_path)

        # Create two champions
        ev_c1 = create_event("champion_created", {
            "id": "c_thesis", "name": "Master Thesis", "role": "School", "weekly_goal": 5
        }, device="mac")
        ev_c2 = create_event("champion_created", {
            "id": "c_fitness", "name": "Fitness", "role": "Health", "weekly_goal": 3
        }, device="mac")
        append_event(ev_c1, device="mac", events_dir=self.events_dir)
        append_event(ev_c2, device="mac", events_dir=self.events_dir)
        rebuild_database(events_dir=self.events_dir, db_path=self.db_path)

    def tearDown(self):
        shutil.rmtree(self.test_dir)

    def test_stage7_full_lifecycle(self):
        # 1. Create a deadline due in 8 days
        due_date = (now_utc().date() + timedelta(days=8)).isoformat()
        ev_dl = create_event("deadline_created", {
            "id": "dl_thesis_draft",
            "champion_id": "c_thesis",
            "title": "Thesis Chapter 1 Draft",
            "due_date": due_date,
            "size": "medium",
            "estimate_matches": 6,
            "next_action": "Write related work section"
        }, device="mac")
        append_event(ev_dl, device="mac", events_dir=self.events_dir)
        rebuild_database(events_dir=self.events_dir, db_path=self.db_path)

        state = get_current_app_state(db_path=self.db_path)
        self.assertEqual(len(state["deadlines"]), 1)
        self.assertEqual(state["deadlines"][0]["title"], "Thesis Chapter 1 Draft")
        self.assertIn("this week", state["deadlines"][0]["pace"]["status_message"])

        # 2. Mark a busy day
        today_str = now_utc().date().isoformat()
        res_busy = toggle_busy_day(today_str, reason="Conference travel", events_dir=self.events_dir, db_path=self.db_path)
        self.assertTrue(res_busy["is_busy"])

        state_busy = get_current_app_state(db_path=self.db_path)
        self.assertIn(today_str, state_busy["busy_days"])
        # With 1 busy day (6 free days), weekly goal 5 scales: ceil(5 * 6 / 7) = 5
        # If 3 busy days (4 free days): ceil(5 * 4 / 7) = 3
        # Two more busy days in this same week (today + 1 could fall in next week on a weekend).
        week_start = date.fromisoformat(state_busy["now"]["week_start"])
        others = [d for d in (week_start + timedelta(days=i) for i in range(7)) if d.isoformat() != today_str][:2]
        for d in others:
            toggle_busy_day(d.isoformat(), events_dir=self.events_dir, db_path=self.db_path)
        state_3busy = get_current_app_state(db_path=self.db_path)
        c_thesis = next(c for c in state_3busy["champions"] if c["id"] == "c_thesis")
        self.assertEqual(c_thesis["effective_weekly_goal"], 3)

        # 3. Capacity check
        cap = check_capacity([5, 3], [4], capacity=10)
        self.assertTrue(cap["is_over"])
        self.assertEqual(cap["total_planned"], 12)

        # 4. Start Clash mode
        clash_res = start_clash("dl_thesis_draft", "c_thesis", events_dir=self.events_dir, db_path=self.db_path)
        self.assertTrue(clash_res["success"])

        state_clash = get_current_app_state(db_path=self.db_path)
        self.assertIsNotNone(state_clash["clash"])
        self.assertEqual(state_clash["focus"]["daily_limit_hours"], 5.0)

        # Check champion sorting: c_thesis is first!
        self.assertEqual(state_clash["champions"][0]["id"], "c_thesis")
        self.assertTrue(state_clash["champions"][0]["is_clash"])
        c_fit = next(c for c in state_clash["champions"] if c["id"] == "c_fitness")
        self.assertTrue(c_fit["is_frozen"])

        # 5. Finish Clash with victory
        finish_res = finish_clash(state_clash["clash"]["id"], is_victorious=True, events_dir=self.events_dir, db_path=self.db_path)
        self.assertTrue(finish_res["success"])
        self.assertEqual(finish_res["bonus_lp"], 50)

        # 6. Recovery week is active
        state_recovery = get_current_app_state(db_path=self.db_path)
        self.assertIsNone(state_recovery["clash"])
        self.assertTrue(state_recovery["is_recovery_week"])
        # In recovery week with 3 busy days: ceil(ceil(5 * 4 / 7) * 0.5) = 2
        c_thesis_rec = next(c for c in state_recovery["champions"] if c["id"] == "c_thesis")
        self.assertEqual(c_thesis_rec["effective_weekly_goal"], 2)


if __name__ == "__main__":
    unittest.main()
