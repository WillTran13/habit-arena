"""
The nightly check (section 4t item 7; November 23, 2026, at Will's request).

Every night one job makes sure every copy is current, with or without an app open:
- data:   the event files go to the private data repo, and the push must work
- drill:  the copies are restored into throwaway folders and must give the live numbers
- backup: the newest iCloud backup must not be far behind a log that changed
- code:   commits not yet on GitHub are pushed (never forced, never committed for you)
The result is saved next to the data, and Settings shows it.
"""
import _sandbox  # noqa: F401

import json
import shutil
import subprocess
import sys
import tempfile
import unittest
from datetime import datetime, timedelta
from pathlib import Path

sys.path.insert(0, str(Path(__file__).parent.parent))

from core import backup, history, nightly, paths  # noqa: E402
from core.scoring import load_rules  # noqa: E402

CFG = load_rules()["backup"]["nightly"]
HAS_GIT = shutil.which("git") is not None


def _event_line(eid):
    return json.dumps({"event_id": eid, "device": "mac", "event_type": "care_action_logged",
                       "timestamp": "2026-11-20T18:00:00+00:00", "data": {"action_type": "workout"}}) + "\n"


def _git(cwd, *args):
    return subprocess.run(["git", "-c", "user.name=T", "-c", "user.email=t@localhost", *args],
                          cwd=str(cwd), capture_output=True, text=True)


class TestRules(unittest.TestCase):
    def test_numbers_live_in_rules_json(self):
        for key in ("hour", "minute", "backup_stale_hours", "push_code"):
            self.assertIn(key, CFG)

    def test_the_agent_runs_the_nightly_tool_at_the_hour_in_the_rules(self):
        plist = nightly.agent_plist("/usr/bin/python3", Path("/code"))
        self.assertEqual(plist["Label"], history.LABEL, "one launch agent: the Mac app's Copy now runs the whole check")
        self.assertEqual(plist["ProgramArguments"], ["/usr/bin/python3", "/code/tools/nightly.py", "run"])
        self.assertEqual(plist["StartCalendarInterval"], {"Hour": CFG["hour"], "Minute": CFG["minute"]})


@unittest.skipUnless(HAS_GIT, "git is not installed")
class TestCodeStep(unittest.TestCase):
    def setUp(self):
        self.tmp = Path(tempfile.mkdtemp(prefix="ha-code-"))
        self.remote = self.tmp / "code.git"
        subprocess.run(["git", "init", "-q", "--bare", str(self.remote)], check=True)
        self.repo = self.tmp / "code"
        self.repo.mkdir()
        _git(self.repo, "init", "-q")
        _git(self.repo, "symbolic-ref", "HEAD", "refs/heads/main")
        _git(self.repo, "remote", "add", "origin", str(self.remote))
        (self.repo / "a.txt").write_text("1\n", encoding="utf-8")
        _git(self.repo, "add", "-A")
        _git(self.repo, "commit", "-q", "-m", "one")
        _git(self.repo, "push", "-q", "-u", "origin", "main")

    def tearDown(self):
        shutil.rmtree(self.tmp, ignore_errors=True)

    def remote_log(self):
        out = subprocess.run(["git", "--git-dir", str(self.remote), "log", "--format=%s", "main"], capture_output=True, text=True)
        return out.stdout.split()

    def commit(self, text):
        (self.repo / "a.txt").write_text(text + "\n", encoding="utf-8")
        _git(self.repo, "add", "-A")
        _git(self.repo, "commit", "-q", "-m", text)

    def test_nothing_to_push(self):
        res = nightly.code_step(self.repo)
        self.assertTrue(res["ok"])
        self.assertEqual(res["pushed"], 0)

    def test_new_commits_are_pushed(self):
        self.commit("two")
        self.commit("three")
        res = nightly.code_step(self.repo)
        self.assertTrue(res["ok"], res)
        self.assertEqual(res["pushed"], 2)
        self.assertEqual(self.remote_log(), ["three", "two", "one"])

    def test_uncommitted_work_is_reported_and_never_committed(self):
        (self.repo / "a.txt").write_text("not committed\n", encoding="utf-8")
        (self.repo / "new.txt").write_text("x\n", encoding="utf-8")
        res = nightly.code_step(self.repo)
        self.assertTrue(res["ok"])
        self.assertEqual(res["uncommitted"], 2)
        self.assertEqual(self.remote_log(), ["one"])
        self.assertEqual(_git(self.repo, "status", "--porcelain").stdout.count("\n"), 2, "the work is as you left it")

    def test_a_failed_push_is_a_problem(self):
        self.commit("two")
        shutil.rmtree(self.remote)
        res = nightly.code_step(self.repo)
        self.assertIs(res["ok"], False)
        self.assertEqual(res["pushed"], 0)

    def test_a_rewritten_remote_is_never_forced(self):
        other = self.tmp / "other"
        subprocess.run(["git", "clone", "-q", "-b", "main", str(self.remote), str(other)], check=True)
        (other / "b.txt").write_text("theirs\n", encoding="utf-8")
        _git(other, "add", "-A")
        _git(other, "commit", "-q", "-m", "theirs")
        _git(other, "push", "-q", "origin", "main")
        self.commit("mine")
        res = nightly.code_step(self.repo)
        self.assertIs(res["ok"], False)
        self.assertEqual(self.remote_log(), ["theirs", "one"], "GitHub keeps what it had")

    def test_no_upstream_is_skipped(self):
        _git(self.repo, "checkout", "-q", "-b", "side")
        res = nightly.code_step(self.repo)
        self.assertIsNone(res["ok"])

    def test_not_a_repo_is_skipped(self):
        res = nightly.code_step(self.tmp)
        self.assertIsNone(res["ok"])

    def test_turned_off_in_the_rules(self):
        self.commit("two")
        res = nightly.code_step(self.repo, cfg={"push_code": False})
        self.assertIsNone(res["ok"])
        self.assertEqual(self.remote_log(), ["one"])


class TestBackupStep(unittest.TestCase):
    def setUp(self):
        self.events = paths.events_dir()
        self.clean()
        (self.events / "mac.jsonl").write_text(_event_line("e1"), encoding="utf-8")

    def tearDown(self):
        self.clean()

    def clean(self):
        for f in self.events.glob("*.jsonl"):
            f.unlink()
        for f in paths.backups_dir().glob("backup_*.json"):
            f.unlink()
        backup.state_file().unlink(missing_ok=True)

    def age_newest(self, hours):
        newest = sorted(paths.backups_dir().glob("backup_*.json"))[-1]
        at = datetime.now() - timedelta(hours=hours)
        newest.rename(newest.with_name(f"backup_{at.strftime(backup.NAME_FORMAT)}.json"))

    def test_a_fresh_backup_is_fine(self):
        backup.create_backup(reason="test")
        self.assertTrue(nightly.backup_step()["ok"])

    def test_an_old_backup_of_an_unchanged_log_is_fine(self):
        backup.create_backup(reason="test")
        self.age_newest(CFG["backup_stale_hours"] * 3)
        self.assertTrue(nightly.backup_step()["ok"])

    def test_an_old_backup_of_a_changed_log_is_a_problem(self):
        backup.create_backup(reason="test")
        self.age_newest(CFG["backup_stale_hours"] + 1)
        with open(self.events / "mac.jsonl", "a", encoding="utf-8") as f:
            f.write(_event_line("e2"))
        res = nightly.backup_step()
        self.assertIs(res["ok"], False)

    def test_a_changed_log_with_a_recent_backup_is_fine(self):
        backup.create_backup(reason="test")
        self.age_newest(2)
        with open(self.events / "mac.jsonl", "a", encoding="utf-8") as f:
            f.write(_event_line("e2"))
        self.assertTrue(nightly.backup_step()["ok"])

    def test_no_backup_at_all_is_a_problem(self):
        self.assertIs(nightly.backup_step()["ok"], False)


@unittest.skipUnless(HAS_GIT, "git is not installed")
class TestWholeRun(unittest.TestCase):
    def setUp(self):
        self.tmp = Path(tempfile.mkdtemp(prefix="ha-night-"))
        self.remote = self.tmp / "data.git"
        subprocess.run(["git", "init", "-q", "--bare", str(self.remote)], check=True)
        shutil.rmtree(history.history_dir(), ignore_errors=True)
        self.events = paths.events_dir()
        self.clean()
        (self.events / "mac.jsonl").write_text(_event_line("e1"), encoding="utf-8")
        backup.create_backup(reason="test")

    def tearDown(self):
        shutil.rmtree(history.history_dir(), ignore_errors=True)
        shutil.rmtree(self.tmp, ignore_errors=True)
        self.clean()
        nightly.status_file().unlink(missing_ok=True)

    def clean(self):
        for f in self.events.glob("*.jsonl"):
            f.unlink()
        for f in paths.backups_dir().glob("backup_*.json"):
            f.unlink()
        backup.state_file().unlink(missing_ok=True)

    def test_everything_current(self):
        history.setup(str(self.remote))
        res = nightly.run(code_root=self.tmp)   # not a repo: the code step is skipped
        self.assertTrue(res["ok"], res)
        self.assertEqual([s["step"] for s in res["steps"]], ["data", "drill", "backup", "code"])
        self.assertEqual(res["problems"], [])
        self.assertEqual(nightly.last_run()["ok"], True)

    def test_history_not_set_up_is_a_problem_with_the_fix_in_words(self):
        res = nightly.run(code_root=self.tmp)
        self.assertFalse(res["ok"])
        self.assertIs(res["steps"][0]["ok"], False)
        self.assertIn("tools/history.py setup", res["problems"][0])
        self.assertFalse(nightly.last_run()["ok"])

    def test_a_failed_push_of_the_data_is_a_problem(self):
        history.setup(str(self.remote))
        shutil.rmtree(self.remote)
        with open(self.events / "mac.jsonl", "a", encoding="utf-8") as f:
            f.write(_event_line("e2"))
        res = nightly.run(code_root=self.tmp)
        self.assertFalse(res["ok"])
        self.assertIs(res["steps"][0]["ok"], False)

    def test_one_step_that_breaks_does_not_stop_the_others(self):
        history.setup(str(self.remote))
        from unittest import mock
        with mock.patch.object(nightly, "drill_step", side_effect=RuntimeError("boom")):
            res = nightly.run(code_root=self.tmp)
        self.assertFalse(res["ok"])
        self.assertEqual(len(res["steps"]), 4)
        self.assertIs(res["steps"][1]["ok"], False)
        self.assertTrue(res["steps"][2]["ok"])


if __name__ == "__main__":
    unittest.main()
