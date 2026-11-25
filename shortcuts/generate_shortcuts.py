"""
Apple Shortcuts for Habit Arena (section 4n, Phase A: no iPhone app needed).

The iPhone only records facts. It appends one JSON line per action to
iCloud Drive/HabitArena/events/iphone.jsonl. The Mac app reads that file
and computes every LP and CP point with config/rules.json.
"""

import uuid
from datetime import timedelta
from typing import Any, Dict, List, Optional

from core.clock import now_utc
from core.events import append_event, create_event
from core.scoring import load_rules


def _care_choices() -> List[str]:
    rules = load_rules()
    cp = rules["care_points"]
    names = {
        "recall_break_finished": "Recall break",
        "sleep_in_window": "Slept in my sleep window",
        "workout_or_run": "Workout or run",
        "planned_rest_day": "Planned rest day",
        "meal_outside_people": "Meal away from desk, outside, or people",
        "shutdown_note": "Shutdown note",
    }
    # Only the care you log by hand: the rest count by themselves (rules.json care_manual).
    manual = rules.get("care_manual", list(names))
    return [f"{names[k]} (+{cp[k]} CP) -> action_type \"{k}\"" for k in names if k in cp and k in manual]


def get_shortcut_recipes() -> List[Dict[str, Any]]:
    """The 4 official Shortcuts from section 4n, with build steps."""
    rules = load_rules()
    lp = rules["scoring"]["outcome_lp"]
    default_len = rules["match"]["default_duration_minutes"]
    line = ('{"event_id": "<UUID>", "device": "iphone", "event_type": "%s", '
            '"timestamp": "<ISO 8601 UTC>", "data": %s}')
    return [
        {
            "id": "start_match",
            "name": "Start Match",
            "description": "Asks which Champion, writes a match-started event, and starts an iPhone timer.",
            "voice_trigger": "Hey Siri, Start Match",
            "event_type": "match_started",
            "trigger_modes": ["Home Screen icon", "Action Button", "Siri", "Back Tap", "NFC tag"],
            "steps": [
                "Get File: iCloud Drive/HabitArena/summary.json. Get Dictionary Value: champions.",
                "Choose from List: the Champion names. Keep the chosen id.",
                "Text: build the event line below. Use Generate UUID and Current Date (ISO 8601).",
                "Append to File: iCloud Drive/HabitArena/events/iphone.jsonl (Make New Line on).",
                f"Start Timer: {default_len} minutes.",
            ],
            "event_line": line % ("match_started", '{"id": "<UUID>", "champion_id": "<id>", '
                                                   f'"start_time": "<ISO 8601 UTC>", "planned_duration_minutes": {default_len}}}'),
            "default_params": {"duration_minutes": default_len},
        },
        {
            "id": "finish_match",
            "name": "Finish Match",
            "description": "Asks Shipped, Progress, or Stuck, then writes the match-finished event. The Mac computes LP.",
            "voice_trigger": "Hey Siri, Finish Match",
            "event_type": "match_finished",
            "trigger_modes": ["Home Screen icon", "Timer automation", "Action Button", "Siri"],
            "steps": [
                f"Choose from Menu: Shipped ({lp['shipped']} LP), Progress ({lp['progress']} LP), Stuck ({lp['stuck']} LP).",
                "If Stuck: Ask for Input \"What blocked you?\" (one line).",
                "Text: build the event line below. Use the start time saved by Start Match.",
                "Append to File: iCloud Drive/HabitArena/events/iphone.jsonl (Make New Line on).",
            ],
            "event_line": line % ("match_finished", '{"id": "<UUID>", "start_id": "<id from Start Match>", '
                                                    '"champion_id": "<id>", "start_time": "<ISO>", "end_time": "<ISO>", '
                                                    '"outcome": "shipped|progress|stuck", "note": "", "blocker_note": ""}'),
            "default_params": {"outcome": "progress", "duration_minutes": default_len, "note": "", "blocker_note": ""},
        },
        {
            "id": "log_care",
            "name": "Log Care",
            "description": "Picks a Care action from a list and writes the event. The Mac applies the 60 CP daily cap.",
            "voice_trigger": "Hey Siri, Log Care",
            "event_type": "care_action_logged",
            "trigger_modes": ["Home Screen icon", "Apple Watch", "Back Tap", "Siri"],
            "steps": ["Choose from List: " + "; ".join(_care_choices()) + ".",
                      "Text: build the event line below with the chosen action_type.",
                      "Append to File: iCloud Drive/HabitArena/events/iphone.jsonl (Make New Line on)."],
            "event_line": line % ("care_action_logged", '{"id": "<UUID>", "action_type": "workout_or_run"}'),
            "default_params": {"action_type": "workout_or_run"},
        },
        {
            "id": "quick_capture",
            "name": "Quick Capture",
            "description": "Adds a quest to the inbox. Use #tag for the Champion and a date word like tomorrow.",
            "voice_trigger": "Hey Siri, Quick Capture",
            "event_type": "task_created",
            "trigger_modes": ["Home Screen icon", "Lock Screen widget", "Action Button", "Siri"],
            "steps": ["Ask for Input: \"Quest\" (for example: read ch 4 #DL tomorrow).",
                      "Text: build the event line below.",
                      "Append to File: iCloud Drive/HabitArena/events/iphone.jsonl (Make New Line on)."],
            "event_line": line % ("task_created", '{"id": "<UUID>", "capture_text": "read ch 4 #DL tomorrow"}'),
            "default_params": {"title": "New quest", "physical_action": ""},
        },
    ]


SHORTCUT_RECIPES = get_shortcut_recipes()


def simulate_shortcut_event(shortcut_id: str, params: Dict[str, Any], events_dir: Optional[str] = None,
                            device: str = "iphone") -> Dict[str, Any]:
    """Write the same event line a Shortcut on the iPhone would write."""
    now = now_utc()
    rules = load_rules()

    if shortcut_id == "start_match":
        dur = int(params.get("duration_minutes", rules["match"]["default_duration_minutes"]))
        ev = create_event("match_started", {
            "id": params.get("id") or f"m_{uuid.uuid4().hex[:10]}",
            "champion_id": params.get("champion_id"),
            "start_time": now.isoformat(),
            "planned_duration_minutes": dur,
        }, device=device)
    elif shortcut_id == "finish_match":
        dur = int(params.get("duration_minutes", rules["match"]["default_duration_minutes"]))
        ev = create_event("match_finished", {
            "id": params.get("id") or f"m_{uuid.uuid4().hex[:10]}",
            "start_id": params.get("start_id"),
            "champion_id": params.get("champion_id"),
            "start_time": (now - timedelta(minutes=dur)).isoformat(),
            "end_time": now.isoformat(),
            "duration_minutes": dur,
            "outcome": str(params.get("outcome", "progress")).lower(),
            "note": params.get("note", ""),
            "blocker_note": params.get("blocker_note", ""),
            # Display hint only. The Mac ledger decides wins and LP.
            "is_win": dur >= rules["match"]["min_win_minutes"],
        }, device=device)
    elif shortcut_id == "log_care":
        action = params.get("action_type", "workout_or_run")
        key = rules.get("care_aliases", {}).get(action, action)
        ev = create_event("care_action_logged", {
            "id": f"care_{uuid.uuid4().hex[:10]}",
            "action_type": action,
            # Display hint only. The Mac ledger applies caps.
            "cp_earned": rules["care_points"].get(key, 0),
        }, device=device)
    elif shortcut_id == "quick_capture":
        ev = create_event("task_created", {
            "id": f"t_{uuid.uuid4().hex[:10]}",
            "champion_id": params.get("champion_id"),
            "title": params.get("title", "New quest"),
            "size": params.get("size", "small"),
            "due_date": params.get("due_date"),
            "physical_action": params.get("physical_action", ""),
            "is_main_quest": False,
        }, device=device)
    else:
        raise ValueError(f"Unknown shortcut id: {shortcut_id}")

    append_event(ev, device=device, events_dir=events_dir)
    return ev
