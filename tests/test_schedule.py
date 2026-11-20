"""
Day-by-day work schedule (Revision 3, chunk S1).
Bedtime for a night = max(today's shift end + travel + wind-down,
                          min(regular bedtime, next shift start - travel - get-ready - 7.5 h)).
Defaults: travel 10 min each way, get-ready 60, wind-down 60.
"""
import _sandbox  # noqa: F401  (temporary data folder and fixed time zone)

import shutil
import sys
import tempfile
import unittest
from datetime import date, datetime, timedelta, timezone
from pathlib import Path

sys.path.insert(0, str(Path(__file__).parent.parent))

from core.database import init_db
from core.events import append_event, create_event, rebuild_database
from core.guards import is_in_prime_hours
from core.ledger import compute_ledger
from core.schedule import clean_day, plan_day, prefs_from

THU = date(2026, 11, 19)


def prefs(**settings):
    return prefs_from(lambda k: settings.get(k))


def week(*types, start=THU):
    """{date: entry} from day types, starting Thursday."""
    return {start + timedelta(days=i): {"type": t} for i, t in enumerate(types) if t}


class TestBedtimeAndSleep(unittest.TestCase):
    def test_am_before_am(self):
        p = plan_day(THU, week("am", "am"), prefs())
        self.assertEqual(p["bedtime"], "22:50")          # 07:30 - 10 min - 1 h - 7.5 h
        self.assertEqual(p["next_wake"], "06:20")
        self.assertEqual(p["sleep_after"], 7.5)
        self.assertFalse(p["short_after"])

    def test_pm_before_am_is_a_short_night(self):
        p = plan_day(THU, week("pm", "am"), prefs())
        self.assertEqual(p["bedtime"], "00:40")          # 23:30 + 10 min + 1 h wind-down
        self.assertEqual(p["sleep_after"], 5.67)         # 00:40 to 06:20
        self.assertTrue(p["short_after"])
        self.assertTrue(p["turnaround_after"])

    def test_full_day_before_am_is_short_and_before_off_is_fine(self):
        self.assertTrue(plan_day(THU, week("full", "am"), prefs())["turnaround_after"])
        p = plan_day(THU, week("full", "off"), prefs())
        self.assertEqual(p["bedtime"], "00:40")
        self.assertFalse(p["short_after"])

    def test_pm_before_pm_sleeps_in(self):
        p = plan_day(THU, week("pm", "pm"), prefs())
        self.assertEqual(p["bedtime"], "00:40")
        self.assertEqual(p["next_wake"], "08:10")
        self.assertFalse(p["short_after"])

    def test_off_and_unset_days_use_the_regular_bedtime(self):
        self.assertEqual(plan_day(THU, week("off", "off"), prefs())["bedtime"], "23:30")
        p = plan_day(THU, {}, prefs())
        self.assertFalse(p["is_set"])
        self.assertEqual(p["type"], "off")
        self.assertEqual(p["bedtime"], "23:30")
        self.assertEqual(plan_day(THU, {}, prefs(regular_bedtime="22:45"))["bedtime"], "22:45")

    def test_one_day_with_its_own_times(self):
        entries = week("off")
        entries[THU + timedelta(days=1)] = {"type": "am", "start": "06:00", "end": "14:00"}
        p = plan_day(THU, entries, prefs())
        self.assertEqual(p["bedtime"], "21:20")          # 06:00 - 10 min - 1 h - 7.5 h
        nxt = plan_day(THU + timedelta(days=1), entries, prefs())
        self.assertTrue(nxt["custom"])
        self.assertEqual((nxt["start"], nxt["end"]), ("06:00", "14:00"))

    def test_get_ready_wind_down_and_travel_are_settings(self):
        p = plan_day(THU, week("pm", "am"), prefs(get_ready_minutes="45", wind_down_minutes="30"))
        self.assertEqual(p["bedtime"], "00:10")          # 23:30 + 10 + 30
        self.assertEqual(p["next_wake"], "06:35")        # 07:30 - 10 - 45
        p = plan_day(THU, week("pm", "am"), prefs(travel_minutes="0"))
        self.assertEqual((p["bedtime"], p["next_wake"]), ("00:30", "06:30"))
        p = plan_day(THU, week("pm", "am"), prefs(travel_minutes="30"))
        self.assertEqual((p["bedtime"], p["next_wake"]), ("01:00", "06:00"))


class TestPrimeHoursByDay(unittest.TestCase):
    def test_windows_follow_the_day_type(self):
        am = plan_day(THU, week("am"), prefs())["prime"]
        pm = plan_day(THU, week("pm"), prefs())["prime"]
        self.assertTrue(is_in_prime_hours(datetime(2026, 11, 19, 18, 0), window=(am["start"], am["end"])))
        self.assertTrue(is_in_prime_hours(datetime(2026, 11, 19, 10, 0), window=(pm["start"], pm["end"])))
        self.assertIsNone(plan_day(THU, week("full"), prefs())["prime"])
        custom = plan_day(THU, week("off"), prefs(prime_off_start="14:00", prime_off_end="16:00"))["prime"]
        self.assertEqual((custom["start"], custom["end"]), ("14:00", "16:00"))

    def test_input_check(self):
        self.assertIsNone(clean_day({"date": "2026-13-01", "type": "am"}))
        self.assertIsNone(clean_day({"date": "2026-11-19", "type": "night"}))
        self.assertEqual(clean_day({"date": "2026-11-19", "type": "off", "start": "09:00"})["start"], None)
        self.assertEqual(clean_day({"date": "2026-11-19", "type": "pm", "start": "25:00"})["start"], None)


class TestLedgerUsesTheSchedule(unittest.TestCase):
    """The sleep-window LP rule and the shutdown-note CP use the day's bedtime."""

    def setUp(self):
        self.dir = tempfile.mkdtemp()
        self.events = str(Path(self.dir) / "events")
        Path(self.events).mkdir()
        self.db = str(Path(self.dir) / "s.db")
        self.add("champion_created", {"id": "c1", "name": "DL", "weekly_goal": 3}, datetime(2026, 11, 1, 12, 0))
        self.n = 0

    def tearDown(self):
        shutil.rmtree(self.dir, ignore_errors=True)

    def add(self, kind, data, at):
        append_event(create_event(kind, data, timestamp=at.replace(tzinfo=timezone.utc).isoformat()),
                     events_dir=self.events)

    def schedule(self, at, **days):
        self.add("schedule_week_set", {"days": [{"date": d, "type": t} for d, t in days.items()]}, at)

    def match(self, at):
        self.n += 1
        self.add("match_finished", {"id": f"m{self.n}", "champion_id": "c1", "start_time": at.isoformat(),
                                    "duration_minutes": 25, "outcome": "progress"}, at + timedelta(minutes=25))
        return f"m{self.n}"

    def guards(self, today=date(2026, 11, 25)):
        rebuild_database(events_dir=self.events, db_path=self.db)
        conn = init_db(self.db)
        res = compute_ledger(conn, today=today, now=datetime(today.year, today.month, today.day, 12))
        conn.close()
        return {u[4]: (u[0], u[3]) for u in res.match_updates}

    def test_am_tomorrow_moves_the_sleep_window_earlier(self):
        self.schedule(datetime(2026, 11, 16, 9), **{"2026-11-19": "off", "2026-11-20": "am"})
        early = self.match(datetime(2026, 11, 19, 21, 30))   # bedtime 22:50: window from 21:50
        late = self.match(datetime(2026, 11, 19, 22, 15))
        g = self.guards()
        self.assertGreater(g[early][0], 0)
        self.assertEqual(g[late], (0, "sleep_window"))

    def test_after_a_pm_shift_the_window_starts_at_2340(self):
        self.schedule(datetime(2026, 11, 16, 9), **{"2026-11-19": "pm", "2026-11-20": "pm"})
        ok = self.match(datetime(2026, 11, 19, 6, 45))       # morning before work
        night = self.match(datetime(2026, 11, 19, 23, 50))   # bedtime 00:40: window from 23:40
        g = self.guards()
        self.assertGreater(g[ok][0], 0)
        self.assertEqual(g[night][1], "sleep_window")

    def test_a_later_schedule_change_never_rewrites_the_past(self):
        self.schedule(datetime(2026, 11, 16, 9), **{"2026-11-19": "off", "2026-11-20": "am"})
        m = self.match(datetime(2026, 11, 19, 22, 10))       # in the window (bedtime 22:50)
        self.schedule(datetime(2026, 11, 21, 9), **{"2026-11-20": "off"})  # edited later
        self.assertEqual(self.guards()[m][1], "sleep_window")

    def test_shutdown_note_cp_uses_the_bedtime_of_that_night(self):
        self.schedule(datetime(2026, 11, 16, 9), **{"2026-11-19": "pm", "2026-11-20": "pm",
                                                     "2026-11-21": "am", "2026-11-22": "am"})
        self.add("shutdown_note_saved", {"note": "a"}, datetime(2026, 11, 20, 0, 10))   # Thu night, bed 00:40
        self.add("shutdown_note_saved", {"note": "b"}, datetime(2026, 11, 21, 23, 40))  # Sat night, bed 22:50
        rebuild_database(events_dir=self.events, db_path=self.db)
        conn = init_db(self.db)
        res = compute_ledger(conn, today=date(2026, 11, 25), now=datetime(2026, 11, 25, 12))
        conn.close()
        cps = sorted(u[0] for u in res.care_updates)
        self.assertEqual(cps, [0, 5])


if __name__ == "__main__":
    unittest.main()
