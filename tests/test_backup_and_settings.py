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
from core.backup import create_backup, list_backups, restore_backup
from core.codex import get_codex_chapters


class TestBackupAndCodex(unittest.TestCase):
    def setUp(self):
        self.test_dir = tempfile.mkdtemp()
        self.db_path = str(Path(self.test_dir) / "test_backup.db")
        self.events_dir = str(Path(self.test_dir) / "events")
        self.backup_dir = str(Path(self.test_dir) / "backups")
        Path(self.events_dir).mkdir(parents=True, exist_ok=True)
        Path(self.backup_dir).mkdir(parents=True, exist_ok=True)
        init_db(self.db_path)

        # Create champion
        ev_c = create_event("champion_created", {
            "id": "c_ml", "name": "Machine Learning", "role": "School"
        }, device="mac")
        append_event(ev_c, device="mac", events_dir=self.events_dir)
        rebuild_database(events_dir=self.events_dir, db_path=self.db_path)

    def tearDown(self):
        shutil.rmtree(self.test_dir)

    def test_codex_11_chapters(self):
        """
        Verify Section 4h has all 11 chapters with live values.
        """
        chapters = get_codex_chapters()
        self.assertEqual(len(chapters), 15)  # 11 from 4h, plus Rewards (Revision 5), Wellbeing, Target End Dates and the Insider (November 2026)
        self.assertEqual(chapters[0]["title"], "Quick Start")
        self.assertEqual(chapters[-1]["title"], "Changelog")

    def test_backup_creation_and_content(self):
        """
        Section 4k #7 (schedule changed November 23, 2026): every backup from the last
        keep_all_hours stays. The thinning rules are in tests/test_backup_schedule.py.
        """
        for i in range(14):
            create_backup(backup_dir=self.backup_dir, events_dir=self.events_dir, db_path=self.db_path)

        backups = list_backups(backup_dir=self.backup_dir)
        self.assertEqual(len(backups), 14, "Backups made minutes apart all stay")

        # Verify backup content
        latest = backups[0]
        with open(latest["file_path"], "r", encoding="utf-8") as f:
            data = json.load(f)
            self.assertIn("events", data)
            self.assertIn("timestamp", data)


if __name__ == "__main__":
    unittest.main()
