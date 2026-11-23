"""
The backup schedule (section 4k item 7, changed November 23, 2026 at Will's request).

- A backup is due when the newest is backup.every_minutes old AND the event log changed.
- Old backups thin out like Time Machine: every copy from the last keep_all_hours, then
  the newest of each day for keep_daily_days, then the newest of each week for
  keep_weekly_weeks. The newest backup always stays.
- A backup is read back and checked before it takes its place. A copy that does not
  check out is thrown away and no older backup is removed.
"""
import _sandbox  # noqa: F401

import json
import shutil
import sys
import tempfile
import unittest
from datetime import datetime, timedelta
from pathlib import Path
from unittest import mock

sys.path.insert(0, str(Path(__file__).parent.parent))

from core import backup  # noqa: E402
from core.backup import create_backup, ensure_backup, keep_plan, list_backups  # noqa: E402
from core.database import init_db  # noqa: E402
from core.events import append_event, create_event, rebuild_database  # noqa: E402
from core.scoring import load_rules  # noqa: E402

CFG = load_rules()["backup"]
NOW = datetime(2026, 11, 23, 12, 0, 0)


def _name(at: datetime) -> str:
    return f"backup_{at.strftime('%Y-%m-%d_%H%M%S_%f')}.json"


class TestRulesLiveInRulesJson(unittest.TestCase):
    def test_keys(self):
        for key in ("every_minutes", "keep_all_hours", "keep_daily_days", "keep_weekly_weeks"):
            self.assertIn(key, CFG)
            self.assertGreater(CFG[key], 0)


class TestKeepPlan(unittest.TestCase):
    """keep_plan(stamps, now, cfg) answers, for each backup, whether it stays."""

    cfg = {"keep_all_hours": 24, "keep_daily_days": 30, "keep_weekly_weeks": 12}

    def plan(self, stamps):
        return keep_plan(stamps, NOW, self.cfg)

    def test_everything_from_the_last_24_hours_stays(self):
        stamps = [NOW - timedelta(hours=h) for h in range(0, 24)]
        self.assertEqual(self.plan(stamps), [True] * 24)

    def test_older_than_a_day_keeps_the_newest_of_each_day(self):
        day = NOW - timedelta(days=3)
        stamps = [day.replace(hour=9), day.replace(hour=14), day.replace(hour=22)]
        self.assertEqual(self.plan(stamps), [False, False, True])

    def test_older_than_30_days_keeps_the_newest_of_each_week(self):
        monday = datetime(2026, 9, 14, 10, 0, 0)   # a Monday, 10 weeks before NOW
        stamps = [monday, monday + timedelta(days=2), monday + timedelta(days=6, hours=3),
                  monday + timedelta(days=7)]      # the last one starts the next week
        self.assertEqual(self.plan(stamps), [False, False, True, True])

    def test_older_than_12_weeks_goes(self):
        stamps = [NOW - timedelta(weeks=12, days=1), NOW - timedelta(hours=1)]
        self.assertEqual(self.plan(stamps), [False, True])

    def test_the_newest_always_stays(self):
        self.assertEqual(self.plan([NOW - timedelta(days=400)]), [True])
        self.assertEqual(self.plan([NOW - timedelta(days=500), NOW - timedelta(days=400)]), [False, True])

    def test_a_clock_set_back_removes_nothing(self):
        self.assertEqual(self.plan([NOW + timedelta(days=2), NOW + timedelta(hours=1)]), [True, True])

    def test_order_of_the_list_does_not_matter(self):
        day = NOW - timedelta(days=5)
        a = [day.replace(hour=8), NOW - timedelta(hours=2), day.replace(hour=20)]
        self.assertEqual(self.plan(a), [False, True, True])

    def test_at_most_one_per_step_over_a_long_time(self):
        stamps = [NOW - timedelta(hours=h) for h in range(0, 24 * 120)]   # hourly for 120 days
        kept = sum(self.plan(stamps))
        self.assertLessEqual(kept, 24 + 30 + 12 + 2)
        self.assertGreaterEqual(kept, 24 + 29 + 7)


class _Folder(unittest.TestCase):
    def setUp(self):
        self.tmp = Path(tempfile.mkdtemp(prefix="ha-bs-"))
        self.db = str(self.tmp / "data" / "t.db")
        self.ev = self.tmp / "events"
        self.bk = self.tmp / "backups"
        for p in (self.tmp / "data", self.ev, self.bk):
            p.mkdir(parents=True)
        init_db(self.db)
        self.log("c_a")

    def tearDown(self):
        shutil.rmtree(self.tmp, ignore_errors=True)

    def log(self, cid):
        ev = create_event("champion_created", {"id": cid, "name": cid, "role": "School"}, device="mac")
        append_event(ev, device="mac", events_dir=str(self.ev))
        rebuild_database(events_dir=str(self.ev), db_path=self.db)

    def make(self, **kw):
        return create_backup(backup_dir=str(self.bk), events_dir=str(self.ev), db_path=self.db, **kw)

    def ensure(self):
        return ensure_backup(backup_dir=str(self.bk), events_dir=str(self.ev), db_path=self.db)

    def names(self):
        return sorted(p.name for p in self.bk.glob("backup_*.json"))

    def age(self, file_name, **delta):
        """Give a backup an older name, as if it was made that long ago."""
        old = self.bk / file_name
        new = self.bk / _name(datetime.now() - timedelta(**delta))
        old.rename(new)
        return new.name


class TestWhenABackupIsDue(_Folder):
    def test_first_run_makes_one(self):
        made = self.ensure()
        self.assertTrue(made and made["success"])
        self.assertEqual(len(self.names()), 1)

    def test_nothing_new_makes_none_however_old(self):
        first = self.ensure()
        self.age(first["file_name"], days=3)
        self.assertIsNone(self.ensure())
        self.assertEqual(len(self.names()), 1)

    def test_a_change_waits_for_every_minutes(self):
        self.ensure()
        self.log("c_b")
        self.assertIsNone(self.ensure(), "the newest backup is only seconds old")
        self.assertEqual(len(self.names()), 1)

    def test_a_change_after_every_minutes_makes_one(self):
        first = self.ensure()
        self.age(first["file_name"], minutes=CFG["every_minutes"] + 1)
        self.log("c_b")
        made = self.ensure()
        self.assertTrue(made and made["success"])
        self.assertEqual(made["events_count"], 2)
        self.assertEqual(len(self.names()), 2)

    def test_a_manual_backup_counts_as_the_newest(self):
        self.make()
        self.log("c_b")
        self.assertIsNone(self.ensure())

    def test_lost_state_file_means_back_up_again(self):
        first = self.ensure()
        self.age(first["file_name"], minutes=CFG["every_minutes"] + 1)
        backup.state_file(self.db).unlink()
        self.assertTrue(self.ensure())


class TestThinningOnDisk(_Folder):
    def test_fourteen_in_a_row_all_stay(self):
        """Before: the newest 12 stayed. Now every copy from the last keep_all_hours stays."""
        for _ in range(14):
            self.make()
        self.assertEqual(len(self.names()), 14)

    def test_old_copies_thin_out_when_a_new_one_is_made(self):
        day = datetime.now() - timedelta(days=4)
        for hour in (8, 12, 20):
            (self.bk / _name(day.replace(hour=hour, minute=0, second=0, microsecond=0))).write_text("{}", encoding="utf-8")
        self.make()
        left = self.names()
        self.assertEqual(len(left), 2)
        self.assertIn(_name(day.replace(hour=20, minute=0, second=0, microsecond=0)), left)

    def test_a_file_with_another_name_is_never_touched(self):
        (self.bk / "notes.txt").write_text("mine", encoding="utf-8")
        (self.bk / "backup_from_a_friend.json").write_text("{}", encoding="utf-8")
        self.make()
        self.assertTrue((self.bk / "notes.txt").exists())
        self.assertTrue((self.bk / "backup_from_a_friend.json").exists())


class TestABackupIsChecked(_Folder):
    def test_result_says_checked_and_no_temporary_file_stays(self):
        made = self.make()
        self.assertTrue(made["checked"])
        self.assertEqual([p.name for p in self.bk.iterdir() if p.name.startswith(".")], [])
        data = json.loads((self.bk / made["file_name"]).read_text(encoding="utf-8"))
        self.assertEqual(data["events_count"], len(data["events"]))

    def test_a_copy_that_does_not_check_out_is_thrown_away(self):
        day = datetime.now() - timedelta(days=4)
        old = [_name(day.replace(hour=h, minute=0, second=0, microsecond=0)) for h in (8, 20)]
        for n in old:
            (self.bk / n).write_text("{}", encoding="utf-8")
        with mock.patch.object(backup, "_reads_back", return_value=False):
            with self.assertRaises(OSError):
                self.make()
        self.assertEqual(self.names(), sorted(old), "no new file, and nothing old was removed")
        self.assertEqual([p.name for p in self.bk.iterdir() if p.name.startswith(".")], [])


if __name__ == "__main__":
    unittest.main()
