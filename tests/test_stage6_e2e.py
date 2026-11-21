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
from core.stats import (
    compute_stats_summary,
    compute_weekly_recap,
    submit_checkup,
    is_checkup_open
)
from core.streaks import to_logical_week_start


class TestStage6EndToEnd(unittest.TestCase):
    def setUp(self):
        self.test_dir = tempfile.mkdtemp()
        self.db_path = str(Path(self.test_dir) / "test_stage6.db")
        self.events_dir = str(Path(self.test_dir) / "events")
        Path(self.events_dir).mkdir(parents=True, exist_ok=True)
        init_db(self.db_path)

        # Create champion
        ev_c = create_event("champion_created", {
            "id": "c_ds",
            "name": "Distributed Systems",
            "role": "School",
            "weekly_goal": 3
        }, device="mac")
        append_event(ev_c, device="mac", events_dir=self.events_dir)
        rebuild_database(events_dir=self.events_dir, db_path=self.db_path)

    def tearDown(self):
        shutil.rmtree(self.test_dir)

    def test_stats_and_checkup_end_to_end(self):
        now = now_utc()
        w_start = to_logical_week_start(now)

        # Log 2 shipped matches and 1 stuck match
        ev1 = create_event("match_finished", {
            "id": "m1", "champion_id": "c_ds",
            "start_time": f"{w_start.isoformat()}T11:00:00+00:00",
            "end_time": f"{w_start.isoformat()}T11:30:00+00:00",
            "duration_minutes": 30, "outcome": "shipped",
            "lp_earned": 35, "is_win": True
        }, device="mac")
        ev2 = create_event("match_finished", {
            "id": "m2", "champion_id": "c_ds",
            "start_time": f"{w_start.isoformat()}T14:00:00+00:00",
            "end_time": f"{w_start.isoformat()}T14:30:00+00:00",
            "duration_minutes": 30, "outcome": "shipped",
            "lp_earned": 35, "is_win": True
        }, device="mac")
        ev3 = create_event("match_finished", {
            "id": "m3", "champion_id": "c_ds",
            "start_time": f"{w_start.isoformat()}T16:00:00+00:00",
            "end_time": f"{w_start.isoformat()}T16:30:00+00:00",
            "duration_minutes": 30, "outcome": "stuck",
            "blocker_note": "Raft protocol edge case bug",
            "lp_earned": 10, "is_win": True
        }, device="mac")
        append_event(ev1, device="mac", events_dir=self.events_dir)
        append_event(ev2, device="mac", events_dir=self.events_dir)
        append_event(ev3, device="mac", events_dir=self.events_dir)
        rebuild_database(events_dir=self.events_dir, db_path=self.db_path)

        # 1. Test compute_stats_summary
        stats = compute_stats_summary(period="week", db_path=self.db_path)
        self.assertEqual(stats["total_focus_hours"], 1.5)
        self.assertEqual(stats["wins_count"], 3)
        self.assertEqual(stats["shipped_count"], 2)
        self.assertEqual(stats["stuck_count"], 1)
        self.assertAlmostEqual(stats["ship_rate"], 66.7, places=1)
        self.assertIn("Raft protocol edge case bug", stats["top_blockers"])

        # 2. Test compute_weekly_recap
        recap = compute_weekly_recap(target_week=w_start, db_path=self.db_path)
        self.assertEqual(recap["focus_hours"], 1.5)
        self.assertEqual(recap["matches_won"], 3)
        self.assertEqual(recap["shipped_count"], 2)
        self.assertEqual(recap["top_blocker"], "Raft protocol edge case bug")

        # 3. Test submit_checkup
        res = submit_checkup({
            "week_start": w_start.isoformat(),
            "worked_note": "Morning deep focus",
            "blocked_note": recap["top_blocker"],
            "change_note": "Diagram state transitions first",
            "prev_change_helped": "yes",
            "main_quest_title": "Finish Raft Leader Election",
            "champion_plans": [
                {"champion_id": "c_ds", "weekly_goal": 4, "mode": "ranked"}
            ]
        }, events_dir=self.events_dir, db_path=self.db_path)

        self.assertTrue(res["success"])
        self.assertEqual(res["cp_awarded"], 10)

        # 4. Check app state contains pinned checkup
        state = get_current_app_state(db_path=self.db_path)
        self.assertIsNotNone(state["pinned_checkup"])
        self.assertEqual(state["pinned_checkup"]["change_note"], "Diagram state transitions first")
        self.assertEqual(state["pinned_checkup"]["main_quest_title"], "Finish Raft Leader Election")

        # Champion weekly goal updated in DB
        champ = next(c for c in state["champions"] if c["id"] == "c_ds")
        self.assertEqual(champ["weekly_goal"], 4)


if __name__ == "__main__":
    unittest.main()
