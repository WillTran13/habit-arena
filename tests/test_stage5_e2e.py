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
from core.vitality import log_care_action, accept_overload_rest_day, apply_balanced_week_bonus
from core.streaks import to_logical_week_start, to_logical_day


class TestStage5EndToEnd(unittest.TestCase):
    def setUp(self):
        self.test_dir = tempfile.mkdtemp()
        self.db_path = str(Path(self.test_dir) / "test_stage5.db")
        self.events_dir = str(Path(self.test_dir) / "events")
        Path(self.events_dir).mkdir(parents=True, exist_ok=True)
        init_db(self.db_path)

        # Create sample champion
        ev_c = create_event("champion_created", {
            "id": "c_ai_research",
            "name": "AI Research",
            "role": "School",
            "weekly_goal": 2,
            "banked_section": "school"
        }, device="mac")
        append_event(ev_c, device="mac", events_dir=self.events_dir)
        rebuild_database(events_dir=self.events_dir, db_path=self.db_path)

    def tearDown(self):
        shutil.rmtree(self.test_dir)

    def test_vitality_state_and_overload_resolution(self):
        # 1. Simulate two heavy weeks (< 15% CP)
        now = now_utc()
        cur_week = to_logical_week_start(now)
        w1 = cur_week - timedelta(days=7)
        w2 = cur_week - timedelta(days=14)

        # Week -2: 200 LP, 5 CP
        ev_m1 = create_event("match_finished", {
            "id": "m_w2_1", "champion_id": "c_ai_research",
            "start_time": f"{w2.isoformat()}T10:00:00+00:00",
            "end_time": f"{w2.isoformat()}T10:30:00+00:00",
            "duration_minutes": 30, "outcome": "shipped",
            "lp_earned": 200, "is_win": True
        }, device="mac")
        append_event(ev_m1, device="mac", events_dir=self.events_dir)

        ev_c1 = create_event("care_action_logged", {
            "id": "c_w2_1", "action_type": "recall_break_finished",
            "cp_earned": 5
        }, device="mac", timestamp=f"{w2.isoformat()}T12:00:00+00:00")
        append_event(ev_c1, device="mac", events_dir=self.events_dir)

        # Week -1: 200 LP, 10 CP
        ev_m2 = create_event("match_finished", {
            "id": "m_w1_1", "champion_id": "c_ai_research",
            "start_time": f"{w1.isoformat()}T10:00:00+00:00",
            "end_time": f"{w1.isoformat()}T10:30:00+00:00",
            "duration_minutes": 30, "outcome": "shipped",
            "lp_earned": 200, "is_win": True
        }, device="mac")
        append_event(ev_m2, device="mac", events_dir=self.events_dir)

        ev_c2 = create_event("care_action_logged", {
            "id": "c_w1_1", "action_type": "recall_break_finished",
            "cp_earned": 10
        }, device="mac", timestamp=f"{w1.isoformat()}T12:00:00+00:00")
        append_event(ev_c2, device="mac", events_dir=self.events_dir)

        rebuild_database(events_dir=self.events_dir, db_path=self.db_path)

        state = get_current_app_state(db_path=self.db_path)
        self.assertTrue(state["balance"]["overload_warning"], "Overload warning should be active after 2 heavy weeks")

        # 2. Accept rest day to clear overload
        rest_res = accept_overload_rest_day(events_dir=self.events_dir, db_path=self.db_path)
        self.assertTrue(rest_res["success"])
        self.assertTrue(rest_res["shield_granted"])

        # Re-check state: the card hides for the week; no CP for a tap (the rest day gives it on its day)
        state_after = get_current_app_state(db_path=self.db_path)
        self.assertFalse(state_after["balance"]["overload_warning"])
        self.assertEqual(state_after["balance"]["today_cp"], state["balance"]["today_cp"])


if __name__ == "__main__":
    unittest.main()
