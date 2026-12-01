"""
Tests for the revision (DOCUMENTATION.md, "Revision 2"):
local time zone, open weeks, the LP ledger, match lifecycle, pace, capture.
"""
import _sandbox  # noqa: F401  (temporary data folder and fixed time zone)

import json
import os
import shutil
import sqlite3
import sys
import tempfile
import unittest
from datetime import date, datetime, timedelta, timezone
from pathlib import Path

sys.path.insert(0, str(Path(__file__).parent.parent))

from core.clock import now_utc
from core.database import init_db
from core.deadlines import calculate_deadline_pace, get_deadlines_summary
from core.events import append_event, create_event, rebuild_database
from core.ledger import compute_ledger
from core.scoring import load_rules
from core.stats import review_week_for
from core.streaks import compute_weekly_streaks, to_logical_day
from core.tree import parse_quick_capture


class TimeZoneSwitch:
    """Run a block with another local time zone."""

    def __init__(self, name):
        self.name = name

    def __enter__(self):
        self.old = os.environ.get("HABIT_ARENA_TZ")
        os.environ["HABIT_ARENA_TZ"] = self.name

    def __exit__(self, *exc):
        if self.old is None:
            os.environ.pop("HABIT_ARENA_TZ", None)
        else:
            os.environ["HABIT_ARENA_TZ"] = self.old


class TestLocalDayBoundary(unittest.TestCase):
    def test_utc_timestamps_use_local_0400(self):
        """A 21:30 match on Pacific time (05:30 UTC next day) belongs to the local day."""
        with TimeZoneSwitch("America/Los_Angeles"):
            evening = datetime(2026, 11, 20, 5, 30, tzinfo=timezone.utc)   # Nov 19, 21:30 PST
            late = datetime(2026, 11, 20, 11, 30, tzinfo=timezone.utc)      # Nov 20, 03:30 PST
            morning = datetime(2026, 11, 20, 12, 30, tzinfo=timezone.utc)   # Nov 20, 04:30 PST
            self.assertEqual(to_logical_day(evening), date(2026, 11, 19))
            self.assertEqual(to_logical_day(late), date(2026, 11, 19))
            self.assertEqual(to_logical_day(morning), date(2026, 11, 20))

    def test_naive_times_stay_local(self):
        self.assertEqual(to_logical_day(datetime(2026, 11, 19, 3, 59)), date(2026, 11, 18))


class TestOpenWeek(unittest.TestCase):
    def test_current_week_never_breaks_the_streak(self):
        weeks = [
            {"week_start": date(2026, 11, 2), "goal_met": True, "is_frozen": False},
            {"week_start": date(2026, 11, 9), "goal_met": True, "is_frozen": False},
            {"week_start": date(2026, 11, 16), "goal_met": False, "is_frozen": False},  # this week, still open
        ]
        res = compute_weekly_streaks(weeks, current_week_start=date(2026, 11, 16))
        self.assertEqual(res.current_streak, 2)
        # Once the week is over and missed, the streak ends (best stays 2).
        res_after = compute_weekly_streaks(weeks, current_week_start=date(2026, 11, 23))
        self.assertEqual(res_after.current_streak, 0)
        self.assertEqual(res_after.best_streak, 2)


class LedgerCase(unittest.TestCase):
    """A small database filled directly with facts, then run through the ledger."""

    def setUp(self):
        self.dir = tempfile.mkdtemp()
        self.db = str(Path(self.dir) / "ledger.db")
        self.conn = init_db(self.db)
        self.created = "2026-10-01T16:00:00+00:00"
        self.champion("c1", goal=3)
        self.conn.execute("""INSERT INTO champions (id, name, role, weekly_goal, created_at, is_vitality)
                             VALUES ('vitality', 'Vitality', 'Health', 1, ?, 1)""", (self.created,))
        self.n = 0

    def tearDown(self):
        self.conn.close()
        shutil.rmtree(self.dir, ignore_errors=True)

    def champion(self, cid, goal=3, created=None):
        created = created or self.created
        self.conn.execute("INSERT INTO champions (id, name, role, weekly_goal, created_at) VALUES (?, ?, 'School', ?, ?)",
                          (cid, cid.upper(), goal, created))
        for key, val in (("weekly_goal", goal), ("mode", "ranked"), ("is_benched", 0), ("is_retired", 0)):
            self.conn.execute("INSERT INTO champion_history (champion_id, key, value, effective_at) VALUES (?, ?, ?, ?)",
                              (cid, key, str(val), created))

    def match(self, day: date, hour: int, outcome="progress", minutes=25, cid="c1"):
        self.n += 1
        start = datetime(day.year, day.month, day.day, hour, 0, tzinfo=timezone.utc)
        self.conn.execute("""INSERT INTO matches (id, champion_id, start_time, end_time, duration_minutes, outcome,
                             created_at) VALUES (?, ?, ?, ?, ?, ?, ?)""",
                          (f"m{self.n}", cid, start.isoformat(), (start + timedelta(minutes=minutes)).isoformat(),
                           minutes, outcome, start.isoformat()))
        return f"m{self.n}"

    def care(self, day: date, hour: int, action="workout_or_run"):
        self.n += 1
        at = datetime(day.year, day.month, day.day, hour, 0, tzinfo=timezone.utc).isoformat()
        self.conn.execute("INSERT INTO care_actions (id, action_type, created_at) VALUES (?, ?, ?)",
                          (f"care{self.n}", action, at))

    def run_ledger(self, today: date):
        return compute_ledger(self.conn, today=today,
                              now=datetime(today.year, today.month, today.day, 23, 0))

    @staticmethod
    def match_lp(res, mid):
        return next(u for u in res.match_updates if u[4] == mid)

    @staticmethod
    def rows(res, source, cid="c1"):
        return [r for r in res.rows if r[2] == source and r[1] == cid]


class TestLedger(LedgerCase):
    def test_first_win_cap_and_weekly_goal(self):
        rules = load_rules()
        mon = date(2026, 11, 9)
        ids = [self.match(mon, h) for h in (8, 9, 10, 11)]  # 4 wins on one day
        res = self.run_ledger(mon + timedelta(days=6))
        # Rank LP (rank revamp): no 3-wins cap; 25 minutes = 25 LP, +10 for the first win.
        self.assertEqual(self.match_lp(res, ids[0])[0], 25 + rules["rank"]["first_win_of_day_bonus_lp"])
        self.assertEqual(self.match_lp(res, ids[1])[0], 25)
        self.assertEqual(self.match_lp(res, ids[3])[0], 25)
        self.assertIsNone(self.match_lp(res, ids[3])[3])
        self.assertEqual(self.match_lp(res, ids[3])[1], 1)
        # Reward points keep today's rules, the daily cap of 3 LP wins included.
        base = rules["scoring"]["outcome_lp"]["progress"]
        rewards = [sum(r[8] for r in res.rows if r[6] == i and r[2] == "match") for i in ids]
        self.assertEqual(rewards, [base + rules["scoring"]["first_win_of_day_bonus_lp"], base, base, 0])
        self.assertEqual(json.loads(self.match_lp(res, ids[3])[2]).get("reward_guard"), "daily_cap")
        goal_rows = self.rows(res, "weekly_goal")
        self.assertEqual(len(goal_rows), 1)                                # once per week
        self.assertEqual(goal_rows[0][3], rules["rank"]["weekly_goal_met_bonus_lp"])
        self.assertEqual(goal_rows[0][8], rules["scoring"]["weekly_goal_met_bonus_lp"])
        self.assertEqual(goal_rows[0][6], ids[2])                          # the 3rd win met the goal of 3

    def test_short_match_is_abandoned(self):
        mid = self.match(date(2026, 11, 10), 9, minutes=9)
        res = self.run_ledger(date(2026, 11, 15))
        self.assertEqual(self.match_lp(res, mid)[:2], (0, 0))

    def test_focus_limit_and_sleep_window(self):
        day = date(2026, 11, 11)
        long_ids = [self.match(day, 6 + i, minutes=60, cid="c1") for i in range(4)]  # 4 hours
        self.champion("c2")
        after_limit = self.match(day, 12, cid="c2")
        night = self.match(date(2026, 11, 12), 23, cid="c2")  # 23:00; no schedule = day off, bedtime 23:30
        res = self.run_ledger(date(2026, 11, 15))
        self.assertGreater(self.match_lp(res, long_ids[0])[0], 0)
        self.assertEqual(self.match_lp(res, after_limit)[3], "focus_limit")
        self.assertEqual(self.match_lp(res, night)[3], "sleep_window")

    def test_later_setting_change_never_rewrites_past_lp(self):
        """Changing bedtime today must not give LP to an old sleep-window match."""
        self.champion("c2")
        night = self.match(date(2026, 11, 12), 23, cid="c2")  # 23:00; regular bedtime 23:30 by default
        later = datetime(2026, 11, 14, 12, 0, tzinfo=timezone.utc).isoformat()
        self.conn.execute("INSERT INTO settings_history (key, value, effective_at) VALUES ('regular_bedtime', '01:30', ?)",
                          (later,))
        res = self.run_ledger(date(2026, 11, 15))
        self.assertEqual(self.match_lp(res, night)[0], 0)
        self.assertEqual(self.match_lp(res, night)[3], "sleep_window")
        # A match after the change uses the new bedtime.
        after = self.match(date(2026, 11, 14), 23, cid="c2")
        res = self.run_ledger(date(2026, 11, 15))
        self.assertGreater(self.match_lp(res, after)[0], 0)

    def test_node_bonus_is_not_a_match(self):
        self.conn.execute("""INSERT INTO tree_nodes (id, champion_id, branch_name, title, state, created_at, done_at)
                             VALUES ('n1', 'c1', 'Theory', 'Backprop', 'done', ?, '2026-11-10T20:00:00+00:00')""",
                          (self.created,))
        res = self.run_ledger(date(2026, 11, 15))
        node_rows = self.rows(res, "node")
        self.assertEqual(len(node_rows), 1)
        self.assertEqual(node_rows[0][3], load_rules()["rank"]["node_bonus_lp"]["medium"])   # no size: Medium
        self.assertEqual(node_rows[0][8], load_rules()["scoring"]["node_completed_bonus_lp"])
        self.assertEqual(len(res.match_updates), 0)
        week = res.weeks[("c1", date(2026, 11, 9))]
        self.assertEqual(week.wins, 0)  # a node is not a win

    def test_balanced_week_bonus_when_week_closes(self):
        rules = load_rules()
        mon = date(2026, 11, 9)
        for d in range(3):
            self.match(mon + timedelta(days=d), 9)
        for d in range(3):
            self.care(mon + timedelta(days=d), 18)       # 3 x 20 CP
        open_week = self.run_ledger(mon + timedelta(days=6))
        self.assertEqual(self.rows(open_week, "balanced_week"), [])  # not before the week ends
        closed = self.run_ledger(mon + timedelta(days=7))
        bonus = self.rows(closed, "balanced_week")
        self.assertEqual(len(bonus), 1)
        self.assertEqual(bonus[0][3], rules["rank"]["balanced_week_bonus_lp"])
        self.assertEqual(bonus[0][8], rules["scoring"]["balanced_week_bonus_lp"])   # reward points stay
        self.assertEqual(bonus[0][4], (mon + timedelta(days=6)).isoformat())

    def test_daily_cp_cap(self):
        day = date(2026, 11, 10)
        for h in range(8, 12):
            self.care(day, h)                             # 4 x 20 = 80 > 60
        res = self.run_ledger(date(2026, 11, 15))
        self.assertEqual(sum(u[0] for u in res.care_updates), load_rules()["limits"]["max_daily_cp"])

    def test_season_carry_and_placements(self):
        """At the season change: carry-over by activity, then 2x LP for the first 5 wins."""
        rules = load_rules()
        mon = date(2026, 11, 2)                           # Season 3 2026
        for w in range(8):
            for d in range(3):
                self.match(mon + timedelta(days=7 * w + d), 9, outcome="shipped")
        jan = date(2027, 1, 4)                            # Season 1 2027
        first = self.match(jan, 9)
        res = self.run_ledger(date(2027, 1, 10))
        carry = self.rows(res, "season_carry")
        self.assertEqual(len(carry), 1)
        self.assertEqual(carry[0][5], "2027-S1")
        from core.scoring import session_lp, tier_table
        gold = next(t for t in tier_table("standard") if t["name"] == "Gold")["start_lp"]
        self.assertLessEqual(carry[0][3], gold)   # the yearly cap: the preset's Gold IV line
        lp_first = self.match_lp(res, first)
        base = session_lp(25, "progress", False) + rules["rank"]["first_win_of_day_bonus_lp"]
        self.assertEqual(lp_first[0], int(base * rules["scoring"]["placements_multiplier"]))
        old = rules["scoring"]["outcome_lp"]["progress"] + rules["scoring"]["first_win_of_day_bonus_lp"]
        reward = sum(r[8] for r in res.rows if r[6] == first and r[2] == "match")
        self.assertEqual(reward, int(old * rules["scoring"]["placements_multiplier"]))  # rewards: today's values
        self.assertIn("placement", json.loads(lp_first[2]))
        self.assertEqual(res.season_results[("c1", "2027-S1")]["placements_left"], 4)


class TestPaceAndCapture(unittest.TestCase):
    def test_pace_counts_only_matches_since_the_deadline(self):
        d = tempfile.mkdtemp()
        events, db = str(Path(d) / "ev"), str(Path(d) / "x.db")
        try:
            def add(t, data, ts=None):
                append_event(create_event(t, data, timestamp=ts), events_dir=events)
            add("champion_created", {"id": "c1", "name": "DL", "weekly_goal": 3}, "2026-01-01T16:00:00+00:00")
            for i in range(5):  # old wins, before the deadline existed
                add("match_finished", {"id": f"old{i}", "champion_id": "c1", "start_time": f"2026-01-0{i + 2}T16:00:00+00:00",
                                       "end_time": f"2026-01-0{i + 2}T16:25:00+00:00", "duration_minutes": 25,
                                       "outcome": "progress"})
            add("deadline_created", {"id": "dl", "champion_id": "c1", "title": "A3",
                                     "due_date": (now_utc().date() + timedelta(days=20)).isoformat(), "estimate_matches": 6})
            rebuild_database(events_dir=events, db_path=db)
            dl = get_deadlines_summary(db_path=db)[0]
            self.assertEqual(dl["matches_done"], 0)
            self.assertEqual(dl["pace"]["matches_needed"], 6)
        finally:
            shutil.rmtree(d, ignore_errors=True)

    def test_pace_status(self):
        today = date(2026, 11, 20)
        self.assertEqual(calculate_deadline_pace("2026-11-27", 6, 0, today=today)["status"], "On pace")
        self.assertEqual(calculate_deadline_pace("2026-11-27", 6, 5, today=today)["status"], "Ahead")
        self.assertEqual(calculate_deadline_pace("2026-11-27", 6, 0, today=today, created_day=date(2026, 11, 13))["status"],
                         "Behind")

    def test_quick_capture_dates_and_default(self):
        champs = [{"id": "vitality", "name": "Vitality", "is_vitality": True},
                  {"id": "c_dl", "name": "Deep Learning"}, {"id": "c_read", "name": "Reading"}]
        today = date(2026, 11, 19)  # a Thursday
        p = parse_quick_capture("read ch 4 #DL tomorrow", champs, today=today)
        self.assertEqual((p["title"], p["champion_id"], p["due_date"]), ("read ch 4", "c_dl", "2026-11-20"))
        self.assertEqual(parse_quick_capture("plan week friday", champs, today=today)["due_date"], "2026-11-20")
        self.assertEqual(parse_quick_capture("submit A3 dec 5 #dl", champs, today=today)["due_date"], "2026-12-05")
        self.assertEqual(parse_quick_capture("x in 3 days", champs, today=today)["due_date"], "2026-11-22")
        untagged = parse_quick_capture("buy notebook", champs, today=today)
        self.assertEqual(untagged["champion_id"], "c_dl")          # never Vitality by default
        self.assertIsNone(untagged["due_date"])
        sized = parse_quick_capture("write report ~l !main #reading", champs, today=today)
        self.assertEqual((sized["size"], sized["is_main_quest"], sized["champion_id"]), ("large", True, "c_read"))

    def test_checkup_reviews_the_right_week(self):
        self.assertEqual(review_week_for(date(2026, 11, 22)), date(2026, 11, 16))  # Sunday: this week
        self.assertEqual(review_week_for(date(2026, 11, 23)), date(2026, 11, 16))  # Monday: last week


if __name__ == "__main__":
    unittest.main()


class TestDeadlineMatchCounting(unittest.TestCase):
    """A free win counts once: toward the most urgent open deadline added before it."""

    def setUp(self):
        self.dir = tempfile.mkdtemp()
        self.events = str(Path(self.dir) / "events")
        Path(self.events).mkdir()
        self.db = str(Path(self.dir) / "d.db")

    def tearDown(self):
        shutil.rmtree(self.dir, ignore_errors=True)

    def add(self, kind, data, at):
        append_event(create_event(kind, data, timestamp=at.isoformat()), events_dir=self.events)

    def win(self, mid, at, deadline_id=None):
        self.add("match_finished", {"id": mid, "champion_id": "c1", "start_time": at.isoformat(),
                                    "end_time": (at + timedelta(minutes=25)).isoformat(), "duration_minutes": 25,
                                    "outcome": "progress", "deadline_id": deadline_id}, at + timedelta(minutes=25))

    def test_free_wins_count_once_and_only_after_creation(self):
        today = to_logical_day(now_utc())
        day = datetime(today.year, today.month, today.day, 5, 0, tzinfo=timezone.utc) - timedelta(days=2)
        self.add("champion_created", {"id": "c1", "name": "DL", "weekly_goal": 4}, day - timedelta(days=5))
        self.win("m_before", day + timedelta(hours=1))                         # before both deadlines
        self.add("deadline_created", {"id": "dA", "champion_id": "c1", "title": "A", "estimate_matches": 6,
                                      "due_date": (today + timedelta(days=10)).isoformat()}, day + timedelta(hours=3))
        self.add("deadline_created", {"id": "dB", "champion_id": "c1", "title": "B", "estimate_matches": 6,
                                      "due_date": (today + timedelta(days=20)).isoformat()}, day + timedelta(hours=3))
        self.win("m_free", day + timedelta(days=1))                           # free win: most urgent (A) only
        self.win("m_linked", day + timedelta(days=1, hours=2), deadline_id="dB")
        rebuild_database(events_dir=self.events, db_path=self.db)
        done = {d["id"]: d["matches_done"] for d in get_deadlines_summary(db_path=self.db)}
        self.assertEqual(done, {"dA": 1, "dB": 1})


class TestIphonePull(unittest.TestCase):
    """Section 4n.3: a new line in iphone.jsonl is read without pressing Sync."""

    def test_pull_only_when_the_phone_file_changes(self):
        import core.sync as sync
        from core.paths import data_home
        sync._last_remote_signature = None
        cloud = Path(data_home()) / "icloud" / "HabitArena" / "events"
        cloud.mkdir(parents=True, exist_ok=True)
        phone = cloud / "iphone.jsonl"
        ev = create_event("care_action_logged", {"id": "care_phone_1", "action_type": "workout_or_run"}, device="iphone")
        phone.write_text(json.dumps(ev) + "\n", encoding="utf-8")
        first = sync.pull_if_changed()
        self.assertIsNotNone(first)
        self.assertIn("iphone.jsonl", first["synced_files"])
        self.assertIsNone(sync.pull_if_changed())          # nothing changed: no work
        conn = init_db()
        row = conn.execute("SELECT id FROM care_actions WHERE id = 'care_phone_1'").fetchone()
        conn.close()
        self.assertIsNotNone(row)
