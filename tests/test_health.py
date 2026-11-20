"""
Healthy-week check (Revision 3, chunk S2).

A week (Monday to Sunday) is healthy when:
  1. Sleep: every night gives at least 7.5 hours (no short nights).
  2. Rest day: at least one day with no matches (a Busy day with the reason "rest",
     or a day that already passed with no matches).
Work sets the shifts, so suggestions never change a shift. They only mark days:
  - "rest": make one day the rest day (the hardest day that is still ahead),
  - "busy": mark the day after a short night as a Busy day, so goals shrink.
"""
import _sandbox  # noqa: F401  (temporary data folder and fixed time zone)

import sys
import unittest
from datetime import date, timedelta
from pathlib import Path

sys.path.insert(0, str(Path(__file__).parent.parent))

from core.health import check_week
from core.schedule import prefs_from

MON = date(2026, 11, 23)
BEFORE = date(2026, 11, 20)  # "today" for a week that has not started


def prefs(**settings):
    return prefs_from(lambda k: settings.get(k))


def week(*types):
    """{date: entry} from Monday."""
    return {MON + timedelta(days=i): {"type": t} for i, t in enumerate(types) if t}


def check(types, busy=None, match_days=(), today=BEFORE, **settings):
    return check_week(MON, week(*types), prefs(**settings), busy or {}, set(match_days), today)


class TestSleepCheck(unittest.TestCase):
    def test_a_week_without_turnarounds_sleeps_enough(self):
        res = check(["am", "am", "pm", "pm", "off", "off", "am"], busy={MON + timedelta(days=4): "rest"})
        self.assertTrue(res["sleep"]["ok"])
        self.assertEqual(res["sleep"]["nights"], [])
        self.assertTrue(res["healthy"])
        self.assertEqual(res["suggestions"], [])

    def test_pm_then_am_is_a_short_night(self):
        res = check(["pm", "am", "off", "off", "off", "off", "off"], busy={MON + timedelta(days=4): "rest"})
        self.assertFalse(res["healthy"])
        [night] = res["sleep"]["nights"]
        tue = (MON + timedelta(days=1)).isoformat()
        self.assertEqual(night["date"], tue)                 # the night you wake up on Tuesday
        self.assertEqual((night["bedtime"], night["wake"]), ("00:40", "06:20"))
        self.assertAlmostEqual(night["hours"], 5.67, places=2)
        self.assertAlmostEqual(night["short_by"], 1.83, places=2)
        self.assertTrue(night["turnaround"])
        self.assertEqual(res["suggestions"], [{"id": f"busy:{tue}", "kind": "busy", "date": tue,
                                               "why": "short_night", "hours": 5.67}])

    def test_the_night_into_monday_counts(self):
        entries = week("am")
        entries[MON - timedelta(days=1)] = {"type": "full"}   # Sunday before: Full day
        res = check_week(MON, entries, prefs(), {MON + timedelta(days=5): "rest"}, set(), BEFORE)
        self.assertEqual([n["date"] for n in res["sleep"]["nights"]], [MON.isoformat()])

    def test_a_past_short_night_gets_no_suggestion(self):
        today = MON + timedelta(days=3)
        res = check(["pm", "am", "off", "off", "off", "off", "off"], match_days=[MON + timedelta(days=2)],
                    busy={MON + timedelta(days=5): "rest"}, today=today)
        self.assertFalse(res["sleep"]["ok"])
        self.assertEqual(res["suggestions"], [])
        self.assertTrue(res["sleep"]["nights"][0]["past"])
        self.assertEqual((res["status"], res["to_fix"]), ("planned", 0))   # nothing left to change

    def test_travel_time_counts(self):
        # With no travel, PM then AM is 00:30 to 06:30 (6 h); travel adds 10 minutes each side.
        res = check(["pm", "am"], travel_minutes="0", busy={MON + timedelta(days=5): "rest"})
        self.assertAlmostEqual(res["sleep"]["nights"][0]["hours"], 6.0, places=2)


class TestRestDayCheck(unittest.TestCase):
    def test_no_rest_day_suggests_the_hardest_day_ahead(self):
        # Tue is a Full day, Wed follows a short night (Full day then AM).
        res = check(["am", "full", "am", "pm", "pm", "off", "off"])
        self.assertFalse(res["rest"]["ok"])
        wed = (MON + timedelta(days=2)).isoformat()
        rest = [s for s in res["suggestions"] if s["kind"] == "rest"]
        self.assertEqual(rest, [{"id": f"rest:{wed}", "kind": "rest", "date": wed, "why": "short_night", "hours": 5.67}])
        # The rest day covers the short night: no second suggestion for Wednesday.
        self.assertEqual([s for s in res["suggestions"] if s["kind"] == "busy"], [])

    def test_a_full_day_is_the_next_best_rest_day(self):
        res = check(["am", "am", "pm", "pm", "off", "full", "off"])
        self.assertEqual(res["sleep"]["nights"], [])
        self.assertEqual(res["suggestions"][0]["date"], (MON + timedelta(days=5)).isoformat())
        self.assertEqual(res["suggestions"][0]["why"], "full_day")

    def test_a_planned_rest_day_passes(self):
        res = check(["am", "am", "pm", "pm", "off", "full", "off"], busy={MON + timedelta(days=6): "rest"})
        self.assertTrue(res["rest"]["ok"])
        self.assertEqual(res["rest"]["planned"], [(MON + timedelta(days=6)).isoformat()])
        self.assertTrue(res["healthy"])

    def test_a_busy_day_for_another_reason_is_not_a_rest_day(self):
        res = check(["am", "am", "pm", "pm", "off", "full", "off"], busy={MON + timedelta(days=5): "Long shift"})
        self.assertFalse(res["rest"]["ok"])

    def test_a_past_day_without_matches_counts_as_rest(self):
        today = MON + timedelta(days=3)
        played = [MON, MON + timedelta(days=2)]               # Tuesday had no matches
        res = check(["am", "am", "pm", "pm", "off", "off", "off"], match_days=played, today=today)
        self.assertTrue(res["rest"]["ok"])
        self.assertEqual(res["rest"]["done"], [(MON + timedelta(days=1)).isoformat()])

    def test_today_is_a_rest_candidate_only_without_matches(self):
        sun = MON + timedelta(days=6)
        played = [MON + timedelta(days=i) for i in range(7)]
        res = check(["off"] * 7, match_days=played, today=sun)
        self.assertFalse(res["rest"]["ok"])
        self.assertEqual(res["suggestions"], [])               # nothing left to plan
        self.assertEqual(res["to_fix"], 0)
        res = check(["off"] * 7, match_days=played[:6], today=sun)
        self.assertEqual(res["suggestions"][0]["date"], sun.isoformat())


class TestStatus(unittest.TestCase):
    def test_status_moves_from_fix_to_planned_after_applying(self):
        types = ["pm", "am", "pm", "pm", "off", "full", "am"]       # short nights into Tue and Sun
        res = check(types)
        self.assertEqual((res["status"], res["to_fix"]), ("fix", 3))
        busy = {date.fromisoformat(s["date"]): ("rest" if s["kind"] == "rest" else "short_night")
                for s in res["suggestions"]}
        res = check(types, busy=busy)
        self.assertEqual((res["status"], res["to_fix"]), ("planned", 0))
        self.assertFalse(res["healthy"])                          # the shifts are still a turnaround
        self.assertEqual(res["suggestions"], [])
        res = check(["am"] * 5 + ["off", "off"], busy={MON + timedelta(days=6): "rest"})
        self.assertEqual(res["status"], "healthy")


class TestIncompleteWeek(unittest.TestCase):
    def test_unset_days_are_listed(self):
        res = check(["am", "am", None, None, "pm", "off", "off"], busy={MON + timedelta(days=5): "rest"})
        self.assertEqual(res["days_set"], 5)
        self.assertEqual(res["unset"], [(MON + timedelta(days=2)).isoformat(), (MON + timedelta(days=3)).isoformat()])


if __name__ == "__main__":
    unittest.main()
