#!/usr/bin/env python3
"""
Habit Arena Menu Bar & Terminal Quick-Start Utility.
Implements Section 9 item 9 ("menu bar quick start") and Section 4g.

Runs in the background or terminal, displaying live streak flame,
current match status, and one-key quick actions.
Uses pure Python 3 standard library (zero external dependencies).
"""

import sys
import os
import json
import time
import urllib.request
import urllib.error
from pathlib import Path
from datetime import datetime

ROOT_DIR = Path(__file__).parent
sys.path.insert(0, str(ROOT_DIR))

from core.queries import get_current_app_state
from core.events import create_event, append_event, rebuild_database
from core.focus import set_macos_focus_mode


SERVER_URL = "http://127.0.0.1:8080"


def fetch_state():
    try:
        with urllib.request.urlopen(f"{SERVER_URL}/api/state", timeout=1) as resp:
            if resp.status == 200:
                return json.loads(resp.read().decode("utf-8"))
    except Exception:
        # Fallback to direct DB query if server is not running
        try:
            return get_current_app_state()
        except Exception:
            return None


def render_status_bar(state):
    if not state:
        return "[Habit Arena: Offline - run server.py]"

    streak = state.get("daily_streak", {}).get("current", 0)
    shields = state.get("daily_streak", {}).get("shields_available", 0)
    cp_pct = state.get("balance", {}).get("cp_percent", 0.0)
    active_clash = state.get("clash")

    status = f"🔥 {streak}d | 🛡️ {shields}/3 | 🌱 {int(cp_pct)}% CP"
    if active_clash:
        status += f" | ⚔️ CLASH: {active_clash.get('title', 'Deadline')}"
    return status


def menu_loop():
    print("=" * 60)
    print("     HABIT ARENA — Menu Bar & Quick Launch (Section 4g)")
    print("=" * 60)

    while True:
        state = fetch_state()
        status_line = render_status_bar(state)
        print(f"\nStatus: {status_line}")

        champions = state.get("champions", []) if state else []
        main_quest = state.get("today_quests", [None])[0] if state and state.get("today_quests") else None

        if main_quest:
            print(f"Main Quest: {main_quest['title']} (→ {main_quest.get('physical_action', 'Begin')})")

        print("\nQuick Actions:")
        print(" [1] Start 25m Match (Deep Work)")
        print(" [2] Finish Match: Shipped (+35 LP)")
        print(" [3] Finish Match: Progress (+20 LP)")
        print(" [4] Finish Match: Stuck (+10 LP)")
        print(" [5] Log Care: Recall Break (+2 CP)")
        print(" [6] Log Care: Walk / Meal (+10 CP)")
        print(" [7] Quick Capture Quest (⌘K)")
        print(" [8] Open Habit Arena Web UI")
        print(" [9] Toggle macOS Focus Mode")
        print(" [0] Refresh / Exit (Ctrl+C)")

        try:
            choice = input("\nEnter choice [1-9, Enter to refresh]: ").strip()
        except (KeyboardInterrupt, EOFError):
            print("\nExiting Quick Launch.")
            break

        if not choice:
            continue

        if choice == "1":
            cid = champions[0]["id"] if champions else "vitality"
            cname = champions[0]["name"] if champions else "Default"
            print(f"Starting 25m match for {cname}...")
            ev = create_event("match_started", {
                "id": f"m_start_{int(time.time())}",
                "champion_id": cid,
                "start_time": datetime.utcnow().isoformat() + "Z",
                "planned_duration_minutes": 25
            }, device="mac")
            append_event(ev, device="mac")
            rebuild_database()
            set_macos_focus_mode(True)
            print("Match started! Focus mode enabled.")

        elif choice in ["2", "3", "4"]:
            outcomes = {"2": ("shipped", 35), "3": ("progress", 20), "4": ("stuck", 10)}
            oc, lp = outcomes[choice]
            cid = champions[0]["id"] if champions else "vitality"
            note = input(f"Optional note for {oc.upper()} match: ").strip()
            blocker = input("Blocker note (if stuck): ").strip() if oc == "stuck" else ""

            ev = create_event("match_finished", {
                "id": f"m_fin_{int(time.time())}",
                "champion_id": cid,
                "start_time": datetime.utcnow().isoformat() + "Z",
                "end_time": datetime.utcnow().isoformat() + "Z",
                "duration_minutes": 25,
                "outcome": oc,
                "note": note,
                "blocker_note": blocker,
                "lp_earned": lp,
                "is_win": True
            }, device="mac")
            append_event(ev, device="mac")
            rebuild_database()
            set_macos_focus_mode(False)
            print(f"Match recorded! +{lp} LP awarded.")

        elif choice == "5":
            from core.vitality import log_care_action
            log_care_action("recall_break_finished")
            print("Recall break logged! +2 CP.")

        elif choice == "6":
            from core.vitality import log_care_action
            log_care_action("meal_outside_people")
            print("Walk / outside meal logged! +10 CP.")

        elif choice == "7":
            from core.tree import parse_quick_capture
            raw_text = input("Quest text (e.g. read ch 4 #DL !high @30m ^tomorrow -> action): ").strip()
            if raw_text:
                res = parse_quick_capture(raw_text)
                ev = create_event("task_created", {
                    "id": f"t_{int(time.time())}",
                    "champion_id": res.get("champion_id") or (champions[0]["id"] if champions else "vitality"),
                    "title": res["title"],
                    "size": res.get("size", 1),
                    "priority": res.get("priority", "normal"),
                    "due_date": res.get("due_date"),
                    "physical_action": res.get("physical_action", ""),
                    "is_main_quest": False
                }, device="mac")
                append_event(ev, device="mac")
                rebuild_database()
                print("Quest created and added to inbox!")

        elif choice == "8":
            os.system(f"open {SERVER_URL} || xdg-open {SERVER_URL}")

        elif choice == "9":
            set_macos_focus_mode(True)
            print("macOS Focus mode toggled.")


if __name__ == "__main__":
    menu_loop()
