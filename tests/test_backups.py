"""
Backups and recovery (Revision 6, D3; docs/RECOVERY.md).

- The Time Machine reminder: off until turned on; due when the last backup is old;
  Done earns Embers at most once per reward_every_days; LP never moves.
- The daily history copy: copies the event files into a Git repo, commits only on a
  change, pushes, survives a failed push, and restores any past day.
- The restore drill: passes on good copies and fails on a damaged one.
"""
import _sandbox  # noqa: F401

import json
import shutil
import subprocess
import sys
import tempfile
import unittest
from datetime import date, timedelta
from pathlib import Path

sys.path.insert(0, str(Path(__file__).parent.parent))

from core import history, paths  # noqa: E402
from core.database import init_db  # noqa: E402
from core.events import append_event, create_event, rebuild_database  # noqa: E402
from core.scoring import load_rules  # noqa: E402
from core.shop import backup_bonus, embers  # noqa: E402
from core.timemachine import detect_last_backup, reminder  # noqa: E402

TM = load_rules()["backup"]["time_machine"]
HAS_GIT = shutil.which("git") is not None


def _db():
    tmp = tempfile.mkdtemp(prefix="ha-bk-")
    return tmp, init_db(str(Path(tmp) / "t.db"))


def _check(conn, cid, day, backup_day=None):
    conn.execute("INSERT INTO backup_checks (id, confirmed_at, backup_date, detected) VALUES (?, ?, ?, 0)",
                 (cid, f"{day}T18:00:00+00:00", backup_day or day))


class TestTimeMachineReward(unittest.TestCase):
    def setUp(self):
        self.tmp, self.conn = _db()

    def tearDown(self):
        self.conn.close()
        shutil.rmtree(self.tmp, ignore_errors=True)

    def test_rules_live_in_rules_json(self):
        for key in ("remind_after_days", "snooze_days", "reward_embers", "reward_every_days"):
            self.assertIn(key, TM)

    def test_first_backup_earns_then_waits_reward_every_days(self):
        every, n = TM["reward_every_days"], TM["reward_embers"]
        start = date(2026, 1, 10)
        _check(self.conn, "b1", start.isoformat())
        _check(self.conn, "b2", (start + timedelta(days=every - 1)).isoformat())   # too soon: nothing
        _check(self.conn, "b3", (start + timedelta(days=every)).isoformat())       # earns again
        self.assertEqual(backup_bonus(self.conn)["total"], 2 * n)

    def test_embers_only_never_lp(self):
        self.conn.execute("INSERT INTO lp_ledger (id, champion_id, source, points, local_day, season_key, "
                          "reward_points) VALUES ('L1', 'c1', 'match', 40, '2026-11-20', '2026-S3', 40)")
        _check(self.conn, "b1", "2026-11-20")
        e = embers(self.conn)
        self.assertEqual((e["earned"], e["backup_bonus"]), (40 + TM["reward_embers"], TM["reward_embers"]))
        lp = self.conn.execute("SELECT SUM(points) FROM lp_ledger").fetchone()[0]
        self.assertEqual(lp, 40)


class TestReminder(unittest.TestCase):
    def setUp(self):
        self.tmp, self.conn = _db()
        self.rules = load_rules()
        self.today = date(2026, 11, 21)
        self.none = {"date": None, "source": None, "checked": True}

    def tearDown(self):
        self.conn.close()
        shutil.rmtree(self.tmp, ignore_errors=True)

    def r(self, settings, detected=None):
        return reminder(self.conn, settings, self.today, self.rules, detected=detected or self.none)

    def test_off_until_turned_on(self):
        self.assertFalse(self.r({})["due"])
        self.assertTrue(self.r({"tm_reminder": "true"})["due"])          # on, and no backup known

    def test_recent_backup_is_not_due_old_one_is(self):
        on = {"tm_reminder": "true"}
        recent = (self.today - timedelta(days=TM["remind_after_days"] - 1)).isoformat()
        old = (self.today - timedelta(days=TM["remind_after_days"])).isoformat()
        self.assertFalse(self.r(on, {"date": recent, "source": "tmutil", "checked": True})["due"])
        due = self.r(on, {"date": old, "source": "tmutil", "checked": True})
        self.assertTrue(due["due"])
        self.assertEqual((due["days_since"], due["source"]), (TM["remind_after_days"], "mac"))

    def test_your_done_counts_when_macos_is_silent(self):
        _check(self.conn, "b1", self.today.isoformat())
        out = self.r({"tm_reminder": "true"})
        self.assertFalse(out["due"])
        self.assertEqual((out["source"], out["reward"]), ("you", 0))       # the reward waits 90 days

    def test_snooze_hides_until_its_day(self):
        until = (self.today + timedelta(days=TM["snooze_days"])).isoformat()
        out = self.r({"tm_reminder": "true", "tm_reminder_snooze_until": until})
        self.assertFalse(out["due"])
        self.assertEqual(out["snoozed_until"], until)
        past = self.r({"tm_reminder": "true", "tm_reminder_snooze_until": self.today.isoformat()})
        self.assertTrue(past["due"])

    def test_detection_never_runs_in_tests(self):
        self.assertEqual(detect_last_backup(force=True), {"date": None, "source": None, "checked": False})


class TestConfirmEvent(unittest.TestCase):
    """The event goes through the log, so Undo removes the backup and its Embers."""

    def test_event_replays_into_backup_checks(self):
        tmp = Path(tempfile.mkdtemp(prefix="ha-bk-ev-"))
        try:
            ev_dir, db = str(tmp / "events"), str(tmp / "t.db")
            append_event(create_event("backup_confirmed", {"id": "bk1", "backup_date": "2026-11-21", "detected": True}),
                         events_dir=ev_dir)
            rebuild_database(events_dir=ev_dir, db_path=db)
            conn = init_db(db)
            row = conn.execute("SELECT * FROM backup_checks").fetchone()
            self.assertEqual((row["id"], row["backup_date"], row["detected"]), ("bk1", "2026-11-21", 1))
            self.assertEqual(backup_bonus(conn)["total"], TM["reward_embers"])
            conn.close()
        finally:
            shutil.rmtree(tmp, ignore_errors=True)


def _event_line(eid, etype="care_action_logged"):
    return json.dumps({"event_id": eid, "device": "mac", "event_type": etype,
                       "timestamp": "2026-11-20T18:00:00+00:00",
                       "data": {"action_type": "workout"}}) + "\n"


@unittest.skipUnless(HAS_GIT, "git is not installed")
class TestHistoryCopy(unittest.TestCase):
    def setUp(self):
        self.remote = Path(tempfile.mkdtemp(prefix="ha-remote-")) / "data.git"
        subprocess.run(["git", "init", "-q", "--bare", str(self.remote)], check=True)
        shutil.rmtree(history.history_dir(), ignore_errors=True)
        self.events = paths.events_dir()
        for f in self.events.glob("*.jsonl"):
            f.unlink()
        (self.events / "mac.jsonl").write_text(_event_line("e1") + _event_line("e2"), encoding="utf-8")

    def tearDown(self):
        shutil.rmtree(history.history_dir(), ignore_errors=True)
        shutil.rmtree(self.remote.parent, ignore_errors=True)
        for f in self.events.glob("*.jsonl"):
            f.unlink()

    def git_log(self):
        out = subprocess.run(["git", "--git-dir", str(self.remote), "log", "--format=%s", "main"],
                             capture_output=True, text=True)
        return out.stdout.split("\n")[:-1]

    def test_setup_copies_commits_and_pushes(self):
        res = history.setup(str(self.remote))
        self.assertTrue(res["ok"], res)
        self.assertEqual((res["events"], res["pushed"]), (2, True))
        self.assertEqual(len(self.git_log()), 1)
        self.assertTrue((history.history_dir() / "README.md").exists())

    def test_commits_only_when_something_changed(self):
        history.setup(str(self.remote))
        again = history.snapshot()
        self.assertIsNone(again["commit"])
        with open(self.events / "mac.jsonl", "a", encoding="utf-8") as f:
            f.write(_event_line("e3"))
        third = history.snapshot()
        self.assertIsNotNone(third["commit"])
        self.assertIn("(+1)", self.git_log()[0])

    def test_a_failed_push_keeps_the_local_copy(self):
        history.setup(str(self.remote))
        subprocess.run(["git", "remote", "set-url", "origin", str(self.remote.parent / "missing.git")],
                       cwd=history.history_dir(), check=True)
        with open(self.events / "mac.jsonl", "a", encoding="utf-8") as f:
            f.write(_event_line("e3"))
        res = history.snapshot()
        self.assertFalse(res["ok"])
        self.assertFalse(res["pushed"])
        self.assertIsNotNone(res["commit"])                     # committed here; the next run pushes it
        self.assertTrue(history.status()["last_error"])

    def test_restore_any_past_day(self):
        history.setup(str(self.remote))
        first = history.status()["last_commit"]
        with open(self.events / "mac.jsonl", "a", encoding="utf-8") as f:
            f.write(_event_line("e3"))
        history.snapshot()
        out = Path(tempfile.mkdtemp(prefix="ha-restore-"))
        try:
            self.assertEqual(history.restore_events(out / "then", commit=first), 2)
            self.assertEqual(history.restore_events(out / "now"), 3)
        finally:
            shutil.rmtree(out, ignore_errors=True)

    def test_not_set_up_is_quiet(self):
        shutil.rmtree(history.history_dir(), ignore_errors=True)
        self.assertEqual(history.snapshot(), {"ok": False, "reason": "not_set_up"})
        self.assertIsNone(history.snapshot_if_due())


@unittest.skipUnless(HAS_GIT, "git is not installed")
class TestDrill(unittest.TestCase):
    def setUp(self):
        from core.backup import create_backup
        self.remote = Path(tempfile.mkdtemp(prefix="ha-remote-")) / "data.git"
        subprocess.run(["git", "init", "-q", "--bare", str(self.remote)], check=True)
        shutil.rmtree(history.history_dir(), ignore_errors=True)
        self.events = paths.events_dir()
        for f in self.events.glob("*.jsonl"):
            f.unlink()
        for f in paths.backups_dir().glob("backup_*.json"):
            f.unlink()
        (self.events / "mac.jsonl").write_text(_event_line("e1"), encoding="utf-8")
        create_backup(reason="test")
        with open(self.events / "mac.jsonl", "a", encoding="utf-8") as f:
            f.write(_event_line("e2"))
        history.setup(str(self.remote))

    def tearDown(self):
        shutil.rmtree(history.history_dir(), ignore_errors=True)
        shutil.rmtree(self.remote.parent, ignore_errors=True)
        for f in self.events.glob("*.jsonl"):
            f.unlink()
        for f in paths.backups_dir().glob("backup_*.json"):
            f.unlink()

    def test_good_copies_pass(self):
        from core.recovery import last_drill, run_drill
        res = run_drill(push_history=False)
        self.assertTrue(res["ok"], res)
        self.assertEqual([c["ok"] for c in res["checks"]], [True, True])
        self.assertIn("1 newer event", res["checks"][1]["detail"])
        self.assertTrue(last_drill()["ok"])

    def test_a_backup_with_unknown_events_fails(self):
        from core.recovery import run_drill
        # The live log lost e1 (it only lives in the backup): the drill must say so.
        (self.events / "mac.jsonl").write_text(_event_line("e2"), encoding="utf-8")
        res = run_drill(push_history=False)
        self.assertFalse(res["ok"])
        self.assertFalse(res["checks"][1]["ok"])


if __name__ == "__main__":
    unittest.main()
