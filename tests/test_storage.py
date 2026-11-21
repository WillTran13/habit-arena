"""
Storage layout and the safe move (Revision 6, docs/DATA_AND_BACKUP.md).

The move test runs tools/storage.py on a throwaway copy of the code, with a fake
home folder, so it never touches real data, the real storage file, or iCloud Drive.
"""
import _sandbox  # noqa: F401

import json
import os
import shutil
import subprocess
import sys
import tempfile
import unittest
from pathlib import Path

ROOT = Path(__file__).parent.parent
sys.path.insert(0, str(ROOT))

from core import paths  # noqa: E402


class TestLayout(unittest.TestCase):
    def test_tests_never_read_the_storage_file(self):
        self.assertTrue(paths.is_sandboxed())
        self.assertEqual(paths.storage_config(), {})
        self.assertEqual(paths.location("events"), paths.data_home() / "events")
        self.assertEqual(paths.location("cloud"), paths.data_home() / "icloud" / "HabitArena")

    def test_storage_file_sets_each_folder(self):
        tmp = Path(tempfile.mkdtemp())
        sf = tmp / "storage.json"
        sf.write_text(json.dumps({"events": str(tmp / "ev"), "data": str(tmp / "db"), "junk": "x"}))
        saved = {k: os.environ.get(k) for k in ("HABIT_ARENA_HOME", "HABIT_ARENA_STORAGE_FILE")}
        try:
            os.environ.pop("HABIT_ARENA_HOME")
            os.environ["HABIT_ARENA_STORAGE_FILE"] = str(sf)
            self.assertEqual(paths.storage_config(), {"events": str(tmp / "ev"), "data": str(tmp / "db")})
            self.assertEqual(paths.location("events"), tmp / "ev")
            self.assertEqual(paths.db_file(), tmp / "db" / "habit_arena.db")
            self.assertEqual(paths.location("backups"), paths.PROJECT_ROOT / "backups")   # not set: old place
            sf.write_text("{ broken")
            self.assertEqual(paths.storage_config(), {})                                   # a broken file is ignored
        finally:
            for k, v in saved.items():
                if v is None:
                    os.environ.pop(k, None)
                else:
                    os.environ[k] = v
            shutil.rmtree(tmp, ignore_errors=True)


class TestMove(unittest.TestCase):
    def setUp(self):
        self.tmp = Path(tempfile.mkdtemp(prefix="ha-move-"))
        self.code = self.tmp / "code"
        shutil.copytree(ROOT, self.code, ignore=shutil.ignore_patterns(
            ".git", "events", "data", "backups", "__pycache__", "tests", "static", "shots*"))
        (self.code / "events").mkdir()
        demo = ROOT / "contract" / "cases" / "two-devices" / "events"
        for f in demo.glob("*.jsonl"):
            shutil.copy2(f, self.code / "events" / f.name)
        (self.code / "backups").mkdir()
        (self.code / "backups" / "backup_1.json").write_text('{"version": 2}')
        self.home = self.tmp / "home"
        (self.home / "Library" / "Mobile Documents" / "com~apple~CloudDocs").mkdir(parents=True)

    def tearDown(self):
        shutil.rmtree(self.tmp, ignore_errors=True)

    def run_tool(self, *args):
        env = {k: v for k, v in os.environ.items() if k not in ("HABIT_ARENA_HOME", "HABIT_ARENA_STORAGE_FILE")}
        env["HOME"] = str(self.home)
        return subprocess.run([sys.executable, str(self.code / "tools" / "storage.py"), *args],
                              capture_output=True, text=True, env=env, timeout=120)

    def test_dry_run_changes_nothing(self):
        out = self.run_tool("move", "--dry-run")
        self.assertEqual(out.returncode, 0, out.stderr + out.stdout)
        self.assertIn("would copy", out.stdout)
        self.assertFalse((self.home / "Library" / "Application Support" / "HabitArena").exists())

    def test_move_copies_checks_and_switches(self):
        out = self.run_tool("move")
        self.assertEqual(out.returncode, 0, out.stderr + out.stdout)
        self.assertIn("totals match", out.stdout)
        support = self.home / "Library" / "Application Support" / "HabitArena"
        cfg = json.loads((support / "storage.json").read_text())
        self.assertEqual(Path(cfg["events"]), support / "events")
        self.assertEqual(sorted(p.name for p in (support / "events").glob("*.jsonl")), ["iphone.jsonl", "mac.jsonl"])
        cloud = self.home / "Library" / "Mobile Documents" / "com~apple~CloudDocs" / "HabitArena"
        self.assertTrue((cloud / "backups" / "backup_1.json").exists())
        self.assertTrue((self.code / "events" / "mac.jsonl").exists())       # nothing deleted
        again = self.run_tool("move")
        self.assertNotEqual(again.returncode, 0)                              # a second move needs --force
        self.assertIn("Already moved", again.stdout + again.stderr)
        st = self.run_tool("status")
        self.assertIn("(in use)", st.stdout)

    def test_a_different_file_at_the_target_stops_the_move(self):
        support = self.home / "Library" / "Application Support" / "HabitArena" / "events"
        support.mkdir(parents=True)
        (support / "mac.jsonl").write_text("something else\n")
        out = self.run_tool("move")
        self.assertNotEqual(out.returncode, 0)
        self.assertIn("already exists and is different", out.stdout + out.stderr)
        self.assertFalse((support.parent / "storage.json").exists())


if __name__ == "__main__":
    unittest.main()
