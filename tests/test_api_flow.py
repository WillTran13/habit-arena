"""
End-to-end API test: a real server on a free port, in the test sandbox.
Covers the main click path: create a Champion, start and finish a match,
quests, care, deadlines, Checkup, settings, and every read endpoint.
"""
import _sandbox  # noqa: F401  (temporary data folder and fixed time zone)

import json
import os
import shutil
import sys
import tempfile
import threading
import unittest
import urllib.request
from datetime import timedelta
from http.server import ThreadingHTTPServer
from pathlib import Path

sys.path.insert(0, str(Path(__file__).parent.parent))

from core.clock import now_utc
from core.events import append_event, create_event
from server import HabitArenaHandler


class TestApiFlow(unittest.TestCase):
    @classmethod
    def setUpClass(cls):
        # A private data folder, so this flow never mixes with other tests.
        cls.old_home = os.environ.get("HABIT_ARENA_HOME")
        cls.home = tempfile.mkdtemp(prefix="habit-arena-api-")
        os.environ["HABIT_ARENA_HOME"] = cls.home
        cls.httpd = ThreadingHTTPServer(("127.0.0.1", 0), HabitArenaHandler)
        cls.base = f"http://127.0.0.1:{cls.httpd.server_address[1]}"
        cls.thread = threading.Thread(target=cls.httpd.serve_forever, daemon=True)
        cls.thread.start()

    @classmethod
    def tearDownClass(cls):
        cls.httpd.shutdown()
        cls.httpd.server_close()
        os.environ["HABIT_ARENA_HOME"] = cls.old_home or ""
        shutil.rmtree(cls.home, ignore_errors=True)

    def get(self, path):
        with urllib.request.urlopen(self.base + path, timeout=10) as r:
            body = r.read()
            return json.loads(body) if r.headers.get_content_type() == "application/json" else body

    def post(self, path, data=None, expect_ok=True):
        req = urllib.request.Request(self.base + path, data=json.dumps(data or {}).encode(),
                                     headers={"Content-Type": "application/json"}, method="POST")
        try:
            with urllib.request.urlopen(req, timeout=10) as r:
                res = json.loads(r.read())
        except urllib.error.HTTPError as err:
            res = json.loads(err.read())
        if expect_ok:
            self.assertTrue(res.get("success"), res)
        return res

    def test_full_click_path(self):
        state = self.get("/api/state")
        self.assertTrue(any(c["is_vitality"] for c in state["champions"]))

        res = self.post("/api/champions", {"name": "Deep Learning", "role": "School", "weekly_goal": 3,
                                           "icon": "brain", "color": "#7FB3D5", "banked_section": "school"})
        cid = res["champion"]["id"]

        # Start and cancel a match before 10 minutes: no record, no penalty.
        self.post("/api/matches/start", {"champion_id": cid})
        self.assertIsNotNone(self.get("/api/state")["active_match"])
        self.post("/api/matches/start", {"champion_id": cid}, expect_ok=False)  # one match at a time
        self.post("/api/matches/cancel")
        state = self.get("/api/state")
        self.assertIsNone(state["active_match"])
        self.assertEqual(state["recent_matches"], [])

        # A match that started 30 minutes ago (25 planned) finishes as a full win.
        task = self.post("/api/tasks", {"champion_id": cid, "title": "Backprop derivation",
                                        "physical_action": "Open the notebook"})["task"]
        start = (now_utc() - timedelta(minutes=30)).isoformat()
        append_event(create_event("match_started", {"id": "m_test", "champion_id": cid, "task_id": task["id"],
                                                     "start_time": start, "planned_duration_minutes": 25}))
        active = self.get("/api/state")["active_match"]
        self.assertEqual(active["task_title"], "Backprop derivation")
        res = self.post("/api/matches/finish", {"outcome": "progress", "complete_task": True, "note": "Q1 done"})
        v = res["victory"]
        self.assertTrue(v["is_win"])
        self.assertEqual(v["duration_minutes"], 25)
        self.assertEqual(v["outcome"], "shipped")  # a finished quest counts as Shipped
        self.assertGreaterEqual(v["lp_earned"], 40)
        self.assertEqual(res["state"]["champions"][-1]["weekly"]["wins"], 1)
        self.assertEqual(res["state"]["open_tasks"], [])

        # Quests, capture, care, settings.
        self.post("/api/quick-capture", {"text": "read chapter 4 #DL tomorrow"})
        prev = self.get("/api/quick-capture/preview?text=" + urllib.request.quote("plan week #dl friday"))
        self.assertEqual(prev["champion_id"], cid)
        care = self.post("/api/care/log", {"action_type": "workout_or_run"})
        self.assertEqual(care["care_action"]["cp_awarded"], 20)
        self.post("/api/settings", {"prime_pm_start": "10:00", "regular_bedtime": "23:15"})
        st = self.get("/api/state")["settings"]
        self.assertEqual((st["prime_pm_start"], st["regular_bedtime"]), ("10:00", "23:15"))
        self.post("/api/shutdown", {"note": "Open the notebook at Q2"})

        # Deadlines and Clash.
        dl = self.post("/api/deadlines", {"champion_id": cid, "title": "A3", "due_date": "2099-01-10", "size": "small"})
        deadlines = self.get("/api/deadlines")["deadlines"]
        self.assertEqual(deadlines[0]["estimate_matches"], 2)
        self.post("/api/busy-days/toggle", {"reason": "travel"})

        # Skill tree.
        node = self.post("/api/nodes/create", {"champion_id": cid, "branch_name": "Theory", "title": "Calculus"})
        self.post("/api/nodes/create", {"champion_id": cid, "branch_name": "Theory", "title": "Backprop"})
        res = self.post("/api/nodes/update", {"id": node["node_id"], "state": "done"})
        self.assertIn(res["unlocked_node_ids"][0], [n["id"] for n in res["state"]["champions"][-1]["tree_nodes"]])

        # Checkup.
        recap = self.get("/api/checkup/recap")
        self.assertIn("four_week_bars", recap)
        self.post("/api/checkup/submit", {"week_start": recap["week_start"], "worked_note": "mornings",
                                          "blocked_note": "noise", "change_note": "start at 8",
                                          "champion_plans": [{"champion_id": cid, "weekly_goal": 4, "mode": "ranked"}]})
        self.assertIsNotNone(self.get("/api/state")["pinned_checkup"])

        # Every read endpoint answers.
        for path in ["/api/stats?period=season", "/api/stats?period=all_time&champion_id=" + cid, "/api/codex",
                     "/api/unlocks", "/api/season/history", "/api/champions/" + cid, "/api/rules", "/api/locales",
                     "/api/season/recap?season=3&year=2026", "/api/year/wrapped?year=2026", "/api/sync/status",
                     "/api/shortcuts/recipes", "/api/backups"]:
            data = self.get(path)
            self.assertNotIn("error", data if isinstance(data, dict) else {}, path)
        self.assertIn(b"<html", self.get("/"))
        self.assertIn(b"<html", self.get("/stats"))  # app routes fall back to the shell


if __name__ == "__main__":
    unittest.main()


class TestUndoOverHttp(TestApiFlow):
    """Every logging click returns an action; Undo and Redo work on it."""

    test_full_click_path = None  # runs once, in TestApiFlow

    def test_undo_and_redo(self):
        cp0 = self.get("/api/state")["balance"]["today_cp"]
        res = self.post("/api/care/log", {"action_type": "workout_or_run"})
        action = res["action"]
        self.assertEqual(action["kind"], "care")
        self.assertEqual(action["vars"]["type"], "workout_or_run")
        self.assertEqual(res["state"]["today_actions"][0]["id"], action["id"])
        self.assertGreater(res["state"]["balance"]["today_cp"], cp0)

        res = self.post("/api/actions/undo", {})             # no id: the newest action (like Cmd+Z)
        self.assertEqual(res["action"]["id"], action["id"])
        self.assertEqual(res["state"]["balance"]["today_cp"], cp0)
        self.assertTrue(res["state"]["today_actions"][0]["undone"])

        res = self.post("/api/actions/redo", {"action_id": action["id"]})
        self.assertGreater(res["state"]["balance"]["today_cp"], cp0)

        again = self.post("/api/actions/redo", {"action_id": action["id"]}, expect_ok=False)
        self.assertEqual(again["code"], "redo_nothing")
        missing = self.post("/api/actions/undo", {"action_id": "act_nope"}, expect_ok=False)
        self.assertEqual(missing["code"], "action_not_found")

    def test_undo_a_finished_match(self):
        cid = self.post("/api/champions", {"name": "Reading", "weekly_goal": 3})["champion"]["id"]
        mid = new_match(self, cid)
        res = self.post("/api/matches/finish", {"outcome": "shipped", "note": "chapter 4"})
        self.assertEqual(res["action"]["kind"], "match")
        self.assertEqual(res["action"]["vars"]["champion"], "Reading")
        self.assertTrue(any(m["id"] == mid for m in res["state"]["recent_matches"]))
        res = self.post("/api/actions/undo", {"action_id": res["action"]["id"]})
        self.assertFalse(any(m["id"] == mid for m in res["state"]["recent_matches"]))
        self.assertIsNone(res["state"]["active_match"])

    def test_settings_are_not_actions(self):
        res = self.post("/api/settings", {"sound": True})
        self.assertNotIn("action", res)


def new_match(case, cid, minutes=20):
    """A match that started a while ago, written as an event (the clock cannot wait in a test)."""
    start = now_utc() - timedelta(minutes=minutes)
    ev = create_event("match_started", {"id": "m_undo_test", "champion_id": cid, "start_time": start.isoformat(),
                                        "planned_duration_minutes": 25})
    append_event(ev)
    return "m_undo_test"


class TestScheduleOverHttp(TestApiFlow):
    """S1: a week of shifts in one click, one day edited, and Undo."""

    test_full_click_path = None  # runs once, in TestApiFlow

    def test_week_day_and_undo(self):
        state = self.get("/api/state")
        week = state["now"]["week_start"]
        today = state["now"]["logical_day"]
        self.assertFalse(state["schedule"]["today"]["is_set"])          # nothing set yet: a day off
        from datetime import date as _d, timedelta as _td
        mon = _d.fromisoformat(week)
        types = ["am", "am", "pm", "pm", "full", "off", "off"]
        days = [{"date": (mon + _td(days=i)).isoformat(), "type": t} for i, t in enumerate(types)]
        res = self.post("/api/schedule/week", {"week_start": week, "days": days})
        self.assertEqual(res["action"]["kind"], "schedule_week")
        sched = res["state"]["schedule"]
        self.assertEqual(sched["this_week_set"], 7)
        self.assertEqual([d["type"] for d in sched["this_week"]], types)
        today_type = types[(_d.fromisoformat(today) - mon).days]
        self.assertEqual(res["state"]["shift"], today_type)

        # Wednesday PM followed by Thursday PM: bedtime 00:40. Friday full day before Saturday off: 00:40.
        plans = self.get(f"/api/schedule?week={week}")["days"]
        self.assertEqual(plans[2]["bedtime"], "00:40")
        self.assertEqual(plans[4]["bedtime"], "00:40")
        self.assertEqual(plans[0]["bedtime"], "22:50")                   # AM tomorrow

        # One day with its own times, then undo it.
        res = self.post("/api/schedule/day", {"date": days[1]["date"], "type": "am", "start": "06:00", "end": "14:00"})
        plans = self.get(f"/api/schedule?week={week}")["days"]
        self.assertTrue(plans[1]["custom"])
        self.assertEqual(plans[0]["bedtime"], "21:20")
        self.post("/api/actions/undo", {"action_id": res["action"]["id"]})
        plans = self.get(f"/api/schedule?week={week}")["days"]
        self.assertFalse(plans[1]["custom"])

        bad = self.post("/api/schedule/day", {"date": "2026-02-30", "type": "am"}, expect_ok=False)
        self.assertEqual(bad["code"], "schedule_empty")


class TestHealthyWeekOverHttp(TestApiFlow):
    """S2: next week's check, suggestions, Apply as one action, and Undo."""

    test_full_click_path = None  # runs once, in TestApiFlow

    def test_check_apply_and_undo(self):
        from datetime import date as _d, timedelta as _td
        state = self.get("/api/state")
        nxt = _d.fromisoformat(state["now"]["week_start"]) + _td(days=7)
        types = ["pm", "am", "pm", "pm", "off", "full", "am"]
        days = [{"date": (nxt + _td(days=i)).isoformat(), "type": t} for i, t in enumerate(types)]
        self.post("/api/schedule/week", {"week_start": nxt.isoformat(), "days": days})

        week = self.get(f"/api/schedule?week={nxt.isoformat()}")
        health = week["health"][0]
        self.assertEqual((health["status"], health["to_fix"]), ("fix", 3))
        self.assertEqual(self.get("/api/state")["schedule"]["health"]["next_week"]["to_fix"], 3)
        items = [{"kind": s["kind"], "date": s["date"]} for s in health["suggestions"]]
        self.assertEqual(len(items), 2)                     # rest day on Sunday, Busy day on Tuesday

        res = self.post("/api/schedule/apply", {"items": items})
        self.assertEqual(res["action"]["kind"], "schedule_apply")
        self.assertEqual(res["state"]["schedule"]["health"]["next_week"]["status"], "planned")
        busy = self.get(f"/api/schedule?week={nxt.isoformat()}")["busy"]
        self.assertEqual(sorted(busy.values()), ["rest", "short_night"])

        self.post("/api/actions/undo", {"action_id": res["action"]["id"]})
        self.assertEqual(self.get(f"/api/schedule?week={nxt.isoformat()}")["busy"], {})

        bad = self.post("/api/schedule/apply", {"items": [{"kind": "shift", "date": days[0]["date"]}]}, expect_ok=False)
        self.assertEqual(bad["code"], "apply_empty")

    def test_rest_day_today_and_the_codex(self):
        today = self.get("/api/state")["now"]["logical_day"]
        self.assertFalse(self.get("/api/state")["schedule"]["today_rest"])
        res = self.post("/api/schedule/apply", {"items": [{"kind": "rest", "date": today}]})
        self.assertEqual(res["action"]["kind"], "schedule_apply_one")
        self.assertTrue(res["state"]["schedule"]["today_rest"])
        self.assertTrue(res["state"]["today_is_busy"])          # a rest day is a Busy day: the streak is safe
        # The Codex explains the schedule with numbers from rules.json, and every placeholder is filled.
        import json as _json
        import re as _re
        blob = _json.dumps(self.get("/api/codex"), ensure_ascii=False)
        self.assertIn("AM days 17:30–20:00", blob)
        self.assertEqual(_re.findall(r"\{[a-z_]+\}", blob), [])


class TestRewardsOverHttp(TestApiFlow):
    """E1: earn Embers with a match, add wishes, claim one, undo the claim."""

    test_full_click_path = None  # runs once, in TestApiFlow

    def test_wishlist_claim_and_undo(self):
        state = self.get("/api/state")
        self.assertEqual(state["embers"]["balance"], 0)
        res = self.post("/api/shop/wish", {"name": "Fancy coffee", "price": 20})
        self.assertEqual(res["action"]["kind"], "wish_added")
        coffee = res["shop"]["wishes"][0]
        self.post("/api/shop/wish", {"name": "Ski day", "price": 5000})
        bad = self.post("/api/shop/wish", {"name": "Free", "price": 0}, expect_ok=False)
        self.assertEqual(bad["code"], "wish_price")

        # Not enough Embers yet: the claim waits.
        res = self.post("/api/shop/claim", {"id": coffee["id"]}, expect_ok=False)
        self.assertEqual(res["code"], "not_enough_embers")

        # Earn points: a run gives CP (care points count as Embers too; a match at night would give 0 LP).
        self.post("/api/care", {"action_type": "workout_or_run"})
        lp = self.get("/api/state")["embers"]["balance"]
        self.assertGreaterEqual(lp, 20)
        shop = self.get("/api/shop")
        self.assertEqual(shop["embers"]["balance"], lp)
        self.assertTrue(shop["wishes"][0]["can_claim"])
        self.assertEqual(self.get("/api/state")["embers"]["claimable"], 1)

        # Claim: Embers go down, LP and rank stay the same.
        lp_before = [c["season_lp"] for c in self.get("/api/state")["champions"]]
        res = self.post("/api/shop/claim", {"id": coffee["id"]})
        self.assertEqual(res["action"]["kind"], "wish_claimed")
        self.assertEqual(res["balance_before"], lp)
        self.assertEqual(res["shop"]["embers"]["balance"], lp - 20)
        self.assertEqual([w["name"] for w in res["shop"]["claimed"]], ["Fancy coffee"])
        self.assertEqual([c["season_lp"] for c in res["state"]["champions"]], lp_before)
        again = self.post("/api/shop/claim", {"id": coffee["id"]}, expect_ok=False)   # once only
        self.assertEqual(again["code"], "wish_not_found")

        # Undo the claim: the wish is open again and the Embers come back.
        self.post("/api/actions/undo", {"id": res["action"]["id"]})
        shop = self.get("/api/shop")
        self.assertEqual(shop["embers"]["balance"], lp)
        self.assertEqual(shop["claimed"], [])

        # Edit and remove.
        self.post("/api/shop/wish/update", {"id": coffee["id"], "price": 25})
        self.assertEqual(self.get("/api/shop")["wishes"][0]["price"], 25)
        self.post("/api/shop/wish/remove", {"id": coffee["id"]})
        self.assertEqual([w["name"] for w in self.get("/api/shop")["wishes"]], ["Ski day"])

    def test_an_id_that_is_not_text_writes_nothing(self):
        """A list, an object, a number or true as an id: refused before any line is written
        (Swift: CommandFuzzTests). Before November 23, 2026 the line was written first, then the
        database refused the id with a 500, and the odd line stayed in the log."""
        from core import paths
        events = Path(paths.layout()["events"])

        def lines():
            return sum(len(f.read_text(encoding="utf-8").splitlines()) for f in events.glob("*.jsonl"))

        for path, body in [("/api/tasks/complete", {"id": ["a", 2]}), ("/api/tasks/archive", {"id": {"a": 1}}),
                           ("/api/tasks/main", {"id": 5}), ("/api/tasks/update", {"id": ["a", 2], "title": "x"}),
                           ("/api/deadlines/complete", {"id": True}), ("/api/deadlines/update", {"id": ["a"]}),
                           ("/api/actions/undo", {"action_id": ["x"]}), ("/api/clash/start", {"deadline_id": []}),
                           ("/api/matches/start", {"champion_id": [1]})]:
            before = lines()
            res = self.post(path, body, expect_ok=False)
            self.assertFalse(res.get("success"), path)
            self.assertEqual(res.get("code"), "bad_request", f"{path}: {res}")
            self.assertEqual(lines(), before, f"nothing written for {path}")
        # null and text still pass to the command as before.
        res = self.post("/api/tasks/complete", {"id": None}, expect_ok=False)
        self.assertIn("task id", res.get("error", ""))

    def test_odd_values_get_the_answers_swift_gives(self):
        """Odd values where Python gave a 500 and Swift a clear answer (November 23, 2026)."""
        res = self.post("/api/care", {"action_type": ["a"]})       # unknown care: a recall break
        self.assertEqual(res["care_action"]["action_type"], "recall_break_finished")
        self.post("/api/actions/undo", {"action_id": res["action"]["id"]})  # the classes below share this data
        res = self.post("/api/schedule/week", {"days": 3.7}, expect_ok=False)
        self.assertEqual(res.get("code"), "schedule_empty")
        res = self.post("/api/schedule/preview", {"week_start": True}, expect_ok=False)
        self.assertEqual((res.get("code"), res.get("error")), ("bad_request", "Unknown week"))
        res = self.post("/api/schedule/preview", {"days": 1000000000000})
        self.assertIn("days", res)

    def test_a_year_or_season_that_is_not_a_number(self):
        """A typed URL with a year or season that is not a number: 400, not a 500 (November 23, 2026)."""
        import urllib.error
        for path in ("/api/year/wrapped?year=abc", "/api/year/wrapped?year=0", "/api/season/recap?year=x&season=1",
                     "/api/season/recap?year=2026&season=x", "/api/season/recap?year=0&season=1",
                     "/api/season/recap?season=99999999999999999999"):
            with self.assertRaises(urllib.error.HTTPError, msg=path) as caught:
                self.get(path)
            self.assertEqual(caught.exception.code, 400, path)

    def test_two_starts_at_once_make_one_match(self):
        """A double click sends two "start match" requests at once. The server answers requests on
        several threads, and both passed the "a match is already running" check: two matches ran,
        one of them never ended. Commands now run one at a time, as in the Swift engine (November 23, 2026)."""
        import threading
        from core import paths
        state = self.get("/api/state")
        if state.get("active_match"):
            self.post("/api/matches/cancel", {}, expect_ok=False)
        champs = [c for c in state["champions"] if not c.get("is_vitality") and not c.get("is_benched")]
        cid = champs[0]["id"] if champs else self.post("/api/champions", {"name": "Race"})["champion"]["id"]
        events = Path(paths.layout()["events"])
        def starts():
            return sum(f.read_text(encoding="utf-8").count('"match_started"') for f in events.glob("*.jsonl"))
        before = starts()
        answers = []
        def go():
            answers.append(self.post("/api/matches/start", {"champion_id": cid, "planned_minutes": 25}, expect_ok=False))
        threads = [threading.Thread(target=go) for _ in range(2)]
        for t in threads:
            t.start()
        for t in threads:
            t.join()
        self.assertEqual(sorted(bool(a.get("success")) for a in answers), [False, True], answers)
        self.assertEqual(starts() - before, 1, "one match_started line")
        self.post("/api/matches/cancel", {})

    def test_world_projects(self):
        """E2: before the climb nothing is open; in the first season the first region's projects are."""
        shop = self.get("/api/shop")
        if not shop["projects_open"]:
            self.assertEqual(shop["projects"]["regions"], [])
        os.environ["HABIT_ARENA_DEV"] = "1"
        os.environ["HABIT_ARENA_CAMPAIGN_DATE"] = "2027-01-10"
        try:
            self.post("/api/care", {"action_type": "workout_or_run"})
            shop = self.get("/api/shop")
            self.assertTrue(shop["projects_open"])
            region = shop["projects"]["regions"][0]
            small = next(p for p in region["projects"] if p["size"] == "small")
            bal = shop["embers"]["balance"]
            res = self.post("/api/shop/fund", {"id": small["id"], "amount": 10})
            self.assertEqual(res["action"]["kind"], "project_funded")
            self.assertEqual((res["amount"], res["built_now"]), (10, False))
            self.assertEqual(res["shop"]["embers"]["balance"], bal - 10)
            too_much = self.post("/api/shop/fund", {"id": small["id"], "amount": 10 ** 6}, expect_ok=False)
            self.assertEqual(too_much["code"], "not_enough_embers")
            nope = self.post("/api/shop/fund", {"id": "no-such-project", "amount": 5}, expect_ok=False)
            self.assertEqual(nope["code"], "project_not_found")
            self.post("/api/actions/undo", {"id": res["action"]["id"]})
            self.assertEqual(self.get("/api/shop")["embers"]["balance"], bal)
        finally:
            os.environ.pop("HABIT_ARENA_DEV", None)
            os.environ.pop("HABIT_ARENA_CAMPAIGN_DATE", None)


class TestBackupsOverHttp(TestApiFlow):
    """Revision 6 (D2, D3): the data panel, the Time Machine reminder, Done with Undo, and the snooze."""

    test_full_click_path = None  # runs once, in TestApiFlow

    def test_storage_overview(self):
        s = self.get("/api/storage")
        for key in ("events", "data", "backups", "cloud", "history", "drill", "time_machine"):
            self.assertIn(key, s)
        self.assertFalse(s["history"]["configured"])
        self.assertIsNone(s["time_machine"]["date"])          # tests never ask macOS

    def test_reminder_done_undo_and_snooze(self):
        reward = self.get("/api/rules")["backup"]["time_machine"]["reward_embers"]
        state = self.get("/api/state")
        self.assertFalse(state["backup_reminder"]["enabled"])  # off until turned on
        state = self.post("/api/settings", {"tm_reminder": True})["state"]
        self.assertTrue(state["backup_reminder"]["due"])
        before = state["embers"]["balance"]
        res = self.post("/api/backup/confirm")
        self.assertEqual(res["reward"], reward)
        self.assertEqual(res["state"]["embers"]["balance"], before + reward)
        self.assertFalse(res["state"]["backup_reminder"]["due"])
        lp_before = sum(c["season_lp"] for c in state["champions"])
        self.assertEqual(sum(c["season_lp"] for c in res["state"]["champions"]), lp_before)   # Embers only
        undone = self.post("/api/actions/undo", {"id": res["action"]["id"]})["state"]
        self.assertEqual(undone["embers"]["balance"], before)
        self.assertTrue(undone["backup_reminder"]["due"])
        snoozed = self.post("/api/backup/snooze")
        self.assertFalse(snoozed["state"]["backup_reminder"]["due"])
        self.assertEqual(snoozed["state"]["backup_reminder"]["snoozed_until"], snoozed["snoozed_until"])


class TestMatchLength(unittest.TestCase):
    """Energy sets the match length (SPEC 4e, November 21, 2026)."""

    def test_lengths(self):
        from core.scoring import match_minutes, load_rules
        r = load_rules()
        self.assertEqual(match_minutes(25, "medium", r), 25)
        self.assertEqual(match_minutes(25, "high", r), 50)
        self.assertEqual(match_minutes(25, "low", r), 25)          # low offers the warm-up instead
        self.assertEqual(match_minutes(25, None, r), 25)
        self.assertEqual(match_minutes(60, "high", r), r["match"]["long_match_max_minutes"])   # capped
        self.assertEqual(match_minutes(95, "high", r), 95)         # never shorter than the Champion's own
        self.assertEqual(match_minutes(35, "high", r), 70)
