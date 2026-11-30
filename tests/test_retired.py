"""
Retired Champions (November 30, 2026): a read-only record of a Champion you finished.

Retire only hides a Champion (SPEC section 4h: never delete history). The state now lists
each retired Champion with the rank it had on the day it retired, its total hours, its
Mastery and its dates, and its profile shows that final rank instead of an empty one.
Activate brings it back as before.
"""
import _sandbox  # noqa: F401  (temporary data folder and fixed time zone)

import os
import sys
import unittest
from datetime import date, timedelta
from pathlib import Path

sys.path.insert(0, str(Path(__file__).parent.parent))

import test_api_flow
from core.clock import now_utc
from core.events import append_event, create_event
from core.streaks import to_logical_day


class TestRetiredChampions(test_api_flow.TestApiFlow):
    test_full_click_path = None  # runs once, in test_api_flow

    def champ(self, name="Course", **extra):
        body = {"name": name, "role": "School"}
        body.update(extra)
        return self.post("/api/champions", body)["champion"]["id"]

    def play(self, cid, n=2, minutes=60, outcome="shipped"):
        """n finished matches of `minutes`, back to back, ending now."""
        for i in range(n):
            start = now_utc() - timedelta(minutes=minutes * (n - i))
            append_event(create_event("match_started", {
                "id": f"m_{cid}_{i}_{start.timestamp():.0f}", "champion_id": cid,
                "start_time": start.isoformat(), "planned_duration_minutes": minutes}))
            self.post("/api/matches/finish", {"outcome": outcome})

    def state(self):
        return self.get("/api/state")

    def active(self, cid):
        return next(c for c in self.state()["champions"] if c["id"] == cid)

    def retired(self, cid):
        return next((c for c in self.state()["retired_champions"] if c["id"] == cid), None)

    def retire(self, cid):
        self.post("/api/champions/update", {"id": cid, "is_retired": True})

    def test_a_retired_champion_keeps_its_final_rank_and_hours(self):
        cid = self.champ("Thesis")
        self.play(cid, n=3)
        before = self.active(cid)
        self.assertGreater(before["season_lp"], 0)
        self.retire(cid)
        s = self.state()
        self.assertNotIn(cid, [c["id"] for c in s["champions"]])
        r = self.retired(cid)
        self.assertIsNotNone(r)
        today = to_logical_day(now_utc()).isoformat()
        self.assertEqual(r["retired_on"], today)
        self.assertEqual(r["final_lp"], before["season_lp"])
        self.assertEqual(r["rank"]["display_name"], before["rank"]["display_name"])
        self.assertEqual(r["total_hours"], before["total_hours"])
        self.assertEqual(r["mastery_level"], before["mastery_level"])
        self.assertEqual(r["created_at"], before["created_at"])
        self.assertEqual((r["name"], r["role"], r["color"], r["is_retired"]), ("Thesis", "School", before["color"], True))
        self.assertIsNone(r["end_date"])
        self.assertIsNone(r["horizon"])

    def test_the_final_rank_holds_after_the_season_changes(self):
        cid = self.champ("Old course")
        self.play(cid, n=3)
        self.retire(cid)
        kept = self.retired(cid)
        old = os.environ["HABIT_ARENA_NOW"]
        try:
            os.environ["HABIT_ARENA_NOW"] = "2027-01-12T18:00:00Z"
            later = self.retired(cid)
        finally:
            os.environ["HABIT_ARENA_NOW"] = old
        self.assertEqual((later["final_lp"], later["rank"]["display_name"], later["retired_on"]),
                         (kept["final_lp"], kept["rank"]["display_name"], kept["retired_on"]))

    def test_a_horizon_keeps_its_end_date_and_ladder(self):
        today = to_logical_day(now_utc())
        end = (today + timedelta(days=13)).isoformat()
        cid = self.champ("Sprint", end_date=end)
        self.play(cid, n=2)
        before = self.active(cid)
        self.retire(cid)
        r = self.retired(cid)
        self.assertEqual(r["end_date"], end)
        self.assertEqual(r["horizon"]["days"], 14)
        self.assertEqual(r["rank"], before["rank"])

    def test_activate_brings_it_back(self):
        cid = self.champ("Back again")
        self.play(cid, n=1)
        self.retire(cid)
        self.assertIsNotNone(self.retired(cid))
        self.post("/api/champions/update", {"id": cid, "is_benched": False, "is_retired": False})
        self.assertIsNone(self.retired(cid))
        self.assertEqual(self.active(cid)["name"], "Back again")

    def test_the_profile_shows_the_final_rank_and_history(self):
        cid = self.champ("Finished")
        self.play(cid, n=2)
        before = self.active(cid)
        self.retire(cid)
        p = self.get(f"/api/champions/{cid}")
        self.assertTrue(p["champion"]["is_retired"])
        self.assertEqual(p["champion"]["rank"]["display_name"], before["rank"]["display_name"])
        self.assertEqual(p["champion"]["retired_on"], self.retired(cid)["retired_on"])
        self.assertEqual(len(p["matches"]), 2)
        self.assertEqual(p["lifetime_hours"], before["total_hours"])

    def test_newest_retired_first_and_never_vitality(self):
        a = self.champ("First out")
        b = self.champ("Second out")
        self.retire(a)
        self.retire(b)
        self.post("/api/champions/update", {"id": "vitality", "is_retired": True}, expect_ok=False)
        ids = [c["id"] for c in self.state()["retired_champions"]]
        self.assertNotIn("vitality", ids)
        self.assertLess(ids.index(b), ids.index(a))


from test_rank_revamp import LedgerHarness  # noqa: E402


class TestRetiringInTheLedger(LedgerHarness):
    """Retiring never takes back what the week already earned (the goal bonus, its LP and Embers)."""

    def retire(self, cid, at):
        self.conn.execute("UPDATE champions SET is_retired = 1 WHERE id = ?", (cid,))
        self.conn.execute("INSERT INTO champion_history (champion_id, key, value, effective_at) "
                          "VALUES (?, 'is_retired', '1', ?)", (cid, at))

    def test_the_week_it_retires_keeps_a_goal_it_met(self):
        week = date(2026, 11, 9)                       # a Monday
        for i in range(3):                             # goal 3, met on Wednesday
            self.match(week + timedelta(days=i), 15)
        self.retire("c1", "2026-11-12T18:00:00+00:00")  # Thursday
        res = self.ledger(date(2026, 11, 25))
        bonus = self.rows(res, "weekly_goal")
        self.assertEqual(len(bonus), 1)
        self.assertGreater(bonus[0][8], 0)              # its Embers too
        rec = res.weeks[("c1", week)]
        self.assertTrue(rec.goal_met)
        self.assertFalse(rec.sits_out)
        self.assertTrue(res.weeks[("c1", week + timedelta(days=7))].sits_out)

    def test_a_retire_week_with_the_goal_unmet_sits_out(self):
        prev = date(2026, 11, 2)
        for i in range(3):
            self.match(prev + timedelta(days=i), 15)   # the week before: met
        week = date(2026, 11, 9)
        self.match(week, 15)                           # 1 of 3
        self.retire("c1", "2026-11-12T18:00:00+00:00")
        res = self.ledger(date(2026, 11, 25))
        self.assertEqual(len(self.rows(res, "weekly_goal")), 1)   # only the week before
        self.assertTrue(res.weeks[("c1", week)].sits_out)         # no break in the streak

    def test_retired_at_the_start_of_a_week_sits_it_out(self):
        self.retire("c1", "2026-11-08T18:00:00+00:00")  # Sunday
        rec = self.ledger(date(2026, 11, 25)).weeks[("c1", date(2026, 11, 9))]
        self.assertTrue(rec.frozen)
        self.assertEqual(rec.goal, 0)


if __name__ == "__main__":
    unittest.main()
