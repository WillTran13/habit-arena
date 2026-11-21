import _sandbox  # noqa: F401  (temporary data folder and fixed time zone)
import unittest
from datetime import datetime, timezone, timedelta, date, time
import tempfile
import shutil
from pathlib import Path
import json
import sys

sys.path.insert(0, str(Path(__file__).parent.parent))

from core.clock import now_utc
from core.database import init_db
from core.events import create_event, append_event, rebuild_database
from core.stats import (
    determine_play_style,
    compute_stats_summary,
    compute_weekly_recap,
    is_checkup_open,
    submit_checkup
)
from core.streaks import to_logical_week_start, to_logical_day


class TestStatsAndCheckup(unittest.TestCase):
    def setUp(self):
        self.test_dir = tempfile.mkdtemp()
        self.db_path = str(Path(self.test_dir) / "test_stats.db")
        self.events_dir = str(Path(self.test_dir) / "events")
        Path(self.events_dir).mkdir(parents=True, exist_ok=True)
        init_db(self.db_path)

        # Create two champions
        ev_c1 = create_event("champion_created", {
            "id": "c1", "name": "Deep Learning", "role": "School", "weekly_goal": 4
        }, device="mac")
        ev_c2 = create_event("champion_created", {
            "id": "c2", "name": "Reading", "role": "Personal", "weekly_goal": 2
        }, device="mac")
        append_event(ev_c1, device="mac", events_dir=self.events_dir)
        append_event(ev_c2, device="mac", events_dir=self.events_dir)
        rebuild_database(events_dir=self.events_dir, db_path=self.db_path)

    def tearDown(self):
        shutil.rmtree(self.test_dir)

    def test_play_style_determinations(self):
        """
        Verify Section 4l play style picker priority:
        1. The Marathoner: Weekly goal met in >= 80% of weeks
        2. The Balanced Monk: Balanced Week in >= 60% of weeks
        3. The Early Riser: >= 50% start before 10:00
        4. The Night Owl: >= 50% start after 20:00
        5. The Specialist: One Champion has >= 60% of all hours
        6. The Explorer: >= 4 Champions each have >= 10% of hours
        7. The Sprinter: Default
        """
        # Test Marathoner
        style1 = determine_play_style(
            weeks_active=10,
            weeks_goal_met=9, # 90% >= 80%
            balanced_weeks=2,
            early_matches=1,
            late_matches=1,
            total_matches=10,
            champion_hours={"c1": 5.0, "c2": 5.0}
        )
        self.assertEqual(style1, "The Marathoner")

        # Test Balanced Monk
        style2 = determine_play_style(
            weeks_active=10,
            weeks_goal_met=5, # 50% < 80%
            balanced_weeks=7, # 70% >= 60%
            early_matches=1,
            late_matches=1,
            total_matches=10,
            champion_hours={"c1": 5.0, "c2": 5.0}
        )
        self.assertEqual(style2, "The Balanced Monk")

        # Test Early Riser
        style3 = determine_play_style(
            weeks_active=10,
            weeks_goal_met=5,
            balanced_weeks=3,
            early_matches=6, # 60% >= 50%
            late_matches=1,
            total_matches=10,
            champion_hours={"c1": 5.0, "c2": 5.0}
        )
        self.assertEqual(style3, "The Early Riser")

        # Test Night Owl
        style4 = determine_play_style(
            weeks_active=10,
            weeks_goal_met=5,
            balanced_weeks=3,
            early_matches=1,
            late_matches=7, # 70% >= 50%
            total_matches=10,
            champion_hours={"c1": 5.0, "c2": 5.0}
        )
        self.assertEqual(style4, "The Night Owl")

        # Test Specialist
        style5 = determine_play_style(
            weeks_active=10,
            weeks_goal_met=5,
            balanced_weeks=3,
            early_matches=1,
            late_matches=1,
            total_matches=10,
            champion_hours={"c1": 8.0, "c2": 2.0} # c1 has 80% >= 60%
        )
        self.assertEqual(style5, "The Specialist")

        # Test Sprinter (default fallback)
        style6 = determine_play_style(
            weeks_active=10,
            weeks_goal_met=4,
            balanced_weeks=2,
            early_matches=2,
            late_matches=2,
            total_matches=10,
            champion_hours={"c1": 5.0, "c2": 5.0}
        )
        self.assertEqual(style6, "The Sprinter")

    def test_checkup_window(self):
        """
        Checkup opens Sunday 16:00 to Monday 23:59.
        """
        # Sunday 15:30 -> False
        sun_early = datetime(2026, 11, 22, 15, 30, 0)
        self.assertFalse(is_checkup_open(sun_early))

        # Sunday 16:00 -> True
        sun_open = datetime(2026, 11, 22, 16, 0, 0)
        self.assertTrue(is_checkup_open(sun_open))

        # Sunday 22:00 -> True
        sun_night = datetime(2026, 11, 22, 22, 0, 0)
        self.assertTrue(is_checkup_open(sun_night))

        # Monday 10:00 -> True
        mon_day = datetime(2026, 11, 23, 10, 0, 0)
        self.assertTrue(is_checkup_open(mon_day))

        # Monday 23:59 -> True
        mon_late = datetime(2026, 11, 23, 23, 59, 0)
        self.assertTrue(is_checkup_open(mon_late))

        # Tuesday 00:01 -> False
        tue_closed = datetime(2026, 11, 24, 0, 1, 0)
        self.assertFalse(is_checkup_open(tue_closed))

    def test_submit_checkup_flow(self):
        """
        Submitting checkup:
        1. Awards +10 CP (outside daily cap)
        2. Updates champion goals
        3. Pins commit card
        """
        cur_week = to_logical_week_start(now_utc()).isoformat()
        res = submit_checkup(
            {
                "week_start": cur_week,
                "worked_note": "Focused well in the morning",
                "blocked_note": "Too much noise",
                "change_note": "Use noise canceling headphones",
                "prev_change_helped": "yes",
                "main_quest_title": "Finish Chapter 4",
                "champion_plans": [
                    {"champion_id": "c1", "weekly_goal": 5, "mode": "ranked"},
                    {"champion_id": "c2", "weekly_goal": 3, "mode": "ranked"}
                ]
            },
            events_dir=self.events_dir,
            db_path=self.db_path
        )
        self.assertTrue(res["success"])
        self.assertEqual(res["cp_awarded"], 10)

        # Check DB updated
        conn = init_db(self.db_path)
        c1 = conn.execute("SELECT weekly_goal FROM champions WHERE id = 'c1'").fetchone()
        self.assertEqual(c1["weekly_goal"], 5)

        pinned = conn.execute("SELECT value FROM settings WHERE key = 'pinned_checkup'").fetchone()
        self.assertIsNotNone(pinned)
        pinned_data = json.loads(pinned["value"])
        self.assertEqual(pinned_data["change_note"], "Use noise canceling headphones")
        conn.close()


if __name__ == "__main__":
    unittest.main()
