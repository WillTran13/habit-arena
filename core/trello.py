"""
Trello Integration Helper for Habit Arena.
Implements Section 4g item 3 and Section 4q:
"Trello stays the home for deadlines. The app tracks matches.
Optional: import cards from the Trello In Progress list as quests through the Trello API."

Uses standard library urllib.request (zero external dependencies).
Supports offline mocking and graceful error handling.
"""

import json
import uuid
import urllib.request
import urllib.parse
from typing import Dict, Any, List, Optional
import sqlite3

from core.database import init_db
from core.events import create_event, append_event, rebuild_database


def parse_trello_card_to_quest(
    card: Dict[str, Any],
    default_champion_id: str = "vitality"
) -> Dict[str, Any]:
    """
    Parses a Trello card dictionary into a Habit Arena quest event data structure.
    Extracts due date, landing strip action (if preceded by ->), and clean title.
    """
    card_id = card.get("id", str(uuid.uuid4()))
    name = card.get("name", "Untitled Trello Card").strip()
    desc = card.get("desc", "").strip()
    due = card.get("due")

    # Due date format: YYYY-MM-DD
    due_date = None
    if due:
        due_date = due.split("T")[0]

    # Look for physical landing strip action in description
    physical_action = ""
    for line in desc.splitlines():
        line = line.strip()
        if line.startswith("->") or line.startswith("→"):
            physical_action = line.lstrip("->→ ").strip()
            break

    # Determine size from estimate brackets [2], [6], [12] if present in title
    size = 1
    if "[small]" in name.lower() or "[2]" in name:
        size = 2
    elif "[medium]" in name.lower() or "[6]" in name:
        size = 6
    elif "[large]" in name.lower() or "[12]" in name:
        size = 12

    return {
        "id": f"trello_{card_id}",
        "champion_id": default_champion_id,
        "title": name,
        "size": size,
        "priority": "high" if due_date else "normal",
        "due_date": due_date,
        "physical_action": physical_action,
        "is_main_quest": False,
        "trello_id": card_id,
        "trello_url": card.get("url", "")
    }


def fetch_trello_in_progress_cards(
    api_key: str,
    token: str,
    list_id: str,
    timeout_sec: int = 5
) -> List[Dict[str, Any]]:
    """
    Fetches cards from a Trello list using urllib.request.
    Returns empty list if offline or unauthorized.
    """
    if not api_key or not token or not list_id:
        return []

    url = f"https://api.trello.com/1/lists/{list_id}/cards?key={api_key}&token={token}&fields=id,name,desc,due,labels,url"
    req = urllib.request.Request(url, headers={"User-Agent": "HabitArena/1.0"})

    try:
        with urllib.request.urlopen(req, timeout=timeout_sec) as resp:
            if resp.status == 200:
                body = resp.read().decode("utf-8")
                return json.loads(body)
    except Exception:
        # Graceful offline fallback
        return []

    return []


def import_trello_cards(
    cards: List[Dict[str, Any]],
    default_champion_id: str = "vitality",
    events_dir: Optional[str] = None,
    db_path: Optional[str] = None
) -> Dict[str, Any]:
    """
    Imports fetched Trello cards as quest events into Habit Arena.
    Skips cards that have already been imported (checked via id in tasks table).
    """
    conn = init_db(db_path)
    existing_tasks = set()
    cursor = conn.execute("SELECT id FROM tasks")
    for r in cursor.fetchall():
        existing_tasks.add(r["id"])
    conn.close()

    imported = []
    for c in cards:
        quest = parse_trello_card_to_quest(c, default_champion_id=default_champion_id)
        if quest["id"] not in existing_tasks:
            ev = create_event("task_created", quest, device="mac")
            append_event(ev, device="mac", events_dir=events_dir)
            imported.append(quest)

    if imported:
        rebuild_database(events_dir=events_dir, db_path=db_path)

    return {
        "success": True,
        "imported_count": len(imported),
        "imported_cards": [q["title"] for q in imported]
    }
