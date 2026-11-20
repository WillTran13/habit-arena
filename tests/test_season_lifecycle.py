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
    get_season_for_date,
    calculate_season_reset,
    generate_season_recap,
    generate_year_wrapped,
    check_and_apply_season_transition,
    get_unlocks_status
)


class TestSeasonLifecycle(unittest.TestCase):
    def setUp(self):
        self.test_dir = tempfile.mkdtemp()
        self.db_path = str(Path(self.test_dir) / "test_seasons.db")
        self.events_dir = str(Path(self.test_dir) / "events")
        Path(self.events_dir).mkdir(parents=True, exist_ok=True)
        init_db(self.db_path)

        # Create 2 champions
        ev_c1 = create_event("champion_created", {
            "id": "c_ds", "name": "Deep Learning", "role": "School", "weekly_goal": 4
        }, device="mac")
        ev_c2 = create_event("champion_created", {
            "id": "c_fit", "name": "Running", "role": "Health", "weekly_goal": 3
        }, device="mac")
        append_event(ev_c1, device="mac", events_dir=self.events_dir)
        append_event(ev_c2, device="mac", events_dir=self.events_dir)
        rebuild_database(events_dir=self.events_dir, db_path=self.db_path)

    def tearDown(self):
        shutil.rmtree(self.test_dir)

    def test_season_recap_8_cards(self):
        """
        Verify Section 4l Level 3 Season Recap generates exactly 8 cards.
        """
        recap = generate_season_recap(season_num=2, year=2026, db_path=self.db_path)
        self.assertEqual(len(recap["cards"]), 8)
        self.assertEqual(recap["season_number"], 2)
        self.assertEqual(recap["cards"][0]["title"], "Season Summary")
        self.assertEqual(recap["cards"][7]["title"], "Play Style & Roster Plan")

    def test_year_wrapped_12_cards(self):
        """
        Verify Section 4l Level 4 Year Wrapped generates exactly 12 cards.
        """
        wrapped = generate_year_wrapped(year=2026, db_path=self.db_path)
        self.assertEqual(len(wrapped["cards"]), 12)
        self.assertEqual(wrapped["year"], 2026)
        self.assertIn("books", wrapped["cards"][0]["subtitle"])
        self.assertEqual(wrapped["cards"][11]["title"], "One Goal for Next Year")

    def test_season_transition_and_snapshot(self):
        """
        Verify automatic season transition saves snapshots and resets ranks idempotently.
        """
        # Run transition for May 1 (Season 1 -> Season 2 boundary)
        res = check_and_apply_season_transition(
            current_date=date(2026, 5, 2),
            events_dir=self.events_dir,
            db_path=self.db_path
        )
        self.assertTrue(res["transition_occurred"])
        self.assertEqual(res["new_season"]["number"], 2)

        # Verify snapshot was saved in SQLite
        conn = init_db(self.db_path)
        row = conn.execute("SELECT * FROM season_snapshots WHERE season_number = 1").fetchone()
        self.assertIsNotNone(row)
        conn.close()

        # Running again on the same date is idempotent (no-op)
        res2 = check_and_apply_season_transition(
            current_date=date(2026, 5, 2),
            events_dir=self.events_dir,
            db_path=self.db_path
        )
        self.assertFalse(res2["transition_occurred"])

    def test_cosmetic_unlocks_schedule(self):
        """
        Verify Section 4o cosmetic unlocks:
        Milestone hours 10, 25, 50, 100, 250, 500 and themes.
        """
        unlocks = get_unlocks_status(db_path=self.db_path)
        self.assertIn("milestones", unlocks)
        self.assertIn("themes", unlocks)
        self.assertEqual(len(unlocks["milestones"]), 6)


if __name__ == "__main__":
    unittest.main()
