#!/usr/bin/env python3
"""
Habit Arena quick launcher for the Terminal (section 9, "menu bar quick start").

Talks to the running app at http://127.0.0.1:8080, so every action uses the
same rules as the main window. Start the app first with ./run.sh.

Run:  python3 menubar.py
"""

import json
import sys
import time
import urllib.error
import urllib.request
import webbrowser

SERVER = "http://127.0.0.1:8080"


def call(path, data=None):
    req = urllib.request.Request(SERVER + path, method="POST" if data is not None else "GET",
                                 data=json.dumps(data).encode() if data is not None else None,
                                 headers={"Content-Type": "application/json"})
    try:
        with urllib.request.urlopen(req, timeout=5) as r:
            return json.loads(r.read())
    except urllib.error.HTTPError as err:
        return json.loads(err.read())
    except Exception:
        return None


def status_line(state):
    ws = state["weekly_streak"]["current"]
    ds = state["daily_streak"]["current"]
    shields = state["daily_streak"]["shields_available"]
    cp = state["balance"]["cp_percent"]
    line = f"Weekly streak {ws} | Daily streak {ds} | Shields {shields}/3 | Care {cp:.0f}%"
    m = state.get("active_match")
    if m:
        left = max(0, m["planned_minutes"] * 60 - m["elapsed_seconds"])
        line += f" | Match: {m['champion_name']} {left // 60:02d}:{left % 60:02d} left"
    return line


def pick(options, prompt):
    for i, label in enumerate(options, start=1):
        print(f"  [{i}] {label}")
    raw = input(prompt).strip()
    if raw.isdigit() and 1 <= int(raw) <= len(options):
        return int(raw) - 1
    return None


def main():
    print("Habit Arena quick launcher. Ctrl+C to exit.")
    while True:
        state = call("/api/state")
        if not state or "champions" not in state:
            print("Habit Arena is not running. Start it with ./run.sh, then press Enter.")
            try:
                input()
            except (KeyboardInterrupt, EOFError):
                return
            continue
        print("\n" + status_line(state))
        if state.get("main_quest"):
            print(f"Main Quest: {state['main_quest']['title']}")
        print("[s] Start match  [f] Finish match  [e] End match  [c] Log care  [q] Capture quest  "
              "[o] Open app  [Enter] Refresh  [x] Exit")
        try:
            choice = input("> ").strip().lower()
        except (KeyboardInterrupt, EOFError):
            print()
            return
        champs = [c for c in state["champions"] if not c["is_vitality"] and not c["is_benched"]]
        if choice == "s":
            if not champs:
                print("Create a Champion in the app first.")
                continue
            i = pick([c["name"] for c in champs], "Champion: ")
            if i is not None:
                res = call("/api/matches/start", {"champion_id": champs[i]["id"]})
                print("Match started." if res and res.get("success") else (res or {}).get("error", "No answer."))
        elif choice == "f":
            i = pick(["Shipped", "Progress", "Stuck"], "Outcome: ")
            if i is not None:
                outcome = ["shipped", "progress", "stuck"][i]
                blocker = input("What blocked you? ").strip() if outcome == "stuck" else ""
                res = call("/api/matches/finish", {"outcome": outcome, "blocker_note": blocker})
                if res and res.get("success"):
                    v = res["victory"]
                    print(f"Match done. +{v['lp_earned']} LP. {v['new_rank']['display_name']}.")
                else:
                    print((res or {}).get("error", "No answer."))
        elif choice == "e":
            res = call("/api/matches/cancel", {})
            print("Match ended. No penalty." if res and res.get("success") else (res or {}).get("error", "No answer."))
        elif choice == "c":
            actions = ["recall_break_finished", "workout_or_run", "meal_outside_people", "sleep_in_window", "planned_rest_day"]
            labels = ["Recall break", "Workout or run", "Meal, outside, or people", "Slept in my window", "Planned rest day"]
            i = pick(labels, "Care action: ")
            if i is not None:
                res = call("/api/care/log", {"action_type": actions[i]})
                if res and res.get("success"):
                    print(f"+{res['care_action']['cp_awarded']} CP.")
        elif choice == "q":
            text = input("Quest (for example: read ch 4 #DL tomorrow): ").strip()
            if text:
                res = call("/api/quick-capture", {"text": text})
                print("Added." if res and res.get("success") else (res or {}).get("error", "No answer."))
        elif choice == "o":
            webbrowser.open(SERVER.replace("127.0.0.1", "localhost"))
        elif choice == "x":
            return
        time.sleep(0.1)


if __name__ == "__main__":
    try:
        main()
    except KeyboardInterrupt:
        sys.exit(0)
