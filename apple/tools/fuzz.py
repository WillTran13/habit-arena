#!/usr/bin/env python3
"""
Random command scripts for the command parity tool (plan P6: "random command sequences too").

    python3 apple/tools/fuzz.py --count 20 --seed 1 --out DIR

Each script is made from a seed, so a failing one can be made again and kept as a fixed
script in apple/tools/scripts/. The steps mix every command with clock moves, phone events,
Undo and Redo, odd values and references to things made earlier (some of them gone or
never made, so the error paths run too). Dates stay before 2027, so no sealed season
content opens.
"""
import argparse
import json
import random
from pathlib import Path

CARE = ["recall_break_finished", "sleep_in_window", "workout_or_run", "planned_rest_day",
        "meal_outside_people", "shutdown_note", "weekly_checkup", "nap", None]
OUTCOMES = ["shipped", "progress", "stuck", "SHIPPED", "weird", None]
SIZES = ["small", "medium", "large", "s", "m", "l", "huge", None]
DAY_TYPES = ["am", "pm", "full", "off", "unset", "AM", "nap"]
WORDS = ["read", "chapter", "plan", "call", "mom", "review", "notes", "deck", "run", "Đọc", "sách", "📚",
         "é", "lab", "quiz", "draft", "fix"]
HINTS = ["", "", "today", "tonight", "tomorrow", "friday", "next week", "in 3 days", "dec 5", "2026-12-24"]
TIMES = ["06:00", "07:30", "13:00", "14:00", "17:30", "22:00", "25:00", "", None]


class Gen:
    def __init__(self, seed: int):
        self.r = random.Random(seed)
        self.n = 0
        self.saved = {"champion": [], "task": [], "deadline": [], "node": [], "clash": [], "wish": [], "action": []}

    def save(self, kind: str) -> str:
        self.n += 1
        name = f"{kind}{self.n}"
        self.saved[kind].append(name)
        return name

    def ref(self, kind: str, path: str) -> object:
        r = self.r
        if not self.saved[kind] or r.random() < 0.06:
            return r.choice([None, "nope", f"{kind}_missing"])
        return f"$ref:{r.choice(self.saved[kind])}.{path}"

    def champ(self):
        return self.ref("champion", "champion.id") if self.r.random() < 0.95 else "vitality"

    def text(self, lo=1, hi=5):
        r = self.r
        words = [r.choice(WORDS) for _ in range(r.randint(lo, hi))]
        return " ".join(words)

    def step(self):
        r = self.r
        k = r.choices(
            ["champ", "champ_upd", "start", "finish", "cancel", "direct", "task", "task_op", "capture", "care",
             "busy", "deadline", "dl_op", "clash", "clash_end", "node", "node_op", "checkup", "settings",
             "sched_week", "sched_day", "sched_apply", "wish", "wish_op", "undo", "redo", "phone", "season",
             "misc", "advance", "jump", "read"],
            weights=[3, 2, 8, 8, 2, 3, 5, 4, 3, 5, 2, 2, 2, 1, 1, 2, 2, 1, 2, 1, 2, 1, 2, 2, 4, 2, 3, 1, 2, 10, 2, 4])[0]
        if k == "champ":
            body = {"name": r.choice([self.text(1, 2), "  ", 7, "X" * 50]), "weekly_goal": r.choice([1, 3, 5, 25, "4", 0]),
                    "default_duration": r.choice([10, 25, 45, 300, "30"]), "banked_section": r.choice(["data", "school", "life", "social", None])}
            if r.random() < 0.2:
                body["is_benched"] = True
            if r.random() < 0.3:   # rank revamp: a scale, sometimes an odd one
                body["rank_preset"] = r.choice(["light", "standard", "intense", " Light ", "huge", 3, None])
            if r.random() < 0.25:  # several branches at once
                body["parallel_branches"] = r.choice([True, False, "yes", 0, None])
            return {"post": "/api/champions", "body": body, "save": self.save("champion")}
        if k == "champ_upd":
            body = {"id": self.champ()}
            for key, vals in (("is_benched", [True, False]), ("is_retired", [True, False]), ("name", [self.text(1, 2)]),
                              ("weekly_goal", [2, 6]), ("mode", ["ranked", "normal"]),
                              ("rank_preset", ["light", "intense", "standard", "odd", ""]),
                              ("parallel_branches", [True, False, "no"])):
                if r.random() < 0.3:
                    body[key] = r.choice(vals)
            return {"post": "/api/champions/update", "body": body}
        if k == "start":
            body = {"champion_id": self.champ()}
            if r.random() < 0.2:
                body["is_warmup"] = True
            if r.random() < 0.3:
                body["energy"] = r.choice(["low", "medium", "high", 3])
            if r.random() < 0.2:
                body["planned_minutes"] = r.choice([15, 40, 0, "35", 400])
            if r.random() < 0.3:
                body["task_id"] = self.ref("task", "task.id")
            if r.random() < 0.15:
                body["deadline_id"] = self.ref("deadline", "deadline_id")
            if r.random() < 0.25:  # rank revamp: a stretch goal, sometimes missing or odd
                body["stretch"] = r.choice([True, True, "yes", 1, False])
                body["stretch_goal"] = r.choice([self.text(1, 4), self.text(1, 4), "", "  ", ["x"], 42, "y" * 150])
            return {"post": "/api/matches/start", "body": body}
        if k == "finish":
            body = {"outcome": r.choice(OUTCOMES)}
            if r.random() < 0.3:
                body["note"] = self.text()
            if r.random() < 0.2:
                body["blocker_note"] = self.text()
            if r.random() < 0.2:
                body["complete_task"] = True
            if r.random() < 0.3:
                body["stretch_result"] = r.choice(["hit", "missed", "HIT", "maybe", None, 3])
            return {"post": "/api/matches/finish", "body": body, "save": self.save("action")}
        if k == "cancel":
            return {"post": "/api/matches/cancel", "body": {}}
        if k == "direct":
            body = {"champion_id": self.champ(), "duration_minutes": r.choice([5, 10, 25, 50, "20"]),
                    "outcome": r.choice(OUTCOMES)}
            if r.random() < 0.6:
                body["start_time"] = r.choice(["$now-60m", "$now-30m", "$now-200m", "$now"])
            return {"post": "/api/matches/finish", "body": body, "save": self.save("action")}
        if k == "task":
            body = {"champion_id": self.champ(), "title": self.text(), "size": r.choice(SIZES)}
            if r.random() < 0.3:
                body["due_date"] = r.choice(["$today", "$today+3", "$today-2", "", "2026-13-01"])
            if r.random() < 0.2:
                body["is_main_quest"] = True
            if r.random() < 0.2:
                body["node_id"] = self.ref("node", "node_id")
            return {"post": "/api/tasks", "body": body, "save": self.save("task")}
        if k == "task_op":
            path = r.choice(["/api/tasks/update", "/api/tasks/complete", "/api/tasks/reopen", "/api/tasks/archive", "/api/tasks/main"])
            body = {"id": self.ref("task", "task.id")}
            if path.endswith("update"):
                body.update({"title": self.text(), "priority": r.choice(["high", "low", 2, "urgent"])})
            return {"post": path, "body": body, "save": self.save("action")}
        if k == "capture":
            parts = [self.text(1, 3)]
            if r.random() < 0.6:
                parts.append("#" + r.choice(["dl", "read", "x", "é", "1"]))
            if r.random() < 0.4:
                parts.append(r.choice(HINTS))
            if r.random() < 0.3:
                parts.append(r.choice(["~s", "~m", "~L", "!main"]))
            r.shuffle(parts)
            return {"post": "/api/quick-capture", "body": {"text": " ".join(parts)}, "save": self.save("task")}
        if k == "care":
            return {"post": r.choice(["/api/care", "/api/care/log"]), "body": {"action_type": r.choice(CARE)}, "save": self.save("action")}
        if k == "busy":
            body = {"date": r.choice(["$today", "$today+1", "$today-1", "$today+5"])} if r.random() < 0.7 else {}
            if r.random() < 0.5:
                body["reason"] = r.choice(["travel", "rest", "short_night", ""])
            return {"post": "/api/busy-days/toggle", "body": body, "save": self.save("action")}
        if k == "deadline":
            body = {"champion_id": self.champ(), "title": self.text(), "due_date": r.choice(["$today+3", "$today+12", "$today+40", "$today-1", ""]),
                    "size": r.choice(SIZES)}
            if r.random() < 0.3:
                body["estimate_matches"] = r.choice([1, 4, "6", 0])
            return {"post": "/api/deadlines", "body": body, "save": self.save("deadline")}
        if k == "dl_op":
            if r.random() < 0.5:
                return {"post": "/api/deadlines/complete", "body": {"id": self.ref("deadline", "deadline_id")}}
            return {"post": "/api/deadlines/update", "body": {"id": self.ref("deadline", "deadline_id"), "title": self.text(), "estimate_matches": r.choice([2, 8])}}
        if k == "clash":
            return {"post": "/api/clash/start", "body": {"deadline_id": self.ref("deadline", "deadline_id"), "champion_id": self.champ() if r.random() < 0.5 else None},
                    "save": self.save("clash")}
        if k == "clash_end":
            return {"post": "/api/clash/finish", "body": {"clash_id": self.ref("clash", "clash_id"), "is_victorious": r.choice([True, False])}}
        if k == "node":
            body = {"champion_id": self.champ(), "title": self.text(1, 3), "branch_name": r.choice(["Core", "Theory", "Practice", "", "Four", "Five", "Six"])}
            if r.random() < 0.5:
                body["size"] = r.choice(["small", "medium", "large", "LARGE", "huge", None, 2])
            return {"post": "/api/nodes/create", "body": body, "save": self.save("node")}
        if k == "node_op":
            if r.random() < 0.8:
                return {"post": "/api/nodes/update", "body": {"id": self.ref("node", "node_id"), "state": r.choice(["ready", "in_progress", "done", "locked", "x"])}}
            body = {"id": self.ref("node", "node_id"), "title": self.text(1, 2)}
            if r.random() < 0.5:
                body["size"] = r.choice(["small", "large", "Medium", "x", None])
            return {"post": "/api/nodes/edit", "body": body}
        if k == "checkup":
            plans = [{"champion_id": self.champ(), "weekly_goal": r.choice([1, 3, 5]), "mode": r.choice(["ranked", "normal", "bench", "x"])}
                     for _ in range(r.randint(0, 3))]
            body = {"worked_note": self.text(), "blocked_note": self.text(), "change_note": self.text(), "champion_plans": plans}
            if r.random() < 0.4:
                body["main_quest_id"] = self.ref("task", "task.id")
            if r.random() < 0.3:
                body["capacity"] = r.choice([8, 12, "10"])
            return {"post": "/api/checkup/submit", "body": body, "save": self.save("action")}
        if k == "settings":
            keys = {"low_decision_mode": [True, False, "true"], "focus_mode": [False], "sound": [True, False], "year_goal": [self.text()],
                    "regular_bedtime": ["23:00", "00:30", "bad"], "get_ready_minutes": [30, "45", -5, 999], "prime_pm_start": TIMES,
                    "prime_pm_end": TIMES, "day_am_start": TIMES, "tm_reminder": [True, False], "capacity": [9, 14]}
            body = {kk: r.choice(v) for kk, v in keys.items() if r.random() < 0.25} or {"sound": True}
            return {"post": "/api/settings", "body": body}
        if k == "sched_week":
            base = r.choice([0, 7, -7])
            days = [{"date": f"$week+{base + i}" if base + i >= 0 else f"$week{base + i}", "type": r.choice(DAY_TYPES),
                     "start": r.choice(TIMES), "end": r.choice(TIMES)} for i in range(7) if r.random() < 0.85]
            return {"post": "/api/schedule/week", "body": {"days": days}, "save": self.save("action")}
        if k == "sched_day":
            return {"post": "/api/schedule/day", "body": {"date": r.choice(["$today", "$today+1", "$today+8", "2026-02-30"]), "type": r.choice(DAY_TYPES),
                                                          "start": r.choice(TIMES), "end": r.choice(TIMES)}, "save": self.save("action")}
        if k == "sched_apply":
            items = [{"kind": r.choice(["rest", "busy", "shift"]), "date": r.choice(["$today", "$today+2", "$today+9"])} for _ in range(r.randint(0, 3))]
            return {"post": "/api/schedule/apply", "body": {"items": items}, "save": self.save("action")}
        if k == "wish":
            return {"post": "/api/shop/wish", "body": {"name": self.text(1, 3), "price": r.choice([5, 20, 60, 0, "15", 12.5]), "note": self.text(0, 2)},
                    "save": self.save("wish")}
        if k == "wish_op":
            path = r.choice(["/api/shop/claim", "/api/shop/wish/update", "/api/shop/wish/remove", "/api/shop/fund"])
            body = {"id": self.ref("wish", "wish.id")}
            if path.endswith("update"):
                body["price"] = r.choice([10, 30])
            if path.endswith("fund"):
                body = {"id": "no-such-project", "amount": 5}
            return {"post": path, "body": body}
        if k == "undo":
            body = {} if r.random() < 0.6 else {"action_id": self.ref("action", "action.id")}
            return {"post": "/api/actions/undo", "body": body}
        if k == "redo":
            body = {} if r.random() < 0.6 else {"action_id": self.ref("action", "action.id")}
            return {"post": "/api/actions/redo", "body": body}
        if k == "phone":
            kind = r.choice(["care", "match", "task"])
            if kind == "care":
                return {"event": "care_action_logged", "device": "iphone", "data": {"id": f"care_ph{self.n}", "action_type": r.choice(CARE[:6])}}
            if kind == "match":
                self.n += 1
                return {"event": "match_finished", "device": "iphone",
                        "data": {"id": f"m_ph{self.n}", "champion_id": self.champ(), "start_time": "$now-40m", "end_time": "$now-10m",
                                 "duration_minutes": r.choice([30, 9, 45]), "outcome": r.choice(["shipped", "progress", "stuck"])}}
            self.n += 1
            return {"event": "task_created", "device": "iphone", "data": {"id": f"t_ph{self.n}", "champion_id": self.champ(), "title": self.text()}}
        if k == "season":
            return {"post": r.choice(["/api/season/transition", "/api/season/recap-seen"]), "body": {}}
        if k == "misc":
            m = r.randrange(7)
            if m == 0:
                return {"post": "/api/overload/dismiss", "body": {}}
            if m == 1:
                return {"post": "/api/care/rest-day", "body": {}, "save": self.save("action")}
            if m == 2:
                return {"post": "/api/backup/confirm", "body": {}, "save": self.save("action")}
            if m == 3:
                return {"post": "/api/backup/snooze", "body": {}}
            if m == 4:
                return {"post": "/api/shutdown", "body": {"note": self.text()}, "save": self.save("action")}
            if m == 5:
                return {"post": "/api/codex/propose", "body": {"chapter_title": "Matches", "what": self.text(), "why": self.text()}}
            return {"post": "/api/schedule/preview", "body": {"days": [{"date": "$today", "type": "am"}]}}
        if k == "advance":
            return {"advance": r.choice([1, 3, 9, 10, 12, 25, 31, 45, 60, 90, 180, 300])}
        if k == "jump":
            return {"advance": r.choice([1440, 1440 * 2, 1440 * 6, 1440 * 8, 60 * 20])}
        return {"read": r.choice(["state", "shop", "recap", "deadlines", "unlocks", "season_history", "summary", "codex"])}

    def script(self, name: str, steps: int) -> dict:
        r = self.r
        month = r.randint(1, 10)
        day = r.randint(1, 28)
        hour = r.randint(14, 30) % 24
        start = f"2026-{month:02d}-{day:02d}T{hour:02d}:{r.choice(['00', '17', '45'])}:00Z"
        out = [self.step_champion(i) for i in range(r.randint(1, 3))]
        out += [self.step() for _ in range(steps)]
        out += [{"read": "state"}, {"advance": 1440 * 3}, {"read": "state"}]
        return {"name": name, "about": "random commands (apple/tools/fuzz.py)", "tz": r.choice(["America/Los_Angeles", "America/New_York", "Asia/Ho_Chi_Minh"]),
                "start": start, "steps": out}

    def step_champion(self, i: int):
        return {"post": "/api/champions", "body": {"name": ["Deep Learning", "Reading", "Gym"][i], "weekly_goal": 3},
                "save": self.save("champion")}


def generate(count: int, seed: int, steps: int, out: Path) -> list:
    out.mkdir(parents=True, exist_ok=True)
    paths = []
    for k in range(count):
        s = seed + k
        name = f"fuzz-{s}"
        script = Gen(s).script(name, steps)
        p = out / f"{name}.json"
        p.write_text(json.dumps(script, ensure_ascii=False, indent=1), encoding="utf-8")
        paths.append(p)
    return paths


if __name__ == "__main__":
    ap = argparse.ArgumentParser()
    ap.add_argument("--count", type=int, default=10)
    ap.add_argument("--seed", type=int, default=1)
    ap.add_argument("--steps", type=int, default=80)
    ap.add_argument("--out", required=True)
    a = ap.parse_args()
    for p in generate(a.count, a.seed, a.steps, Path(a.out)):
        print(p)
