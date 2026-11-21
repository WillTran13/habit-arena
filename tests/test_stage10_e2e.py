"""
End-to-End Tests for Stage 10: iPhone & iCloud Sync Lifecycle (Section 4n).
Simulates full multi-device workflow:
1. Mac creates champions and initial state.
2. iPhone performs mobile operations (Match win, Care action, Quest capture) via Shortcuts.
3. iCloud folder synchronization pulls events and resolves state.
4. Summary JSON is exported with exact fields for iOS Lock Screen & Widgets.
"""
import _sandbox  # noqa: F401  (temporary data folder and fixed time zone)

import unittest
import tempfile
import shutil
import json
from pathlib import Path
from datetime import datetime, timezone, timedelta

from core.clock import now_utc
from core.events import create_event, append_event, rebuild_database
from core.database import init_db
from core.queries import get_current_app_state
from core.sync import (
    generate_summary_json,
    export_summary_json,
    sync_device_events,
    get_sync_status,
)
from shortcuts.generate_shortcuts import simulate_shortcut_event


class TestStage10EndToEnd(unittest.TestCase):
    def setUp(self):
        self.test_dir = tempfile.mkdtemp()
        self.events_dir = str(Path(self.test_dir) / "events")
        self.icloud_dir = str(Path(self.test_dir) / "iCloud_Drive")
        self.db_path = str(Path(self.test_dir) / "test_arena.db")

        Path(self.events_dir).mkdir(parents=True, exist_ok=True)
        Path(self.icloud_dir).mkdir(parents=True, exist_ok=True)

        conn = init_db(self.db_path)
        conn.close()

        # Create champion on Mac
        ev_champ = create_event("champion_created", {
            "id": "c_systems",
            "name": "Distributed Systems",
            "role": "Architect",
            "mode": "ranked",
            "weekly_goal": 4,
            "default_duration": 25,
            "banked_section": "data",
            "color": "#F5A623",
            "icon": "server"
        }, device="mac")
        append_event(ev_champ, device="mac", events_dir=self.events_dir)
        rebuild_database(events_dir=self.events_dir, db_path=self.db_path)

    def tearDown(self):
        shutil.rmtree(self.test_dir, ignore_errors=True)

    def test_full_stage10_cross_device_sync_lifecycle(self):
        # Step 1: Mac logs a match
        now = now_utc()
        m_start = (now - timedelta(minutes=25)).isoformat()
        m_end = now.isoformat()

        ev_mac = create_event("match_finished", {
            "id": "m_mac_stage10",
            "champion_id": "c_systems",
            "start_time": m_start,
            "end_time": m_end,
            "duration_minutes": 25,
            "outcome": "shipped",
            "lp_earned": 35,
            "is_win": True,
            "note": "Raft consensus implementation"
        }, device="mac")
        append_event(ev_mac, device="mac", events_dir=self.events_dir)
        rebuild_database(events_dir=self.events_dir, db_path=self.db_path)

        # Step 2: iPhone logs 2 events while away from desk (in iCloud folder)
        icloud_events = Path(self.icloud_dir) / "events"
        icloud_events.mkdir(parents=True, exist_ok=True)

        simulate_shortcut_event(
            shortcut_id="finish_match",
            params={
                "champion_id": "c_systems",
                "outcome": "progress",
                "duration_minutes": 25,
                "note": "Read Paxos vs Raft paper on phone",
                "blocker_note": ""
            },
            events_dir=str(icloud_events)
        )

        simulate_shortcut_event(
            shortcut_id="log_care",
            params={"action_type": "walk_break"},
            events_dir=str(icloud_events)
        )

        # Step 3: Run two-way sync
        sync_result = sync_device_events(
            icloud_events_dir=str(icloud_events),
            local_events_dir=self.events_dir,
            db_path=self.db_path,
            summary_target_dir=self.icloud_dir
        )

        self.assertTrue(sync_result["success"])
        self.assertGreaterEqual(sync_result["new_events_processed"], 2)

        # Step 4: Verify summary.json was generated and has accurate data
        summary_path = Path(self.icloud_dir) / "summary.json"
        self.assertTrue(summary_path.exists())

        with open(summary_path, "r", encoding="utf-8") as f:
            summary_data = json.load(f)

        # Champion rank and streak updated
        systems_champ = next(c for c in summary_data["champions"] if c["id"] == "c_systems")
        self.assertGreaterEqual(systems_champ["season_lp"], 55) # 35 + 20
        self.assertEqual(systems_champ["wins_this_week"], 2)

        # Balance updated with iPhone care points (10 CP for walk)
        self.assertGreaterEqual(summary_data["balance"]["today_cp"], 10)

        # Daily streak active today
        self.assertTrue(summary_data["daily_streak"]["is_active_today"])
        self.assertGreaterEqual(summary_data["daily_streak"]["total_wins"], 1)

        # Step 5: Verify sync status helper
        status = get_sync_status(
            db_path=self.db_path,
            icloud_dir=self.icloud_dir,
            local_events_dir=self.events_dir
        )
        self.assertTrue(status["is_configured"])
        self.assertTrue(status["has_summary_file"])
        self.assertIn("last_sync", status)


if __name__ == "__main__":
    unittest.main()
