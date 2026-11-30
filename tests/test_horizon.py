"""
A Champion's horizon (November 30, 2026): an optional Target End Date on a Champion.

With an end date, the Champion's rank runs for its whole horizon (no season reset) on a
ladder scaled to the horizon's days: the season pace for Bronze to Diamond, a daily
focus density with an hour floor for Master, Grandmaster and Challenger, and a daily focus
limit for its rank LP that follows its preset. Without one, nothing changes.
"""
import _sandbox  # noqa: F401  (temporary data folder and fixed time zone)

import sys
import unittest
from datetime import date, timedelta
from pathlib import Path

sys.path.insert(0, str(Path(__file__).parent.parent))

import test_api_flow
from core.clock import now_utc
from core.streaks import to_logical_day


class TestEndDateOverHttp(test_api_flow.TestApiFlow):
    """The Target End Date through the HTTP commands (Swift has the same)."""

    test_full_click_path = None  # runs once, in test_api_flow

    def champ(self, **extra):
        body = {"name": "Course", "role": "School"}
        body.update(extra)
        return self.post("/api/champions", body)["champion"]["id"]

    def champ_state(self, cid):
        return next(c for c in self.get("/api/state")["champions"] if c["id"] == cid)

    def test_no_end_date_is_an_open_champion(self):
        c = self.champ_state(self.champ())
        self.assertIsNone(c["end_date"])
        self.assertIsNone(c["horizon"])

    def test_end_date_is_kept_and_shown_as_a_horizon(self):
        today = to_logical_day(now_utc())
        end = today + timedelta(days=29)
        cid = self.champ(end_date=end.isoformat())
        c = self.champ_state(cid)
        self.assertEqual(c["end_date"], end.isoformat())
        self.assertEqual(c["horizon"], {"start": today.isoformat(), "end": end.isoformat(), "days": 30,
                                         "days_left": 29, "over": False})

    def test_end_date_changes_and_clears(self):
        today = to_logical_day(now_utc())
        cid = self.champ(end_date=(today + timedelta(days=6)).isoformat())
        self.post("/api/champions/update", {"id": cid, "end_date": (today + timedelta(days=13)).isoformat()})
        self.assertEqual(self.champ_state(cid)["horizon"]["days"], 14)
        self.post("/api/champions/update", {"id": cid, "end_date": ""})
        c = self.champ_state(cid)
        self.assertIsNone(c["end_date"])
        self.assertIsNone(c["horizon"])

    def test_end_date_on_the_first_day_is_a_one_day_horizon(self):
        today = to_logical_day(now_utc())
        c = self.champ_state(self.champ(end_date=today.isoformat()))
        self.assertEqual((c["horizon"]["days"], c["horizon"]["days_left"]), (1, 0))

    def test_bad_or_early_end_dates_are_refused(self):
        today = to_logical_day(now_utc())
        res = self.post("/api/champions", {"name": "Bad", "end_date": "next friday"}, expect_ok=False)
        self.assertEqual(res["code"], "bad_end_date")
        res = self.post("/api/champions", {"name": "Early", "end_date": (today - timedelta(days=1)).isoformat()},
                        expect_ok=False)
        self.assertEqual(res["code"], "end_before_start")
        cid = self.champ()
        res = self.post("/api/champions/update", {"id": cid, "end_date": "2020-01-01"}, expect_ok=False)
        self.assertEqual(res["code"], "end_before_start")
        self.assertIsNone(self.champ_state(cid)["end_date"])


if __name__ == "__main__":
    unittest.main()
