import _sandbox  # noqa: F401  (temporary data folder and fixed time zone)
import unittest
from datetime import datetime, date, timedelta, time
import tempfile
import shutil
from pathlib import Path
import sys

sys.path.insert(0, str(Path(__file__).parent.parent))

from core.vitality import (
    log_care_action,
    get_daily_cp_total,
    check_overload_condition,
    apply_balanced_week_bonus,
    accept_overload_rest_day
)
from core.database import init_db
from core.scoring import score_match


class TestVitalityAndBalance(unittest.TestCase):
    def setUp(self):
        self.test_dir = tempfile.mkdtemp()
        self.db_path = Path(self.test_dir) / "test_vitality.db"
        self.events_dir = Path(self.test_dir) / "events"
        self.events_dir.mkdir(parents=True, exist_ok=True)
        init_db(str(self.db_path))

    def tearDown(self):
        shutil.rmtree(self.test_dir)

    def test_daily_cp_cap_60(self):
        """
        Section 4i: Daily cap: 60 CP.
        """
        # Log workout (+20 CP)
        r1 = log_care_action("workout_or_run", events_dir=str(self.events_dir), db_path=str(self.db_path))
        self.assertEqual(r1["cp_awarded"], 20)

        # Log sleep in window (+15 CP) -> total 35
        r2 = log_care_action("sleep_in_window", events_dir=str(self.events_dir), db_path=str(self.db_path))
        self.assertEqual(r2["cp_awarded"], 15)

        # Log another workout (+20 CP) -> total 55
        r3 = log_care_action("workout_or_run", events_dir=str(self.events_dir), db_path=str(self.db_path))
        self.assertEqual(r3["cp_awarded"], 20)

        # Log meal (+10 CP) -> 55 + 10 = 65, but capped at 60 CP! So only +5 awarded.
        r4 = log_care_action("meal_outside_people", events_dir=str(self.events_dir), db_path=str(self.db_path))
        self.assertEqual(r4["cp_awarded"], 5)
        self.assertEqual(r4["total_today_cp"], 60)

        # Any further care today awards 0 CP (cap reached)
        r5 = log_care_action("recall_break_finished", events_dir=str(self.events_dir), db_path=str(self.db_path))
        self.assertEqual(r5["cp_awarded"], 0)
        self.assertTrue(r5["cap_reached"])

    def test_balanced_week_bonus(self):
        """
        CP share >= 25% awards +20 LP to champions meeting their goal.
        """
        # 100 LP, 40 CP -> total 140 -> CP is 40/140 = 28.5% (>=25% is Balanced Week)
        bonuses = apply_balanced_week_bonus(
            weekly_lp=100,
            weekly_cp=40,
            champions_meeting_goal=["c_deep_learning", "c_reading"],
            events_dir=str(self.events_dir),
            db_path=str(self.db_path)
        )
        self.assertTrue(bonuses["is_balanced_week"])
        self.assertEqual(len(bonuses["champions_awarded"]), 2)
        self.assertEqual(bonuses["lp_per_champion"], 20)

    def test_overload_guard_two_weeks(self):
        """
        If CP share stays under 15% for 2 weeks in a row, triggers overload warning card.
        Accepting gives a free shield and logs a rest day (+10 CP).
        """
        # Week 1: 200 LP, 10 CP -> 4.7% CP (<15%)
        # Week 2: 180 LP, 15 CP -> 7.6% CP (<15%)
        history = [
            {"lp": 200, "cp": 10},
            {"lp": 180, "cp": 15}
        ]
        is_overload = check_overload_condition(history)
        self.assertTrue(is_overload)

        # Accept overload rest day -> a free shield now; the rest day's CP comes on the day itself
        # (November 25, 2026: a tap no longer gives rest-day CP; core/ledger.py refresh_auto_rest_days).
        res = accept_overload_rest_day(events_dir=str(self.events_dir), db_path=str(self.db_path))
        self.assertTrue(res["shield_granted"])
        self.assertNotIn("rest_day_cp", res)
        conn = init_db(str(self.db_path))
        rows = conn.execute("SELECT COUNT(*) FROM care_actions WHERE action_type = 'planned_rest_day'").fetchone()[0]
        conn.close()
        self.assertEqual(rows, 0)


if __name__ == "__main__":
    unittest.main()
