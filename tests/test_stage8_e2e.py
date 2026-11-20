import _sandbox  # noqa: F401  (temporary data folder and fixed time zone)
import unittest
from datetime import datetime, timezone, timedelta, date
import tempfile
import shutil
from pathlib import Path
import json
import sys

sys.path.insert(0, str(Path(__file__).parent.parent))

from core.database import init_db
from core.events import create_event, append_event, rebuild_database
from core.seasons import (
    generate_season_recap,
    generate_year_wrapped,
    check_and_apply_season_transition,
    get_unlocks_status
)


class TestStage8EndToEnd(unittest.TestCase):
    def setUp(self):
        self.test_dir = tempfile.mkdtemp()
        self.db_path = str(Path(self.test_dir) / "test_stage8.db")
        self.events_dir = str(Path(self.test_dir) / "events")
        Path(self.events_dir).mkdir(parents=True, exist_ok=True)
        init_db(self.db_path)

        # Create champion
        ev_c = create_event("champion_created", {
            "id": "c_robotics", "name": "Robotics", "role": "Work", "weekly_goal": 3
        }, device="mac")
        append_event(ev_c, device="mac", events_dir=self.events_dir)

        # Add matches across Season 1 (Jan-Apr 2026)
        ev_m1 = create_event("match_finished", {
            "id": "m_s1_1", "champion_id": "c_robotics",
            "start_time": "2026-02-10T10:00:00+00:00",
            "end_time": "2026-02-10T10:30:00+00:00",
            "duration_minutes": 30, "outcome": "shipped",
            "lp_earned": 35, "is_win": True
        }, device="mac")
        ev_m2 = create_event("match_finished", {
            "id": "m_s1_2", "champion_id": "c_robotics",
            "start_time": "2026-03-15T14:00:00+00:00",
            "end_time": "2026-03-15T15:00:00+00:00",
            "duration_minutes": 60, "outcome": "shipped",
            "lp_earned": 35, "is_win": True
        }, device="mac")
        append_event(ev_m1, device="mac", events_dir=self.events_dir)
        append_event(ev_m2, device="mac", events_dir=self.events_dir)

        # Add care actions
        ev_care = create_event("care_action_logged", {
            "id": "c_s1_1", "action_type": "workout_or_run", "cp_earned": 20
        }, device="mac", timestamp="2026-02-10T18:00:00+00:00")
        append_event(ev_care, device="mac", events_dir=self.events_dir)

        rebuild_database(events_dir=self.events_dir, db_path=self.db_path)

    def tearDown(self):
        shutil.rmtree(self.test_dir)

    def test_stage8_recap_and_wrapped_pipeline(self):
        # 1. Season Recap for Season 1, 2026
        recap = generate_season_recap(season_num=1, year=2026, db_path=self.db_path)
        self.assertEqual(len(recap["cards"]), 8)
        self.assertEqual(recap["cards"][0]["stat"], "1.5h")
        self.assertEqual(recap["cards"][1]["stat"], "Robotics")
        self.assertEqual(recap["cards"][5]["stat"], "20 CP")

        # 2. Year Wrapped for 2026
        wrapped = generate_year_wrapped(year=2026, db_path=self.db_path)
        self.assertEqual(len(wrapped["cards"]), 12)
        self.assertEqual(wrapped["cards"][0]["stat"], "1.5h")

        # 3. Transition check for May 1 (entering Season 2)
        trans = check_and_apply_season_transition(
            current_date=date(2026, 5, 1),
            events_dir=self.events_dir,
            db_path=self.db_path
        )
        self.assertTrue(trans["transition_occurred"])
        self.assertEqual(trans["new_season"]["number"], 2)

        # Verify frozen snapshot stored
        conn = init_db(self.db_path)
        snap = conn.execute("SELECT snapshot_data FROM season_snapshots WHERE season_number = 1").fetchone()
        self.assertIsNotNone(snap)
        snap_json = json.loads(snap["snapshot_data"])
        self.assertEqual(len(snap_json["cards"]), 8)
        conn.close()

        # 4. Unlocks status
        unlocks = get_unlocks_status(db_path=self.db_path)
        self.assertEqual(unlocks["lifetime_hours"], 1.5)
        self.assertEqual(len(unlocks["milestones"]), 6)


if __name__ == "__main__":
    unittest.main()
