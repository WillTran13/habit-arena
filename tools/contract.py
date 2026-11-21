#!/usr/bin/env python3
"""
Engine contract cases (Revision 6). See contract/README.md.

  python3 tools/contract.py check     every case still gives its expected numbers
  python3 tools/contract.py update    write expected.json again (only after a rule change you meant)
  python3 tools/contract.py build     write the hand-made cases' events again (rarely needed)

The demo case uses a copy of a real-looking three-month log; the other cases are
small, hand-made logs that each pin one area: guards and bonuses, two devices,
the season change, rewards with Undo, and busy days with streaks.
"""
import json
import sys
from datetime import datetime, timedelta, timezone
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
sys.path.insert(0, str(ROOT))

from core.contract import CASES_DIR, cases, check, snapshot  # noqa: E402


class Log:
    """Writes events with fixed ids and times, one file per device."""

    def __init__(self, name, now, tz, about):
        self.dir = CASES_DIR / name
        self.meta = {"name": name, "about": about, "now": now, "tz": tz}
        self.files = {}
        self.n = 0

    def ev(self, when, etype, data, device="mac", action=None):
        self.n += 1
        e = {"event_id": f"{self.meta['name']}-{self.n:04d}",
             "device": device, "event_type": etype, "timestamp": when.isoformat(), "data": data}
        if action:
            e["action_id"] = action
        self.files.setdefault(device, []).append(e)
        return e

    def match(self, cid, start, minutes, outcome="progress", mid=None, device="mac"):
        mid = mid or f"m{self.n + 1}"
        end = start + timedelta(minutes=minutes)
        return self.ev(end, "match_finished", {"id": mid, "champion_id": cid, "start_time": start.isoformat(),
                                               "end_time": end.isoformat(), "duration_minutes": minutes,
                                               "planned_minutes": minutes, "outcome": outcome}, device=device)

    def write(self):
        (self.dir / "events").mkdir(parents=True, exist_ok=True)
        for old in (self.dir / "events").glob("*.jsonl"):
            old.unlink()
        for device, evs in self.files.items():
            (self.dir / "events" / f"{device}.jsonl").write_text("".join(json.dumps(e) + "\n" for e in evs))
        (self.dir / "case.json").write_text(json.dumps(self.meta, indent=2) + "\n")


def utc(s):
    return datetime.fromisoformat(s).replace(tzinfo=timezone.utc)


def champion(log, when, cid, name, goal=3):
    log.ev(when, "champion_created", {"id": cid, "name": name, "role": "School", "weekly_goal": goal,
                                      "color": "#3987E5", "icon": "book", "default_duration": 25})


def build():
    # Times are UTC. Los Angeles is UTC-8 in November to March.
    g = Log("guards-and-bonuses", "2026-11-18T23:00:00Z", "America/Los_Angeles",
            "First win of the day, outcomes, the daily cap of 3 LP wins, the bedtime guard, a short match, care points.")
    champion(g, utc("2026-11-16T15:00:00"), "c1", "Deep Learning")
    for hour, outcome in ((17, "shipped"), (18, "progress"), (19, "stuck"), (20, "progress")):   # 09:00 to 12:00 local
        g.match("c1", utc(f"2026-11-16T{hour}:00:00"), 25, outcome)
    g.match("c1", utc("2026-11-18T07:10:00"), 25)            # 23:10 local on Tuesday: inside the bedtime window
    g.match("c1", utc("2026-11-18T17:00:00"), 50, "shipped")  # Wednesday morning, long match
    g.match("c1", utc("2026-11-18T18:30:00"), 8)              # too short to be a win
    g.ev(utc("2026-11-17T02:00:00"), "care_action_logged", {"id": "care1", "action_type": "workout_or_run"})
    g.ev(utc("2026-11-17T03:00:00"), "care_action_logged", {"id": "care2", "action_type": "meal_outside_people"})
    g.write()

    d = Log("two-devices", "2026-11-19T22:00:00Z", "America/Los_Angeles",
            "Events from the Mac and the iPhone, in two files, are merged by time.")
    champion(d, utc("2026-11-16T15:00:00"), "c1", "Reading", goal=2)
    d.match("c1", utc("2026-11-16T17:00:00"), 25)
    d.match("c1", utc("2026-11-17T17:00:00"), 30, "shipped", device="iphone")
    d.ev(utc("2026-11-17T04:00:00"), "care_action_logged", {"id": "ip-care1", "action_type": "workout_or_run"}, device="iphone")
    d.match("c1", utc("2026-11-19T17:00:00"), 25)
    d.write()

    s = Log("season-boundary", "2027-01-06T20:00:00Z", "America/Los_Angeles",
            "LP earned in the last season carries over in part; placements start the new season.")
    champion(s, utc("2026-12-01T16:00:00"), "c1", "Writing", goal=2)
    day = utc("2026-12-01T17:00:00")
    for i in range(24):                                        # December: about two matches a day for 12 days
        s.match("c1", day + timedelta(days=i // 2, hours=(i % 2) * 2), 25, "shipped" if i % 3 == 0 else "progress")
    for i in range(4):                                         # January: the new season
        s.match("c1", utc("2027-01-04T17:00:00") + timedelta(days=i // 2, hours=(i % 2) * 2), 25)
    s.write()

    r = Log("rewards-and-undo", "2026-11-20T22:00:00Z", "America/Los_Angeles",
            "Embers from LP and CP, a claimed wish, an undone claim, a removed wish, and world project funding.")
    champion(r, utc("2026-11-16T15:00:00"), "c1", "Running")
    for i in range(3):
        r.match("c1", utc("2026-11-16T17:00:00") + timedelta(days=i), 25, "shipped")
    r.ev(utc("2026-11-17T03:00:00"), "care_action_logged", {"id": "care1", "action_type": "workout_or_run"})
    r.ev(utc("2026-11-18T03:00:00"), "wish_added", {"id": "w1", "name": "Coffee", "price": 30, "note": ""})
    r.ev(utc("2026-11-18T03:01:00"), "wish_added", {"id": "w2", "name": "Headlamp", "price": 60, "note": ""})
    r.ev(utc("2026-11-18T03:02:00"), "wish_added", {"id": "w3", "name": "Old idea", "price": 10, "note": ""})
    r.ev(utc("2026-11-19T03:00:00"), "action_logged", {"id": "act-claim1", "kind": "wish_claimed", "vars": {}, "at": "2026-11-19T03:00:00+00:00"})
    r.ev(utc("2026-11-19T03:00:00"), "wish_claimed", {"id": "w1", "price": 30}, action="act-claim1")
    r.ev(utc("2026-11-19T04:00:00"), "action_logged", {"id": "act-claim2", "kind": "wish_claimed", "vars": {}, "at": "2026-11-19T04:00:00+00:00"})
    r.ev(utc("2026-11-19T04:00:00"), "wish_claimed", {"id": "w2", "price": 60}, action="act-claim2")
    r.ev(utc("2026-11-19T04:05:00"), "action_undone", {"action_id": "act-claim2"})
    r.ev(utc("2026-11-19T05:00:00"), "wish_removed", {"id": "w3"})
    r.ev(utc("2026-11-20T03:00:00"), "project_funded", {"id": "f1", "project_id": "ossuar-lamps", "amount": 25})
    r.write()

    b = Log("busy-days-and-streaks", "2026-11-25T22:00:00Z", "America/Los_Angeles",
            "Weekly goals over four weeks, busy days that shrink a goal, a missed week, and the weekly streak.")
    champion(b, utc("2026-10-26T15:00:00"), "c1", "Product Sense", goal=3)
    for week in range(4):                                      # weeks of Oct 26, Nov 2, Nov 9, Nov 16
        monday = utc("2026-10-26T17:00:00") + timedelta(weeks=week)
        wins = {0: 3, 1: 3, 2: 1, 3: 2}[week]                  # week 3 is missed; week 4 has busy days
        for i in range(wins):
            b.match("c1", monday + timedelta(days=i), 25)
    for day in ("2026-11-19", "2026-11-20", "2026-11-21"):     # three busy days in the week of Nov 16
        b.ev(utc("2026-11-18T18:00:00"), "busy_day_marked", {"date": day, "reason": "Long shift"})
    b.match("c1", utc("2026-11-23T17:00:00"), 25)              # this week has one win so far
    b.write()


def demo_case():
    src = ROOT.parent / "work" / "demo-v1" / "events" / "mac.jsonl"
    log = CASES_DIR / "demo-three-months"
    if (log / "events" / "mac.jsonl").exists() or not src.exists():
        return
    (log / "events").mkdir(parents=True, exist_ok=True)
    (log / "events" / "mac.jsonl").write_text(src.read_text())
    (log / "case.json").write_text(json.dumps({"name": "demo-three-months", "now": "2026-11-20T23:00:00Z",
                                               "tz": "America/Los_Angeles",
                                               "about": "Three months of made-up use: four Champions, care, quests, a skill tree, deadlines, busy days, Undo and Redo."},
                                              indent=2) + "\n")


def update():
    for case in cases():
        (case / "expected.json").write_text(json.dumps(snapshot(case), indent=2, ensure_ascii=False) + "\n")
        print("wrote", case.name)


if __name__ == "__main__":
    cmd = sys.argv[1] if len(sys.argv) > 1 else "check"
    if cmd == "build":
        build()
        demo_case()
        print("built", ", ".join(c.name for c in cases()))
    elif cmd == "update":
        update()
    else:
        problems = check()
        for name, why in problems.items():
            print(f"{name}: {why}")
        print("OK: every case matches." if not problems else f"{len(problems)} case(s) differ.")
        sys.exit(1 if problems else 0)
