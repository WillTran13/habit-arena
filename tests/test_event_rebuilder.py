import _sandbox  # noqa: F401  (temporary data folder and fixed time zone)
import json
import unittest
import tempfile
import shutil
from pathlib import Path
import sqlite3
import sys

sys.path.insert(0, str(Path(__file__).parent.parent))

from core.events import create_event, append_event, rebuild_database
from core.database import init_db


class TestEventRebuilder(unittest.TestCase):
    def setUp(self):
        self.test_dir = tempfile.mkdtemp()
        self.events_dir = Path(self.test_dir) / "events"
        self.events_dir.mkdir(parents=True, exist_ok=True)
        self.db_path = Path(self.test_dir) / "test_habit_arena.db"

    def tearDown(self):
        shutil.rmtree(self.test_dir)

    def test_rebuild_from_single_device(self):
        # 1. Create champion event on mac
        c_event = create_event(
            event_type="champion_created",
            data={
                "id": "c1",
                "name": "Deep Learning",
                "role": "School",
                "mode": "ranked",
                "weekly_goal": 4,
                "default_duration": 25,
                "color": "#4A90E2",
                "icon": "brain"
            },
            device="mac"
        )
        append_event(c_event, device="mac", events_dir=str(self.events_dir))

        # 2. Create match finished event on mac
        m_event = create_event(
            event_type="match_finished",
            data={
                "id": "m1",
                "champion_id": "c1",
                "duration_minutes": 25,
                "outcome": "shipped",
                "lp_earned": 35,
                "is_win": True,
                "note": "Finished assignment question 1"
            },
            device="mac"
        )
        append_event(m_event, device="mac", events_dir=str(self.events_dir))

        # 3. Rebuild database
        new_count = rebuild_database(events_dir=str(self.events_dir), db_path=str(self.db_path))
        self.assertEqual(new_count, 2)

        # 4. Verify in SQLite
        conn = sqlite3.connect(str(self.db_path))
        conn.row_factory = sqlite3.Row
        champ = conn.execute("SELECT * FROM champions WHERE id = 'c1'").fetchone()
        self.assertIsNotNone(champ)
        self.assertEqual(champ["name"], "Deep Learning")
        self.assertEqual(champ["role"], "School")

        match = conn.execute("SELECT * FROM matches WHERE id = 'm1'").fetchone()
        self.assertIsNotNone(match)
        self.assertEqual(match["outcome"], "shipped")
        # LP comes from the ledger, not from the event: Shipped 35 + first win of the day 5.
        # Rank revamp: 25 Shipped minutes = 44 LP (x1.75, rounded half up), +10 first win of the day.
        self.assertEqual(match["lp_earned"], 54)
        self.assertEqual(match["is_win"], 1)

        # Also check that Vitality Champion was automatically seeded
        vitality = conn.execute("SELECT * FROM champions WHERE id = 'vitality'").fetchone()
        self.assertIsNotNone(vitality)
        self.assertEqual(vitality["is_vitality"], 1)
        conn.close()

    def test_a_line_cut_inside_a_letter_spoils_only_itself(self):
        """
        November 23, 2026: an app that stops while writing "Đọc sách" leaves bytes that are not
        UTF-8. The reader used to stop at them, and every rebuild failed; now they spoil only
        their own line, as in the Swift reader.
        """
        for i, ev_id in enumerate(["good-1", "good-2"]):
            ev = create_event("care_action_logged", {"id": ev_id, "action_type": "workout_or_run"}, device="iphone",
                              event_id=ev_id)
            append_event(ev, device="iphone", events_dir=str(self.events_dir))
            if i == 0:
                cut = '{"event_id": "cut", "device": "iphone", "event_type": "task_created", "data": {"title": "Đọ'.encode("utf-8")[:-1]
                with open(self.events_dir / "iphone.jsonl", "ab") as f:
                    f.write(cut + b"\n")
        rebuild_database(events_dir=str(self.events_dir), db_path=str(self.db_path))
        conn = sqlite3.connect(self.db_path)
        try:
            ids = sorted(r[0] for r in conn.execute("SELECT id FROM care_actions"))
        finally:
            conn.close()
        self.assertEqual(ids, ["good-1", "good-2"])

    def test_a_backup_reads_past_a_cut_letter(self):
        """The weekly backup reads the same files: a cut letter must not stop it either."""
        from core.backup import create_backup
        ev = create_event("care_action_logged", {"id": "kept", "action_type": "workout_or_run"}, device="mac", event_id="kept")
        append_event(ev, device="mac", events_dir=str(self.events_dir))
        with open(self.events_dir / "mac.jsonl", "ab") as f:
            f.write('{"event_id": "cut", "data": {"title": "Đọ'.encode("utf-8")[:-1] + b"\n")
        rebuild_database(events_dir=str(self.events_dir), db_path=str(self.db_path))
        out = create_backup(backup_dir=str(Path(self.test_dir) / "backups"), events_dir=str(self.events_dir),
                            db_path=str(self.db_path), reason="test")
        self.assertTrue(out.get("success", True))
        saved = json.loads(Path(out["file_path"]).read_text(encoding="utf-8"))
        self.assertEqual([e["event_id"] for e in saved["events"]], ["kept"])

    def test_a_rebuild_never_stops_at_a_malformed_line(self):
        """
        November 23, 2026: lines a Shortcut or a hand edit could get wrong (an id that is a list,
        data that is text, an undo of a list, odd times and types). The rebuild goes on, and the
        good event beside each still counts (Swift: MalformedLinesTests).
        """
        good = {"event_id": "ok", "device": "mac", "event_type": "care_action_logged",
                "timestamp": "2026-11-20T09:00:00Z", "data": {"id": "c0", "action_type": "workout_or_run"}}
        cases = [
            {"event_id": "a", "event_type": "care_action_logged", "timestamp": 12345, "data": {"id": "c1", "action_type": "workout_or_run"}},
            {"event_id": "b", "event_type": "care_action_logged", "timestamp": None, "data": {"id": "c2"}},
            {"event_id": "c", "event_type": "care_action_logged", "timestamp": "not a time", "data": {"id": "c3"}},
            {"event_id": "d", "event_type": "care_action_logged", "timestamp": "2026-11-20T10:00:00Z", "data": "oops"},
            {"event_id": "e", "event_type": "care_action_logged", "timestamp": "2026-11-20T10:00:00Z", "data": {"id": 5, "action_type": ["x"]}},
            {"event_id": ["weird"], "event_type": "care_action_logged", "timestamp": "2026-11-20T10:00:00Z", "data": {}},
            {"event_id": 42, "event_type": "care_action_logged", "timestamp": "2026-11-20T10:00:00Z", "data": {"id": "c9"}},
            {"event_id": "g", "device": 7, "event_type": 9, "timestamp": "2026-11-20T10:00:00Z", "data": {}},
            {"event_id": "i", "event_type": "action_undone", "timestamp": "2026-11-20T10:00:00Z", "data": {"action_id": ["x"]}},
            {"event_id": "j", "event_type": "match_finished", "timestamp": "2026-11-20T10:00:00Z", "data": {"id": "m1", "duration_minutes": "abc", "start_time": 5}},
            {"event_id": "k", "device": [], "event_type": "match_finished", "timestamp": ["a"], "data": {"id": "m2", "outcome": True}},
            {"event_id": "l", "event_type": "wish_added", "timestamp": "2026-11-20T10:00:00Z", "data": {"id": "w1", "name": "Tea", "price": "9" * 40}},
            {"event_id": "m", "event_type": "deadline_created", "timestamp": "2026-11-20T10:00:00Z",
             "data": {"id": "d1", "champion_id": "vitality", "title": "Essay", "due_date": "", "estimate_matches": 6}},
            {"event_id": "n", "event_type": "settings_updated", "timestamp": "2026-11-20T10:00:00Z", "data": {"capacity": 3.7}},
            {"event_id": "o", "event_type": "backup_confirmed", "timestamp": -5, "data": {"id": "bk1", "backup_date": True, "detected": False}},
            {"event_id": "p", "event_type": "backup_confirmed", "timestamp": "2026-11-19T18:00:00Z", "data": {"id": "bk2", "backup_date": ["a"]}},
            [{"event_id": "q1", "event_type": "champion_created", "timestamp": "2026-11-02T15:00:00Z", "data": {"id": "c1", "name": "Essay", "weekly_goal": 3}},
             {"event_id": "q2", "event_type": "champion_updated", "timestamp": "2026-11-03T15:00:00Z", "data": {"id": "c1", "weekly_goal": "2026-13-45"}}],
            {"event_id": "r", "event_type": "checkup_completed", "timestamp": "2026-11-18T18:04:00Z", "data": {"id": "ck1", "week_start": "x", "change_note": "start at 8"}},
            {"event_id": "s", "event_type": "action_logged", "timestamp": "2026-11-20T10:00:00Z", "data": {"id": "act_x", "kind": "care", "vars": 9 * 10**18, "at": -5}},
            {"event_id": "t", "event_type": "action_logged", "timestamp": "2026-11-20T10:00:00Z", "data": {"id": "act_y", "kind": "wish_added", "vars": ["a"]}},
            [{"event_id": "u1", "event_type": "match_finished", "timestamp": "2026-11-20T10:00:00Z", "data": {"id": "m_u1", "champion_id": "vitality",
              "start_time": "2026-11-20T09:00:00Z", "end_time": "2026-11-20T10:00:00Z", "duration_minutes": 9 * 10**18, "outcome": "progress"}},
             {"event_id": "u2", "event_type": "match_finished", "timestamp": "2026-11-20T11:00:00Z", "data": {"id": "m_u2", "champion_id": "vitality",
              "start_time": "2026-11-20T10:30:00Z", "end_time": "2026-11-20T11:00:00Z", "duration_minutes": 9 * 10**18, "outcome": "progress"}}],
            [{"event_id": "v1", "event_type": "wish_added", "timestamp": "2026-11-20T10:00:00Z", "data": {"id": "w_v1", "name": "Tea", "price": 20}},
             {"event_id": "v2", "event_type": "wish_added", "timestamp": "2026-11-20T10:00:01Z", "data": {"id": "w_v2", "name": "Book", "price": 30}},
             {"event_id": "v3", "event_type": "wish_claimed", "timestamp": "2026-11-20T11:00:00Z", "data": {"id": "w_v1", "price": 9 * 10**18}},
             {"event_id": "v4", "event_type": "wish_claimed", "timestamp": "2026-11-20T11:00:01Z", "data": {"id": "w_v2", "price": 9 * 10**18}},
             {"event_id": "v5", "event_type": "project_funded", "timestamp": "2026-11-20T12:00:00Z", "data": {"id": "f1", "project_id": "p1", "amount": 9 * 10**18}},
             {"event_id": "v6", "event_type": "project_funded", "timestamp": "2026-11-20T12:00:01Z", "data": {"id": "f2", "project_id": "p1", "amount": 9 * 10**18}}],
        ]
        for i, bad in enumerate(cases):
            folder = Path(self.test_dir) / f"bad{i}" / "events"
            folder.mkdir(parents=True)
            lines = [good] + (bad if isinstance(bad, list) else [bad])   # a list is a few lines together
            (folder / "iphone.jsonl").write_text("".join(json.dumps(x) + "\n" for x in lines), encoding="utf-8")
            db = str(Path(self.test_dir) / f"bad{i}" / "x.db")
            init_db(db).close()
            rebuild_database(events_dir=str(folder), db_path=db)
            rebuild_database(events_dir=str(folder), db_path=db, force_ledger=True)
            from core.queries import get_current_app_state
            get_current_app_state(db_path=db, events_dir=str(folder))   # every page reads this
            conn = sqlite3.connect(db)
            try:
                self.assertIsNotNone(conn.execute("SELECT id FROM care_actions WHERE id = 'c0'").fetchone(), f"case {i}")
            finally:
                conn.close()

    def test_an_append_after_a_cut_line_starts_a_new_line(self):
        """A crash mid-write leaves a last line with no newline. The next event starts on a new
        line, so it is never glued onto the broken one and lost with it (Swift: EventWriterTests).
        Normal appends add no blank lines."""
        folder = Path(self.test_dir) / "cut" / "events"
        folder.mkdir(parents=True)
        (folder / "mac.jsonl").write_text('{"event_id": "a", "device": "mac", "event_type": "care_ac', encoding="utf-8")
        first = append_event(create_event("care_action_logged", {"id": "c1", "action_type": "workout_or_run"}), events_dir=str(folder))
        second = append_event(create_event("care_action_logged", {"id": "c2", "action_type": "workout_or_run"}), events_dir=str(folder))
        lines = (folder / "mac.jsonl").read_text(encoding="utf-8").split("\n")
        self.assertEqual(len(lines), 4)                       # cut line, two events, "" after the last newline
        self.assertEqual(json.loads(lines[1])["event_id"], first["event_id"])
        self.assertEqual(json.loads(lines[2])["event_id"], second["event_id"])
        self.assertEqual(lines[3], "")

    def test_multi_device_sync_and_idempotence(self):
        """
        Section 4n: Offline events on Mac and iPhone merged cleanly with no duplicate counting.
        """
        # Event on Mac
        ev_mac = create_event(
            event_type="champion_created",
            data={"id": "c_mac", "name": "Mac Champion", "role": "Work"},
            device="mac"
        )
        append_event(ev_mac, device="mac", events_dir=str(self.events_dir))

        # Event on iPhone
        ev_iphone = create_event(
            event_type="care_action_logged",
            data={"id": "care_iphone", "action_type": "workout_or_run", "cp_earned": 20},
            device="iphone"
        )
        append_event(ev_iphone, device="iphone", events_dir=str(self.events_dir))

        # First rebuild
        count1 = rebuild_database(events_dir=str(self.events_dir), db_path=str(self.db_path))
        self.assertEqual(count1, 2)

        # Second rebuild should do nothing (idempotent, 0 new events)
        count2 = rebuild_database(events_dir=str(self.events_dir), db_path=str(self.db_path))
        self.assertEqual(count2, 0)

        # Both records exist in DB
        conn = sqlite3.connect(str(self.db_path))
        conn.row_factory = sqlite3.Row
        c = conn.execute("SELECT COUNT(*) as cnt FROM champions WHERE id = 'c_mac'").fetchone()["cnt"]
        care = conn.execute("SELECT COUNT(*) as cnt FROM care_actions WHERE id = 'care_iphone'").fetchone()["cnt"]
        self.assertEqual(c, 1)
        self.assertEqual(care, 1)
        conn.close()


if __name__ == "__main__":
    unittest.main()
