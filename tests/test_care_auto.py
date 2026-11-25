"""
Care that counts by itself (November 25, 2026; rules.json care_manual and care_auto).

- A planned rest day: a day marked as rest on or before the day, with no match that day, gets one
  planned_rest_day care action at the day's start (04:00 local). A match that day ends it. A day
  that already has one (the old button, the overload card) gets no second. Before
  care_auto.planned_rest_day_from the old rule stands: only a tap counted.
- The care-log command takes only the care actions you log by hand, and the recall break that the
  break screen's Done sends (source "break").
Swift does the same: apple/tools/cases/care-auto is this log as a parity case.
"""
import _sandbox  # noqa: F401

import json
import os
import shutil
import subprocess
import sys
import tempfile
import unittest
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
sys.path.insert(0, str(ROOT))

from core.vitality import CareRefused, manual_care_type  # noqa: E402

TZ = "America/Los_Angeles"
NOW = "2026-11-30T20:00:00Z"          # Monday, 12:00 in California
CASE = ROOT / "apple" / "tools" / "cases" / "care-auto"
n = [0]


def ev(kind, ts, data):
    n[0] += 1
    return {"event_id": f"care-auto-{n[0]:03}", "device": "mac", "event_type": kind, "timestamp": ts, "data": data}


def rest(day, marked_at):
    return ev("busy_day_marked", marked_at, {"date": day, "reason": "rest"})


def match(mid, start, minutes=30):
    from datetime import datetime, timedelta
    s = datetime.fromisoformat(start.replace("Z", "+00:00"))
    e = s + timedelta(minutes=minutes)
    return ev("match_finished", e.isoformat(), {"id": mid, "champion_id": "c1", "start_time": s.isoformat(),
                                                "end_time": e.isoformat(), "duration_minutes": minutes,
                                                "planned_minutes": minutes, "outcome": "progress"})


def the_log():
    n[0] = 0
    return [
        ev("champion_created", "2026-11-01T17:00:00+00:00", {"id": "c1", "name": "Reading", "role": "Personal",
                                                             "weekly_goal": 3, "default_duration": 25}),
        # Before the rule's first day: no CP without a tap (the old rule).
        rest("2026-11-21", "2026-11-20T18:00:00+00:00"),
        # Planned two days ahead, no match: +10 at 04:00 on the day.
        rest("2026-11-26", "2026-11-24T18:00:00+00:00"),
        # Planned, but a match that day ends the rest day.
        rest("2026-11-27", "2026-11-25T18:00:00+00:00"),
        match("m1", "2026-11-27T18:00:00+00:00"),
        # Marked after the day: not planned.
        rest("2026-11-28", "2026-11-29T18:00:00+00:00"),
        # Planned, and the old button was tapped that day: one award, not two.
        rest("2026-11-29", "2026-11-26T18:00:00+00:00"),
        ev("care_action_logged", "2026-11-29T20:00:00+00:00", {"id": "care_tap", "action_type": "planned_rest_day"}),
        # A busy day that is not a rest day.
        ev("busy_day_marked", "2026-11-25T19:00:00+00:00", {"date": "2026-11-25", "reason": "busy"}),
        # Today, planned this morning (07:00 in California): counts.
        rest("2026-11-30", "2026-11-30T15:00:00+00:00"),
        # Ahead: nothing yet.
        rest("2026-12-03", "2026-11-30T15:30:00+00:00"),
    ]


def python_one(events, now=NOW):
    """The Python engine on a copy of the log (apple/tools/parity.py python_one, in a child)."""
    d = Path(tempfile.mkdtemp(prefix="ha-care-auto-"))
    try:
        (d / "mac.jsonl").write_text("".join(json.dumps(e) + "\n" for e in events), encoding="utf-8")
        code = ("import sys, json; sys.path.insert(0, %r); sys.path.insert(0, %r);"
                "import parity; print(json.dumps(parity.python_one(%r, %r, %r), default=str))"
                % (str(ROOT), str(ROOT / "apple" / "tools"), str(d), now, TZ))
        env = {k: v for k, v in os.environ.items() if not k.startswith("HABIT_ARENA_")}
        out = subprocess.run([sys.executable, "-c", code], capture_output=True, text=True, timeout=300, env=env)
        if out.returncode != 0:
            raise AssertionError(out.stderr[-3000:])
        return json.loads(out.stdout.strip().splitlines()[-1])
    finally:
        shutil.rmtree(d, ignore_errors=True)


class TestPlannedRestDayCounts(unittest.TestCase):
    @classmethod
    def setUpClass(cls):
        cls.log = the_log()
        cls.out = python_one(cls.log)

    def care(self):
        return {c["id"]: c for c in self.out["tables"]["care_actions"]}

    def test_only_planned_rest_days_without_a_match_count(self):
        auto = sorted(i for i in self.care() if i.startswith("care_rest_auto_"))
        self.assertEqual(auto, ["care_rest_auto_2026-11-26", "care_rest_auto_2026-11-30"])

    def test_it_counts_at_the_days_start(self):
        c = self.care()["care_rest_auto_2026-11-26"]
        self.assertEqual(c["action_type"], "planned_rest_day")
        self.assertEqual(c["created_at"], "2026-11-26T12:00:00+00:00")   # 04:00 in California
        self.assertEqual((c["base_cp"], c["cp_earned"], c["device"]), (10, 10, "auto"))

    def test_the_old_tap_is_not_doubled(self):
        days = [c for c in self.care().values() if c["action_type"] == "planned_rest_day"]
        on_29 = [c for c in days if c["created_at"].startswith("2026-11-29")]
        self.assertEqual([c["id"] for c in on_29], ["care_tap"])

    def test_vitality_gets_the_cp(self):
        rows = [r for r in self.out["tables"]["lp_ledger"] if r["champion_id"] == "vitality" and r["source"] == "care"]
        by_ref = {r["ref_id"]: r["points"] for r in rows}
        self.assertEqual(by_ref.get("care_rest_auto_2026-11-26"), 10)
        self.assertEqual(by_ref.get("care_rest_auto_2026-11-30"), 10)

    def test_today_says_it_counted(self):
        s = self.out["state"]["schedule"]
        self.assertTrue(s["today_rest"])
        self.assertEqual(s["today_rest_cp"], 10)

    def test_a_match_today_ends_the_rest_day(self):
        out = python_one(self.log + [ev("match_started", "2026-11-30T19:00:00+00:00",
                                        {"id": "m2", "champion_id": "c1", "start_time": "2026-11-30T19:00:00+00:00",
                                         "planned_duration_minutes": 25, "energy": "medium"})])
        ids = {c["id"] for c in out["tables"]["care_actions"]}
        self.assertNotIn("care_rest_auto_2026-11-30", ids)
        self.assertIn("care_rest_auto_2026-11-26", ids)
        self.assertEqual(out["state"]["schedule"]["today_rest_cp"], 0)

    def test_the_parity_case_is_this_log(self):
        if os.environ.get("CARE_AUTO_WRITE_CASE"):
            (CASE / "events").mkdir(parents=True, exist_ok=True)
            (CASE / "events" / "mac.jsonl").write_text("".join(json.dumps(e) + "\n" for e in self.log), encoding="utf-8")
            (CASE / "case.json").write_text(json.dumps({"name": "care-auto", "now": NOW, "tz": TZ,
                                                        "about": "Planned rest days that count by themselves (tests/test_care_auto.py)."},
                                                       indent=2) + "\n", encoding="utf-8")
        got = [json.loads(x) for x in (CASE / "events" / "mac.jsonl").read_text(encoding="utf-8").splitlines()]
        self.assertEqual(got, self.log)


class TestManualCare(unittest.TestCase):
    def test_the_hand_logged_ones_pass(self):
        for k in ("workout_or_run", "meal_outside_people", "sleep_in_window", "run", "walk", "sleep"):
            self.assertTrue(manual_care_type(k))

    def test_the_break_screen_logs_a_recall_break(self):
        self.assertEqual(manual_care_type("recall_break_finished", "break"), "recall_break_finished")

    def test_the_rest_count_by_themselves(self):
        for k, code in (("recall_break_finished", "care_automatic"), ("water", "care_automatic"),
                        ("planned_rest_day", "care_automatic"), ("rest", "care_automatic"),
                        ("shutdown_note", "care_automatic"), ("weekly_checkup", "care_automatic"),
                        ("swim", "care_unknown"), (["a"], "care_unknown"), (None, "care_unknown")):
            with self.assertRaises(CareRefused) as e:
                manual_care_type(k)
            self.assertEqual(e.exception.code, code, k)


if __name__ == "__main__":
    unittest.main()
