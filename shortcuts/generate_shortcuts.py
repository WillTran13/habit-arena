"""
Apple Shortcuts Generator and Simulator for Habit Arena.
Implements Section 4n Phase A (Shortcuts: no iPhone app needed, build first).

Provides specs, step-by-step Apple Shortcuts import recipes,
and a simulator for running events as if triggered from an iPhone.
"""

import json
import uuid
from pathlib import Path
from datetime import datetime, timezone, timedelta
from typing import Dict, Any, List, Optional

from core.events import create_event, append_event, get_events_dir
from core.scoring import load_rules


SHORTCUT_RECIPES = [
    {
        "id": "start_match",
        "name": "Start Match",
        "description": "Asks which Champion to work on, writes a match-started event to iphone.jsonl, and starts a 25-minute iPhone timer.",
        "voice_trigger": "Hey Siri, Start Match",
        "icon": "play-circle",
        "accent": "#C8AA6E",
        "event_type": "match_started",
        "trigger_modes": ["Home Screen Icon", "Action Button", "Siri", "Back Tap", "NFC Tag"],
        "steps": [
            "1. Read summary.json from iCloud Drive / HabitArena to get active Champions list (or show prompt).",
            "2. Prompt user: 'Choose Champion' (e.g. Deep Learning, CS 7643, Reading).",
            "3. Generate UUID and current UTC timestamp.",
            "4. Append JSON line to iCloud Drive/HabitArena/events/iphone.jsonl with event_type 'match_started'.",
            "5. Run iOS action: Start Timer for 25 minutes (or Champion's default length).",
            "6. (Optional) Turn on Focus mode 'Deep Work'."
        ],
        "default_params": {
            "duration_minutes": 25
        }
    },
    {
        "id": "finish_match",
        "name": "Finish Match",
        "description": "Prompts outcome (Shipped, Progress, Stuck) and an optional note, calculates win eligibility, and writes match_finished to iphone.jsonl.",
        "voice_trigger": "Hey Siri, Finish Match",
        "icon": "check-circle",
        "accent": "#4A90E2",
        "event_type": "match_finished",
        "trigger_modes": ["Home Screen Icon", "Timer End Automation", "Action Button", "Siri"],
        "steps": [
            "1. Prompt user: 'Match Outcome?' -> [ Shipped (+35 LP) | Progress (+20 LP) | Stuck (+10 LP) ].",
            "2. Prompt user: 'Add a note or next physical action (optional)'.",
            "3. If Stuck selected, prompt: 'What blocked you? (saved to blocker log)'.",
            "4. Append JSON line to iCloud Drive/HabitArena/events/iphone.jsonl with event_type 'match_finished'.",
            "5. (Optional) Turn off Focus mode 'Deep Work'."
        ],
        "default_params": {
            "outcome": "progress",
            "duration_minutes": 25,
            "note": "",
            "blocker_note": ""
        }
    },
    {
        "id": "log_care",
        "name": "Log Care",
        "description": "Select from the 6 Vitality care actions (Water, Walk, Stretch, Sleep, Sunlight, Recall break) and write care_action_logged to iphone.jsonl.",
        "voice_trigger": "Hey Siri, Log Care",
        "icon": "heart",
        "accent": "#50E3C2",
        "event_type": "care_action_logged",
        "trigger_modes": ["Home Screen Icon", "Apple Watch", "Back Tap", "Siri"],
        "steps": [
            "1. Prompt user: 'Choose Care Action' -> [ Water (+2 CP) | Recall Break (+5 CP) | Stretch (+5 CP) | Sunlight (+5 CP) | Walk (+10 CP) | Good Sleep (+15 CP) | Planned Rest Day (+10 CP) ].",
            "2. Map choice to action_type and CP points.",
            "3. Append JSON line to iCloud Drive/HabitArena/events/iphone.jsonl with event_type 'care_action_logged'.",
            "4. Show notification: '+[CP] Care Points logged to Habit Arena'."
        ],
        "default_params": {
            "action_type": "water"
        }
    },
    {
        "id": "quick_capture",
        "name": "Quick Capture",
        "description": "Adds a new quest to the Champion inbox with natural syntax (title #champion !high @30m ^due -> action).",
        "voice_trigger": "Hey Siri, Quick Capture",
        "icon": "plus-square",
        "accent": "#9B51E0",
        "event_type": "task_created",
        "trigger_modes": ["Home Screen Icon", "Lock Screen Widget", "Action Button", "Siri"],
        "steps": [
            "1. Prompt user: 'Quest Title or next physical action'.",
            "2. (Optional) Ask for due date or size.",
            "3. Append JSON line to iCloud Drive/HabitArena/events/iphone.jsonl with event_type 'task_created'.",
            "4. Show confirmation: 'Quest added to Habit Arena Today list'."
        ],
        "default_params": {
            "title": "Quick Capture Quest",
            "physical_action": "",
            "size": 1
        }
    }
]


def get_shortcut_recipes() -> List[Dict[str, Any]]:
    """Returns the list of 4 official Section 4n Apple Shortcut specifications."""
    return SHORTCUT_RECIPES


def simulate_shortcut_event(
    shortcut_id: str,
    params: Dict[str, Any],
    events_dir: Optional[str] = None,
    device: str = "iphone"
) -> Dict[str, Any]:
    """
    Simulates triggering an Apple Shortcut from an iPhone,
    appending the corresponding event line directly to iphone.jsonl.
    """
    now = datetime.now(timezone.utc)
    rules = load_rules()

    if shortcut_id == "start_match":
        cid = params.get("champion_id", "c_default")
        dur = params.get("duration_minutes", 25)
        ev_data = {
            "id": f"m_start_{uuid.uuid4().hex[:8]}",
            "champion_id": cid,
            "start_time": now.isoformat(),
            "planned_duration_minutes": dur
        }
        ev = create_event("match_started", ev_data, device=device)

    elif shortcut_id == "finish_match":
        cid = params.get("champion_id", "c_default")
        outcome = params.get("outcome", "progress").lower()
        dur = params.get("duration_minutes", 25)
        note = params.get("note", "")
        blocker = params.get("blocker_note", "")

        # Scoring rule: Progress 20, Shipped 35, Stuck 10
        outcomes_pts = rules.get("scoring", {}).get("outcomes", {})
        lp_earned = outcomes_pts.get(outcome, 20)

        # Under 10 minutes = abandoned (0 LP, not a win)
        min_win_mins = rules.get("scoring", {}).get("min_win_duration_minutes", 10)
        is_win = dur >= min_win_mins

        if not is_win:
            lp_earned = 0

        ev_data = {
            "id": f"m_fin_{uuid.uuid4().hex[:8]}",
            "champion_id": cid,
            "start_time": (now - timedelta(minutes=dur)).isoformat(),
            "end_time": now.isoformat(),
            "duration_minutes": dur,
            "outcome": outcome,
            "note": note,
            "blocker_note": blocker,
            "lp_earned": lp_earned,
            "is_win": is_win
        }
        ev = create_event("match_finished", ev_data, device=device)

    elif shortcut_id == "log_care":
        orig_action_type = params.get("action_type", "recall_break_finished")
        care_pts_map = rules.get("care_points", {})

        # Friendly aliases from Apple Shortcuts
        alias_map = {
            "water": ("recall_break_finished", 2),
            "walk": ("meal_outside_people", 10),
            "walk_break": ("meal_outside_people", 10),
            "sunlight": ("shutdown_note", 5),
            "stretch": ("recall_break_finished", 2),
            "sleep": ("sleep_in_window", 15),
            "rest": ("planned_rest_day", 10)
        }

        if orig_action_type in alias_map:
            mapped_type, default_cp = alias_map[orig_action_type]
            cp_earned = care_pts_map.get(mapped_type, default_cp)
        else:
            cp_earned = care_pts_map.get(orig_action_type, 2)

        ev_data = {
            "id": f"c_{uuid.uuid4().hex[:8]}",
            "action_type": orig_action_type,
            "cp_earned": cp_earned
        }
        ev = create_event("care_action_logged", ev_data, device=device)

    elif shortcut_id == "quick_capture":
        cid = params.get("champion_id", "c_default")
        title = params.get("title", "Quick Quest")
        action = params.get("physical_action", "")
        due = params.get("due_date")
        size = params.get("size", 1)

        ev_data = {
            "id": f"t_{uuid.uuid4().hex[:8]}",
            "champion_id": cid,
            "title": title,
            "size": size,
            "priority": "normal",
            "due_date": due,
            "physical_action": action,
            "is_main_quest": False
        }
        ev = create_event("task_created", ev_data, device=device)

    else:
        raise ValueError(f"Unknown shortcut id: {shortcut_id}")

    append_event(ev, device=device, events_dir=events_dir)
    return ev
