"""
The Scriptable phone scripts (phone/scriptable), run in Node with fake Scriptable APIs
(harness.js), on a copy of the demo case. Every line they write is then read by the Python
engine; the same lines are a parity case for Swift (apple/tools/cases/phone-scriptable).

    python3 -m unittest phone.tests.test_phone           (from the repo root; needs node)
    PHONE_WRITE_CASE=1 python3 -m unittest phone.tests.test_phone   (also rewrites the parity case)
"""
import json
import os
import shutil
import subprocess
import sys
import tempfile
import unittest
from datetime import datetime, timedelta, timezone
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]
PHONE = ROOT / "phone"
DEMO = ROOT / "contract" / "cases" / "demo-three-months"
TZ = "America/Los_Angeles"
T0 = datetime(2026, 11, 21, 17, 0, tzinfo=timezone.utc)   # after the demo's own "now"
MAC_MATCH = "m_macmatch01"

sys.path.insert(0, str(PHONE))
import make_config  # noqa: E402


def at(minutes: float) -> str:
    return (T0 + timedelta(minutes=minutes)).isoformat().replace("+00:00", "Z")


def python_state(events_dir: Path, now: str) -> dict:
    """The Python engine on a copy of the folder, in a child process (as parity.py does)."""
    code = ("import sys, json; sys.path.insert(0, %r); sys.path.insert(0, %r);"
            "import parity; print(json.dumps(parity.python_one(%r, %r, %r), default=str))"
            % (str(ROOT), str(ROOT / "apple" / "tools"), str(events_dir), now, TZ))
    out = subprocess.run([sys.executable, "-c", code], capture_output=True, text=True, cwd=str(ROOT), timeout=300)
    if out.returncode != 0:
        raise AssertionError(out.stderr[-3000:])
    return json.loads(out.stdout.strip().splitlines()[-1])


def node() -> str:
    return shutil.which("node") or ""


@unittest.skipUnless(node(), "node is not installed")
class PhoneScripts(unittest.TestCase):
    @classmethod
    def setUpClass(cls):
        cls.tmp = Path(tempfile.mkdtemp(prefix="ha-phone-"))
        cls.folder = cls.tmp / "iCloud" / "HabitArena"
        cls.events = cls.folder / "events"
        cls.events.mkdir(parents=True)
        shutil.copy2(DEMO / "events" / "mac.jsonl", cls.events / "mac.jsonl")
        cls.docs = cls.tmp / "ScriptableDocs"
        cls.docs.mkdir()
        (cls.docs / "HA Config.json").write_text(json.dumps(make_config.make()), encoding="utf-8")
        cls.local = cls.tmp / "local"
        cls.local.mkdir()
        cls.summary = python_state(cls.events, at(0))["reads"]["summary"]
        cls.write_summary(cls.summary)
        cls.file = cls.events / "iphone.jsonl"
        champs = [c for c in cls.summary["champions"] if not c["is_vitality"] and not c["is_benched"]]
        quests = cls.summary["today_quests"]
        with_q = [c for c in champs if any(q["champion_id"] == c["id"] for q in quests)]
        without_q = [c for c in champs if not any(q["champion_id"] == c["id"] for q in quests)]
        cls.champ_q = with_q[0] if with_q else None
        cls.champ_free = without_q[0] if without_q else champs[0]
        cls.free_has_quests = not without_q

    @classmethod
    def tearDownClass(cls):
        shutil.rmtree(cls.tmp, ignore_errors=True)

    @classmethod
    def write_summary(cls, s):
        (cls.folder / "summary.json").write_text(json.dumps(s, indent=2), encoding="utf-8")

    def run_phone(self, minutes, input=None, answers=(), bookmark=True, **extra):
        step = {"now": at(minutes), "scripts": str(PHONE / "scriptable"), "local": str(self.local),
                "cloudDocs": str(self.docs), "bookmarks": {"HabitArena": str(self.folder)} if bookmark else {},
                "answers": list(answers), "input": input}
        step.update(extra)
        p = self.tmp / "step.json"
        p.write_text(json.dumps(step), encoding="utf-8")
        out = subprocess.run([node(), str(PHONE / "tests" / "harness.js"), str(p)], capture_output=True, text=True, timeout=60,
                             env={**os.environ, "TZ": TZ})   # the phone's own time zone
        self.assertEqual(out.returncode, 0, out.stderr)
        res = json.loads(out.stdout)
        self.assertIsNone(res["error"], res["error"])
        return res

    def lines(self):
        if not self.file.exists():
            return []
        out = []
        for x in self.file.read_text(encoding="utf-8").splitlines():
            try:
                out.append(json.loads(x))
            except ValueError:
                pass   # the cut-off line from step 2
        return out

    def phone_state(self):
        return json.loads((self.local / "habit-arena-phone.json").read_text(encoding="utf-8"))

    def start_answers(self, champ):
        """Length: normal; quest: none (asked only when the Champion has quests today)."""
        has = any(q["champion_id"] == champ["id"] for q in self.summary["today_quests"])
        return [0, 0] if has else [0]

    # The steps run in order on one phone, like a day of use.
    def test_a_day_on_the_phone(self):
        # 1. No bookmark yet: the care log waits on the phone; nothing is written.
        r = self.run_phone(0, "care workout_or_run", bookmark=False)
        self.assertEqual(len(self.phone_state()["outbox"]), 1)
        self.assertFalse(self.file.exists())
        self.assertIn("waiting", json.dumps(r["log"]).lower() + str(r["output"]).lower())

        # 2. An older iphone.jsonl (the iPhone app's) ends with a cut-off line: both stay, the care
        #    line lands on a fresh line.
        old = ('{"event_id": "old-1", "device": "iphone", "event_type": "care_action_logged", '
               '"timestamp": "2026-11-21T08:00:00+00:00", "data": {"id": "care_old1", "action_type": "sleep_in_window"}}\n'
               '{"event_id": "cut-off", "device": "iph')
        self.file.write_text(old, encoding="utf-8")
        self.run_phone(1, "status")
        text = self.file.read_text(encoding="utf-8")
        self.assertTrue(text.startswith(old + "\n"), "the old lines are kept as they were")
        self.assertEqual(self.phone_state()["outbox"], [])
        self.assertEqual([e["event_type"] for e in self.lines()], ["care_action_logged", "care_action_logged"])

        # 3. A match with a quest: start, pause 10 minutes, resume, finish Shipped with the quest done.
        champ = self.champ_q or self.champ_free
        answers = [0, 1] if self.champ_q else self.start_answers(champ)
        r = self.run_phone(2, "start " + champ["name"], answers)
        st = self.phone_state()["active"]
        self.assertEqual(st["champion_id"], champ["id"])
        planned = st["planned_minutes"]
        self.assertEqual(planned, champ.get("default_duration") or 25)
        sched = [n for n in r["notifications"] if n["op"] == "schedule"]
        self.assertEqual(sched[-1]["at"], at(2 + planned).replace("Z", ".000Z"))
        self.assertEqual(sched[-1]["url"], "scriptable:///run/Habit%20Arena")
        self.run_phone(7, "pause")
        self.assertIsNotNone(self.phone_state()["active"]["paused_at"])
        w = self.run_phone(9, widget={"family": "small"})
        self.assertIn("Paused", json.dumps(w["widget"]))
        self.run_phone(17, "resume")
        self.assertEqual(self.phone_state()["active"]["paused_seconds"], 600)
        r = self.run_phone(47, "finish shipped", [0])
        fin = [e for e in self.lines() if e["event_type"] == "match_finished"][-1]
        self.assertEqual(fin["data"]["duration_minutes"], min(planned, 35))
        self.assertEqual(fin["data"]["paused_minutes"], 10)
        self.assertEqual(fin["data"]["outcome"], "shipped")
        if self.champ_q:
            self.assertEqual(self.lines()[-1]["event_type"], "task_completed")
            self.quest_done_by_match = fin["data"]["task_id"]
        self.assertIsNone(self.phone_state()["active"])
        types = [e["event_type"] for e in self.lines()]
        for t in ("match_started", "match_paused", "match_resumed", "match_finished"):
            self.assertIn(t, types)

        # 4. Under 10 minutes: Cancel ends it without logging (match_canceled).
        self.run_phone(60, "start " + self.champ_free["name"], self.start_answers(self.champ_free))
        r = self.run_phone(63, "cancel", [0])
        self.assertEqual(self.lines()[-1]["event_type"], "match_canceled")
        self.assertIsNone(self.phone_state()["active"])

        # 5. Finish under 10 minutes asks first; "keep playing" keeps it running.
        self.run_phone(64, "start " + self.champ_free["name"], self.start_answers(self.champ_free))
        self.run_phone(66, "finish progress", [1])
        self.assertIsNotNone(self.phone_state()["active"])
        # ... and the menu finishes it later: Finish, Progress, a note.
        self.run_phone(90, None, [0, 1, {"index": 0, "text": "Chapter 2"}, 0])
        fin = [e for e in self.lines() if e["event_type"] == "match_finished"][-1]
        self.assertEqual(fin["data"]["outcome"], "progress")
        self.assertEqual(fin["data"]["note"], "Chapter 2")
        self.assertNotIn("paused_minutes", fin["data"])

        # 5b. The evening mood, on the engine's day (it starts at 04:00 local).
        self.run_phone(91.2, "mood 4")
        m = self.lines()[-1]
        self.assertEqual((m["event_type"], m["data"]), ("mood_logged", {"date": "2026-11-21", "value": 4}))
        self.run_phone(91.3, "mood", [1])                    # the faces from great: 4 (Good)
        self.assertEqual(self.lines()[-1]["data"]["value"], 4)
        n = len(self.lines())
        self.run_phone(91.4, "mood 9")
        self.assertEqual(len(self.lines()), n, "no line for a face that is not 1 to 5")

        # 6. Quick capture and Quest done.
        self.run_phone(90.5, "care walk")
        self.assertEqual(self.lines()[-1]["data"]["action_type"], "meal_outside_people", "an alias from rules.json")
        walk = self.lines()[-1]["event_id"]
        r = self.run_phone(90.7, "undo", [0])
        self.assertEqual((self.lines()[-1]["event_type"], self.lines()[-1]["data"]), ("action_undone", {"action_id": walk}))
        r = self.run_phone(90.8, "undo")                      # the action before it is next
        self.assertIn("Mood: Good", json.dumps(r["log"]))
        self.run_phone(91, "capture Call the bank tomorrow")
        cap = self.lines()[-1]
        self.assertEqual((cap["event_type"], cap["data"]["capture_text"]), ("task_created", "Call the bank tomorrow"))
        open_quests = [q for q in self.summary["today_quests"] if q["id"] != getattr(self, "quest_done_by_match", None)]
        if open_quests:
            self.run_phone(92, "quest", [0])
            self.assertEqual(self.lines()[-1]["event_type"], "task_completed")

        # 7. A match the Mac started: the phone shows it and finishes it by its id.
        mac = {"event_id": "mac-start-1", "device": "mac", "event_type": "match_started", "timestamp": at(100).replace("Z", "+00:00"),
               "data": {"id": MAC_MATCH, "champion_id": self.champ_free["id"], "task_id": None, "deadline_id": None,
                        "start_time": at(100).replace("Z", "+00:00"), "planned_duration_minutes": 30, "is_warmup": False, "energy": "medium"}}
        with open(self.events / "mac.jsonl", "a", encoding="utf-8") as f:
            f.write(json.dumps(mac) + "\n")
        s = dict(self.summary)
        s["active_match"] = {"id": MAC_MATCH, "champion_id": self.champ_free["id"], "champion_name": self.champ_free["name"],
                             "start_time": mac["data"]["start_time"], "planned_minutes": 30, "task_id": None, "device": "mac"}
        self.write_summary(s)
        r = self.run_phone(105, "status")
        self.assertIn(self.champ_free["name"], r["output"])
        self.run_phone(140, "finish stuck")
        fin = [e for e in self.lines() if e["event_type"] == "match_finished"][-1]
        self.assertEqual((fin["data"]["id"], fin["data"]["duration_minutes"], fin["data"]["outcome"]), (MAC_MATCH, 30, "stuck"))
        r = self.run_phone(141, "status")
        self.assertNotIn(self.champ_free["name"] + ":", r["output"], "the finished Mac match is not shown again")
        self.write_summary(self.summary)

        # 7b. A phone match finished on the Mac: the phone lets it go on its next run.
        self.run_phone(142, "start " + self.champ_free["name"], self.start_answers(self.champ_free))
        mid = self.phone_state()["active"]["id"]
        st = self.phone_state()["active"]["start_time"]
        done = {"event_id": "mac-finish-1", "device": "mac", "event_type": "match_finished", "timestamp": at(146).replace("Z", "+00:00"),
                "data": {"id": mid, "champion_id": self.champ_free["id"], "start_time": st, "end_time": at(146).replace("Z", "+00:00"),
                         "duration_minutes": 4, "planned_minutes": 25, "outcome": "progress", "note": "", "blocker_note": ""}}
        with open(self.events / "mac.jsonl", "a", encoding="utf-8") as f:
            f.write(json.dumps(done) + "\n")
        r = self.run_phone(147, widget={"family": "small"})
        self.assertIsNone(self.phone_state()["active"])
        self.assertTrue(any(n["op"] == "remove" for n in r["notifications"]))

        # 8. iCloud has not brought the file down and the download fails: nothing is overwritten.
        before = self.file.read_bytes()
        self.run_phone(150, "care meal_outside_people", notDownloaded=[str(self.file)], downloadFails=True)
        self.assertEqual(self.file.read_bytes(), before)
        self.assertEqual(len(self.phone_state()["outbox"]), 1)
        self.run_phone(151, "care run", failWrite=True)         # a write that fails keeps both waiting
        self.assertEqual(self.file.read_bytes(), before)
        self.assertEqual(len(self.phone_state()["outbox"]), 2)
        # iOS lists the file only as ".iphone.jsonl.icloud" and the download fails: no new file
        # replaces it (that would lose every older phone line).
        self.run_phone(151.5, "care sleep_in_window", placeholders=[str(self.file)], downloadFails=True)
        self.assertEqual(self.file.read_bytes(), before)
        self.assertEqual(len(self.phone_state()["outbox"]), 3)
        # Only the folder's list shows it, and the list fails: it waits too.
        self.run_phone(151.7, "status", placeholders=[str(self.file)], hidePlaceholder=True, listFails=True)
        self.assertEqual(self.file.read_bytes(), before)
        self.run_phone(151.8, "status", placeholders=[str(self.file)], hidePlaceholder=True, downloadFails=True)
        self.assertEqual(self.file.read_bytes(), before)
        self.assertEqual(len(self.phone_state()["outbox"]), 3)
        # The placeholder that downloads is read and kept.
        self.run_phone(152, "status", placeholders=[str(self.file)])  # the next run sends them
        self.assertEqual(self.phone_state()["outbox"], [])
        care = [e for e in self.lines() if e["event_type"] == "care_action_logged"]
        self.assertEqual([c["data"]["action_type"] for c in care[-3:]],
                         ["meal_outside_people", "workout_or_run", "sleep_in_window"],
                         "in order; run is a word for a workout (rules.json care_aliases)")
        self.assertEqual(len({e["event_id"] for e in self.lines()}), len(self.lines()), "no event twice")

        # 8b. A recall break and a planned rest day count by themselves: the phone says so and
        #     writes nothing (the Mac's engine refuses them by hand too).
        n = len(self.lines())
        for word, says in (("water", "finish a break"), ("recall_break_finished", "finish a break"),
                           ("rest", "counts by itself"), ("swim", "Unknown care action")):
            r = self.run_phone(152.5, "care " + word)
            self.assertIn(says, json.dumps(r["log"]), word)
        r = self.run_phone(152.6, None, [1])                   # the menu (no match): Start, Log care; then Cancel
        sheet = r["log"][1]["actions"]
        self.assertEqual(len(sheet), 3, sheet)
        for label in ("Workout or run", "Meal, outside, or people", "Slept in my window"):
            self.assertTrue(any(x.startswith(label) for x in sheet), (label, sheet))
        self.assertEqual(len(self.lines()), n)
        self.assertEqual(self.phone_state()["outbox"], [])

        # 9. Siri can't show choices: "start" without a name only answers.
        n = len(self.lines())
        r = self.run_phone(160, "start", siri=True)
        self.assertIn("Open the Habit Arena script", r["output"])
        self.assertEqual(len(self.lines()), n)

        # 10. Widgets, every size, with and without a match, and the stats screen.
        for fam in ("small", "medium", "large", "accessoryRectangular", "accessoryCircular", "accessoryInline"):
            self.run_phone(161, widget={"family": fam})
        self.run_phone(170, "start " + self.champ_free["name"], self.start_answers(self.champ_free))
        for fam in ("small", "medium", "accessoryRectangular", "accessoryCircular", "accessoryInline"):
            w = self.run_phone(171, widget={"family": fam})
            self.assertTrue(any(i.get("applyTimerStyleCalled") for i in w["widget"]["items"]), fam)
        w = self.run_phone(200, widget={"family": "small"})
        self.assertIn("past the plan", json.dumps(w["widget"]))
        r = self.run_phone(172, None, [7])        # the menu with a match: Finish, Pause, End, Care, Mood, Capture, Quest, Stats
        table = [x for x in r["log"] if "table" in x][0]["table"]
        self.assertIn("Champions", json.dumps(table))
        for c in self.summary["champions"]:
            if not c["is_vitality"] and not c["is_benched"]:
                self.assertIn(c["name"], json.dumps(table))
        self.run_phone(200, "finish progress")
        # The link the Mac's Settings shows for an NFC tag or a Shortcut: it starts that Champion's match.
        self.run_phone(205, None, self.start_answers(self.champ_free), query={"action": "start", "arg": self.champ_free["name"]})
        self.assertEqual(self.phone_state()["active"]["champion_id"], self.champ_free["id"])
        self.run_phone(206, "cancel", [0])
        self.assertIsNone(self.phone_state()["active"])

        # 11. The engine reads every line the phone wrote.
        state = python_state(self.events, at(230))
        bad = [r for r in state["tables"]["processed_events"] if str(r.get("event_type", "")).startswith("error")]
        self.assertEqual(bad, [], "no line is refused")
        self.assertEqual(state["tables"]["active_matches"], [])
        ids = {m["id"]: m for m in state["tables"]["matches"]}
        self.assertEqual(ids[MAC_MATCH]["outcome"], "stuck")
        self.assertEqual(ids[MAC_MATCH]["device"], "iphone")
        phone_matches = [m for m in state["tables"]["matches"] if m["device"] == "iphone"]
        self.assertEqual(len(phone_matches), 4)
        self.assertEqual(ids[mid]["device"], "mac", "the Mac's finish stands")
        titles = {t["title"]: t for t in state["tables"]["tasks"]}
        self.assertIn("Call the bank", titles)
        self.assertEqual(titles["Call the bank"]["due_date"], "2026-11-22")
        care_ids = {c["id"] for c in state["tables"]["care_actions"]}
        undone = {e["data"]["action_id"] for e in self.lines() if e["event_type"] == "action_undone"}
        for e in self.lines():
            if e["event_type"] == "care_action_logged":
                if e["event_id"] in undone:
                    self.assertNotIn(e["data"]["id"], care_ids, "Undo on the phone removes it")
                else:
                    self.assertIn(e["data"]["id"], care_ids)

        if os.environ.get("PHONE_WRITE_CASE"):
            case = ROOT / "apple" / "tools" / "cases" / "phone-scriptable"
            (case / "events").mkdir(parents=True, exist_ok=True)
            for f in ("mac.jsonl", "iphone.jsonl"):
                shutil.copy2(self.events / f, case / "events" / f)
            (case / "case.json").write_text(json.dumps({
                "name": "phone-scriptable", "now": at(230), "tz": TZ,
                "about": "The demo log plus a day of lines from the Scriptable phone scripts (phone/tests/test_phone.py)."},
                indent=2) + "\n", encoding="utf-8")


if __name__ == "__main__":
    unittest.main()
