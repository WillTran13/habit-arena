"""
Skill Tree and Task Management Engine for Habit Arena.
Handles node hierarchies, unlocking, WIP limit of 1, and quick-add parsing.
"""

import re
from datetime import datetime, timezone, timedelta
from typing import Dict, Any, List, Optional, Tuple
import sqlite3

from core.database import init_db
from core.events import create_event, append_event, rebuild_database
from core.scoring import load_rules


def can_set_in_progress(db_path: Optional[str] = None) -> Tuple[bool, Optional[str]]:
    """
    Section 4g: WIP limit of 1: only 1 quest/node can be In Progress at a time.
    """
    conn = init_db(db_path)
    in_prog_node = conn.execute("SELECT id, title FROM tree_nodes WHERE state = 'in_progress'").fetchone()
    if in_prog_node:
        conn.close()
        return False, f"Node: {in_prog_node['title']}"

    in_prog_task = conn.execute("SELECT id, title FROM tasks WHERE is_done = 0 AND priority = 999").fetchone()
    if in_prog_task:
        conn.close()
        return False, f"Task: {in_prog_task['title']}"

    conn.close()
    return True, None


def update_node_state(
    node_id: str,
    new_state: str,
    events_dir: Optional[str] = None,
    db_path: Optional[str] = None
) -> Dict[str, Any]:
    """
    Updates the state of a skill tree node.
    - If transitioning to 'in_progress', enforces WIP limit of 1.
    - If transitioning to 'done', awards +40 LP bonus to the champion
      and automatically unlocks dependent child nodes (locked -> ready).
    """
    conn = init_db(db_path)
    node = conn.execute("SELECT * FROM tree_nodes WHERE id = ?", (node_id,)).fetchone()
    if not node:
        conn.close()
        return {"success": False, "error": "Node not found"}

    cid = node["champion_id"]
    prev_state = node["state"]

    if new_state == "in_progress" and prev_state != "in_progress":
        allowed, current_wip = can_set_in_progress(db_path)
        if not allowed:
            conn.close()
            return {"success": False, "error": f"WIP limit reached: {current_wip} is already in progress"}

    rules = load_rules()
    node_bonus = rules["scoring"]["node_completed_bonus_lp"]
    lp_awarded = 0
    unlocked_ids = []

    now_iso = datetime.now(timezone.utc).isoformat()

    # 1. Update this node
    ev_update = create_event("tree_node_updated", {
        "id": node_id,
        "champion_id": cid,
        "state": new_state,
        "done_at": now_iso if new_state == "done" else None
    }, device="mac")
    append_event(ev_update, device="mac", events_dir=events_dir)

    # 2. If node is done, award bonus and unlock children
    if new_state == "done" and prev_state != "done":
        lp_awarded = node_bonus
        # Log node bonus as a match/win event
        m_ev = create_event("match_finished", {
            "id": f"node_bonus_{node_id}",
            "champion_id": cid,
            "start_time": now_iso,
            "end_time": now_iso,
            "duration_minutes": 10,
            "outcome": "shipped",
            "note": f"Completed skill tree node: {node['title']}",
            "lp_earned": node_bonus,
            "is_win": True
        }, device="mac")
        append_event(m_ev, device="mac", events_dir=events_dir)

        # Unlock dependent children
        children = conn.execute("SELECT id FROM tree_nodes WHERE parent_id = ? AND state = 'locked'", (node_id,)).fetchall()
        for child in children:
            child_id = child["id"]
            unlocked_ids.append(child_id)
            ev_unlock = create_event("tree_node_updated", {
                "id": child_id,
                "champion_id": cid,
                "state": "ready"
            }, device="mac")
            append_event(ev_unlock, device="mac", events_dir=events_dir)

    conn.close()
    rebuild_database(events_dir=events_dir, db_path=db_path)

    return {
        "success": True,
        "new_state": new_state,
        "lp_awarded": lp_awarded,
        "unlocked_node_ids": unlocked_ids
    }


def parse_quick_capture(text: str, champions_list: List[Dict[str, Any]]) -> Dict[str, Any]:
    """
    Parses natural input for fast capture (Section 4e):
    e.g. 'read ch 4 #DL tomorrow'
    - Extracts #tag
    - Matches tag with champion name/id/initials
    - Extracts date hint ('tomorrow', 'today', 'next week')
    - Returns cleaned title and target champion
    """
    raw = text.strip()
    tag_match = re.search(r'#([A-Za-z0-9_-]+)', raw)

    target_champ_id = None
    if tag_match:
        tag = tag_match.group(1).lower()
        # Find matching champion
        for c in champions_list:
            c_name = c["name"].lower()
            c_id = c["id"].lower()
            # Check initials (e.g. "dl" for "Deep Learning")
            words = c_name.split()
            initials = "".join(w[0] for w in words if w)
            if tag == c_id or tag in c_name or tag == initials:
                target_champ_id = c["id"]
                break

        # Remove the tag from text
        raw = re.sub(r'#([A-Za-z0-9_-]+)', '', raw).strip()

    if not target_champ_id and champions_list:
        target_champ_id = champions_list[0]["id"]

    # Extract date hint
    date_hint = None
    for kw in ["tomorrow", "today", "tonight", "next week", "monday", "friday"]:
        if re.search(rf'\b{kw}\b', raw, re.IGNORECASE):
            date_hint = kw
            raw = re.sub(rf'\b{kw}\b', '', raw, flags=re.IGNORECASE).strip()
            break

    # Clean double spaces
    clean_title = re.sub(r'\s+', ' ', raw).strip()

    return {
        "title": clean_title,
        "champion_id": target_champ_id,
        "due_date_hint": date_hint,
        "size": "small"
    }
