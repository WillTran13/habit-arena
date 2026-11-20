"""
Undo (DOCUMENTATION.md, Revision 3 chunk U1): an action is a group of events;
undo appends "action_undone", the rebuild skips the group, and every point,
streak, and stat recomputes. Nothing is ever deleted from the log.
"""
import _sandbox  # noqa: F401  (temporary data folder and fixed time zone)

import shutil
import sys
import tempfile
import unittest
from datetime import datetime, timedelta, timezone
from pathlib import Path

sys.path.insert(0, str(Path(__file__).parent.parent))

from core.database import init_db
from core.events import append_event, create_event, rebuild_database, user_action
from core.undo import UndoError, redo_action, today_actions, undo_action


class UndoCase(unittest.TestCase):
    def setUp(self):
        self.dir = tempfile.mkdtemp()
        self.events = str(Path(self.dir) / "events")
        Path(self.events).mkdir()
        self.db = str(Path(self.dir) / "u.db")
        self.add("champion_created", {"id": "c1", "name": "Deep Learning", "weekly_goal": 3},
                 at=datetime.now(timezone.utc) - timedelta(days=30))

    def tearDown(self):
        shutil.rmtree(self.dir, ignore_errors=True)

    def add(self, kind, data, at=None, device="mac"):
        ev = create_event(kind, data, device=device, timestamp=at.isoformat() if at else None)
        append_event(ev, device=device, events_dir=self.events)
        return ev

    def act(self, kind, events, **variables):
        """Write several events as one user action, like the server does."""
        with user_action(kind, events_dir=self.events, **variables) as ctx:
            for ev_kind, data in events:
                self.add(ev_kind, data)
        return ctx.id

    def rebuild(self):
        rebuild_database(events_dir=self.events, db_path=self.db)
        return init_db(self.db)

    def undo(self, action_id=None):
        return undo_action(action_id, events_dir=self.events, db_path=self.db)

    def redo(self, action_id=None):
        return redo_action(action_id, events_dir=self.events, db_path=self.db)

    def cp_today(self):
        conn = self.rebuild()
        n = conn.execute("SELECT COALESCE(SUM(points), 0) AS n FROM lp_ledger WHERE source = 'care'").fetchone()["n"]
        conn.close()
        return n

    def finished_match(self, mid="m1", minutes=25):
        start = datetime.now(timezone.utc) - timedelta(minutes=minutes + 1)
        a_start = self.act("match_start", [("match_started", {"id": mid, "champion_id": "c1",
                                                               "start_time": start.isoformat(),
                                                               "planned_duration_minutes": 25})])
        a_finish = self.act("match", [("match_finished", {"id": mid, "champion_id": "c1",
                                                           "start_time": start.isoformat(),
                                                           "duration_minutes": minutes, "outcome": "shipped"})],
                            champion="Deep Learning", outcome="shipped")
        return a_start, a_finish


class TestUndoEngine(UndoCase):
    def test_undo_care_removes_cp_and_redo_brings_it_back(self):
        aid = self.act("care", [("care_action_logged", {"id": "care1", "action_type": "workout_or_run"})],
                       type="workout_or_run")
        self.assertEqual(self.cp_today(), 20)
        undone = self.undo(aid)
        self.assertTrue(undone["undone"])
        self.assertEqual(self.cp_today(), 0)
        conn = self.rebuild()
        self.assertIsNone(conn.execute("SELECT id FROM care_actions WHERE id = 'care1'").fetchone())
        conn.close()
        self.redo(aid)
        self.assertEqual(self.cp_today(), 20)

    def test_undo_finished_match_removes_the_whole_match(self):
        _, a_finish = self.finished_match()
        conn = self.rebuild()
        self.assertEqual(conn.execute("SELECT COUNT(*) AS n FROM matches").fetchone()["n"], 1)
        self.assertGreater(conn.execute("SELECT SUM(points) AS n FROM lp_ledger WHERE source = 'match'").fetchone()["n"], 0)
        conn.close()
        self.undo(a_finish)
        conn = self.rebuild()
        self.assertEqual(conn.execute("SELECT COUNT(*) AS n FROM matches").fetchone()["n"], 0)
        self.assertEqual(conn.execute("SELECT COUNT(*) AS n FROM active_matches").fetchone()["n"], 0)
        self.assertEqual(conn.execute("SELECT COUNT(*) AS n FROM lp_ledger WHERE source = 'match'").fetchone()["n"], 0)
        conn.close()

    def test_one_action_with_many_events_undoes_together(self):
        """Like the Weekly Checkup: CP, a goal change, and a setting in one click."""
        aid = self.act("checkup", [
            ("care_action_logged", {"id": "care_ck", "action_type": "weekly_checkup"}),
            ("champion_updated", {"id": "c1", "weekly_goal": 5}),
            ("settings_updated", {"capacity": "12"}),
        ])
        conn = self.rebuild()
        self.assertEqual(conn.execute("SELECT weekly_goal FROM champions WHERE id = 'c1'").fetchone()[0], 5)
        conn.close()
        self.undo(aid)
        conn = self.rebuild()
        self.assertEqual(conn.execute("SELECT weekly_goal FROM champions WHERE id = 'c1'").fetchone()[0], 3)
        self.assertIsNone(conn.execute("SELECT value FROM settings WHERE key = 'capacity'").fetchone())
        self.assertIsNone(conn.execute("SELECT id FROM care_actions WHERE id = 'care_ck'").fetchone())
        conn.close()

    def test_phone_event_is_its_own_action(self):
        ev = self.add("care_action_logged", {"action_type": "workout_or_run"}, device="iphone")
        self.rebuild()
        actions = today_actions(init_db(self.db))
        self.assertEqual([a["kind"] for a in actions], ["care"])
        self.assertEqual(actions[0]["id"], ev["event_id"])
        self.assertEqual(actions[0]["device"], "iphone")
        self.undo(ev["event_id"])
        self.assertEqual(self.cp_today(), 0)

    def test_only_today_can_be_undone(self):
        old = datetime.now(timezone.utc) - timedelta(days=2)
        with user_action("care", events_dir=self.events, type="workout_or_run") as ctx:
            self.add("care_action_logged", {"action_type": "workout_or_run"}, at=old)
        self.rebuild()
        with self.assertRaises(UndoError) as err:
            self.undo(ctx.id)
        self.assertEqual(err.exception.code, "undo_too_old")

    def test_newest_first_then_redo_in_reverse(self):
        a1 = self.act("care", [("care_action_logged", {"action_type": "workout_or_run"})], type="workout_or_run")
        a2 = self.act("care", [("care_action_logged", {"action_type": "meal_outside_people"})],
                      type="meal_outside_people")
        self.assertEqual(self.undo()["id"], a2)        # no id: the newest action
        self.assertEqual(self.undo()["id"], a1)
        with self.assertRaises(UndoError) as err:
            self.undo()
        self.assertEqual(err.exception.code, "undo_nothing")
        self.assertEqual(self.redo()["id"], a1)        # no id: the last one undone
        self.assertEqual(self.cp_today(), 20)
        with self.assertRaises(UndoError):
            self.redo(a1)                              # already back

    def test_log_is_append_only_and_rebuild_is_stable(self):
        aid = self.act("care", [("care_action_logged", {"id": "care1", "action_type": "workout_or_run"})],
                       type="workout_or_run")
        lines_before = sum(1 for f in Path(self.events).glob("*.jsonl") for _ in open(f))
        self.undo(aid)
        lines_after = sum(1 for f in Path(self.events).glob("*.jsonl") for _ in open(f))
        self.assertEqual(lines_after, lines_before + 1)  # one "action_undone" line, nothing removed
        self.assertEqual(self.cp_today(), 0)
        self.assertEqual(self.cp_today(), 0)             # a second rebuild changes nothing
        actions = today_actions(init_db(self.db))
        self.assertTrue(actions[0]["undone"])


class TestTodaysLog(UndoCase):
    """U3: today's log lists actions newest first, with names, from every device."""

    def test_phone_match_shows_the_champion_name_and_undo_removes_it(self):
        start = datetime.now(timezone.utc) - timedelta(minutes=30)
        self.add("match_started", {"id": "m_phone", "champion_id": "c1", "start_time": start.isoformat(),
                                   "planned_duration_minutes": 25}, device="iphone")
        fin = self.add("match_finished", {"start_id": "m_phone", "champion_id": "c1",
                                          "start_time": start.isoformat(), "duration_minutes": 25,
                                          "outcome": "progress"}, device="iphone")
        self.rebuild()
        log = today_actions(init_db(self.db))
        self.assertEqual(log[0]["kind"], "match")
        self.assertEqual(log[0]["vars"]["champion"], "Deep Learning")
        self.assertEqual(log[0]["device"], "iphone")
        self.undo(fin["event_id"])
        conn = self.rebuild()
        self.assertEqual(conn.execute("SELECT COUNT(*) FROM matches").fetchone()[0], 0)
        self.assertEqual(conn.execute("SELECT COUNT(*) FROM active_matches").fetchone()[0], 0)
        conn.close()

    def test_undone_actions_stay_in_the_log(self):
        a1 = self.act("care", [("care_action_logged", {"action_type": "workout_or_run"})], type="workout_or_run")
        a2 = self.act("shutdown_note", [("shutdown_note_saved", {"note": "Open the notebook"})])
        self.undo(a1)
        log = today_actions(init_db(self.db))
        self.assertEqual([a["id"] for a in log], [a2, a1])      # newest first
        self.assertEqual([a["undone"] for a in log], [False, True])


if __name__ == "__main__":
    unittest.main()
