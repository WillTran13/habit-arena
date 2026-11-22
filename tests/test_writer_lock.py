"""
The writer lock (docs/SWIFT_TRANSITION.md, section 9): events/.writer names the one app
that may write. Python writes when there is no lock file or the lock names "python".
When the lock names another app, Python only reads: no event lines, no iPhone pull,
no summary.json, no backups, no restore. Its API answers 409 with code "read_only".
"""
import _sandbox  # noqa: F401  (temporary data folder and fixed time zone)

import json
import os
import shutil
import sys
import tempfile
import threading
import unittest
import urllib.error
import urllib.request
from http.server import ThreadingHTTPServer
from pathlib import Path

sys.path.insert(0, str(Path(__file__).parent.parent))

from core import backup, events, sync  # noqa: E402
from core.events import WriteRefused, append_event, can_write, create_event, writer_lock_owner  # noqa: E402


def _lines(folder: Path) -> int:
    return sum(len([x for x in f.read_text(encoding="utf-8").splitlines() if x.strip()])
               for f in folder.glob("*.jsonl"))


class TestWriterLockFile(unittest.TestCase):
    def setUp(self):
        self.dir = Path(tempfile.mkdtemp(prefix="ha-lock-"))

    def tearDown(self):
        shutil.rmtree(self.dir, ignore_errors=True)

    def lock(self, text: str):
        (self.dir / ".writer").write_text(text, encoding="utf-8")

    def test_no_lock_file_python_writes(self):
        self.assertIsNone(writer_lock_owner(str(self.dir)))
        self.assertTrue(can_write(str(self.dir)))
        append_event(create_event("settings_updated", {"x": 1}), events_dir=str(self.dir))
        self.assertEqual(_lines(self.dir), 1)

    def test_lock_names_python(self):
        self.lock('{"app": "python", "since": "2026-11-22T15:00:00+00:00"}')
        self.assertEqual(writer_lock_owner(str(self.dir)), "python")
        self.assertTrue(can_write(str(self.dir)))
        append_event(create_event("settings_updated", {"x": 1}), events_dir=str(self.dir))
        self.assertEqual(_lines(self.dir), 1)

    def test_lock_names_swift_refuses_and_writes_nothing(self):
        self.lock('{"app": "swift", "since": "2026-11-22T15:00:00+00:00"}')
        self.assertEqual(writer_lock_owner(str(self.dir)), "swift")
        self.assertFalse(can_write(str(self.dir)))
        with self.assertRaises(WriteRefused):
            append_event(create_event("settings_updated", {"x": 1}), events_dir=str(self.dir))
        self.assertEqual(list(self.dir.glob("*.jsonl")), [])

    def test_unreadable_lock_refuses(self):
        # A lock file that exists but can't be read is never a yes.
        self.lock("not json")
        self.assertFalse(can_write(str(self.dir)))
        self.lock('{"app": 3}')
        self.assertFalse(can_write(str(self.dir)))


class TestReadOnlyHousekeeping(unittest.TestCase):
    """Sync, summary and backups write files the other app owns after the switch."""

    def setUp(self):
        self.root = Path(tempfile.mkdtemp(prefix="ha-lock-sync-"))
        self.ev = self.root / "events"
        self.cloud = self.root / "icloud"
        self.bk = self.root / "backups"
        for d in (self.ev, self.cloud / "events", self.bk):
            d.mkdir(parents=True)
        self.db = str(self.root / "t.db")
        append_event(create_event("settings_updated", {"x": 1}), events_dir=str(self.ev))
        (self.cloud / "events" / "iphone.jsonl").write_text(
            json.dumps(create_event("care_logged", {"id": "c1", "action": "water"}, device="iphone")) + "\n",
            encoding="utf-8")
        (self.ev / ".writer").write_text('{"app": "swift"}', encoding="utf-8")

    def tearDown(self):
        shutil.rmtree(self.root, ignore_errors=True)

    def test_sync_neither_pulls_nor_pushes(self):
        with self.assertRaises(WriteRefused):
            sync.sync_device_events(icloud_events_dir=str(self.cloud / "events"),
                                    local_events_dir=str(self.ev), db_path=self.db)
        self.assertFalse((self.ev / "iphone.jsonl").exists())
        self.assertFalse((self.cloud / "events" / "mac.jsonl").exists())

    def test_summary_not_written(self):
        with self.assertRaises(WriteRefused):
            sync.export_summary_json(db_path=self.db, target_dir=str(self.cloud), local_fallback_dir=str(self.ev))
        self.assertFalse((self.cloud / "summary.json").exists())
        self.assertFalse((self.ev / "summary.json").exists())

    def test_backups_not_written(self):
        with self.assertRaises(WriteRefused):
            backup.create_backup(backup_dir=str(self.bk), events_dir=str(self.ev), db_path=self.db)
        self.assertIsNone(backup.ensure_weekly_backup(backup_dir=str(self.bk), events_dir=str(self.ev), db_path=self.db))
        self.assertEqual(list(self.bk.iterdir()), [])

    def test_restore_refused(self):
        (self.ev / ".writer").unlink()
        made = backup.create_backup(backup_dir=str(self.bk), events_dir=str(self.ev), db_path=self.db)
        (self.ev / ".writer").write_text('{"app": "swift"}', encoding="utf-8")
        before = (self.ev / "mac.jsonl").read_bytes()
        with self.assertRaises(WriteRefused):
            backup.restore_backup(made["file_path"], events_dir=str(self.ev), db_path=self.db, backup_dir=str(self.bk))
        self.assertEqual((self.ev / "mac.jsonl").read_bytes(), before)
        self.assertEqual(len(list(self.bk.glob("backup_*.json"))), 1)


class TestReadOnlyApi(unittest.TestCase):
    @classmethod
    def setUpClass(cls):
        from server import HabitArenaHandler
        cls.old_home = os.environ.get("HABIT_ARENA_HOME")
        cls.home = tempfile.mkdtemp(prefix="habit-arena-lock-api-")
        os.environ["HABIT_ARENA_HOME"] = cls.home
        cls.httpd = ThreadingHTTPServer(("127.0.0.1", 0), HabitArenaHandler)
        cls.base = f"http://127.0.0.1:{cls.httpd.server_address[1]}"
        threading.Thread(target=cls.httpd.serve_forever, daemon=True).start()

    @classmethod
    def tearDownClass(cls):
        cls.httpd.shutdown()
        cls.httpd.server_close()
        os.environ["HABIT_ARENA_HOME"] = cls.old_home or ""
        shutil.rmtree(cls.home, ignore_errors=True)

    def call(self, path, data=None):
        req = urllib.request.Request(self.base + path, data=json.dumps(data).encode() if data is not None else None,
                                     headers={"Content-Type": "application/json"},
                                     method="POST" if data is not None else "GET")
        try:
            with urllib.request.urlopen(req, timeout=10) as r:
                return r.status, json.loads(r.read())
        except urllib.error.HTTPError as err:
            return err.code, json.loads(err.read())

    def test_post_is_409_and_log_stays_the_same(self):
        status, res = self.call("/api/champions", {"name": "Before", "role": "School", "weekly_goal": 3})
        self.assertEqual(status, 200, res)
        ev_dir = events.get_events_dir()
        lock = ev_dir / ".writer"
        lock.write_text('{"app": "swift"}', encoding="utf-8")
        try:
            before = _lines(ev_dir)
            status, res = self.call("/api/champions", {"name": "After", "role": "School", "weekly_goal": 3})
            self.assertEqual(status, 409, res)
            self.assertEqual(res["code"], "read_only")
            self.assertFalse(res["success"])
            status, res = self.call("/api/backups/create", {})
            self.assertEqual(status, 409, res)
            self.assertEqual(_lines(ev_dir), before)
            # Reading still works.
            status, state = self.call("/api/state")
            self.assertEqual(status, 200)
            self.assertIn("Before", [c["name"] for c in state["champions"]])
        finally:
            lock.unlink()
        status, res = self.call("/api/champions", {"name": "Again", "role": "School", "weekly_goal": 3})
        self.assertEqual(status, 200, res)



class TestWriterTool(unittest.TestCase):
    """apple/tools/writer.py: switch to swift (a backup first), and back to python."""

    def test_switch_and_back(self):
        sys.path.insert(0, str(Path(__file__).parent.parent / "apple" / "tools"))
        import writer
        ev = events.get_events_dir()
        lock = ev / ".writer"
        bk = backup.get_backups_dir()
        before = len(list(bk.glob("backup_*.json")))
        try:
            self.assertEqual(writer.main(["writer.py", "swift"]), 0)
            self.assertEqual(writer_lock_owner(), "swift")
            self.assertFalse(can_write())
            self.assertEqual(len(list(bk.glob("backup_*.json"))), before + 1)
            # Already swift: no backup this time (Python may not write one).
            self.assertEqual(writer.main(["writer.py", "swift"]), 0)
            self.assertEqual(len(list(bk.glob("backup_*.json"))), before + 1)
            self.assertEqual(writer.main(["writer.py", "python"]), 0)
            self.assertTrue(can_write())
            self.assertEqual(writer.main(["writer.py", "nobody"]), 2)
        finally:
            if lock.exists():
                lock.unlink()


if __name__ == "__main__":
    unittest.main()
