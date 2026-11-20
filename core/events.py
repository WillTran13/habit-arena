"""
Event Sourcing Engine for Habit Arena.
Appends events to per-device JSONL files (source of truth).
Rebuilds SQLite state idempotently.
"""

import json
import uuid
from datetime import datetime, timezone
from pathlib import Path
from typing import Dict, Any, List, Optional
import sqlite3

from core.database import init_db, get_db_path
from core.scoring import score_match, calculate_rank, calculate_mastery, load_rules


def get_events_dir(custom_path: Optional[str] = None) -> Path:
    if custom_path:
        p = Path(custom_path)
    else:
        p = Path(__file__).parent.parent / "events"
    p.mkdir(parents=True, exist_ok=True)
    return p


def create_event(
    event_type: str,
    data: Dict[str, Any],
    device: str = "mac",
    event_id: Optional[str] = None,
    timestamp: Optional[str] = None,
) -> Dict[str, Any]:
    """
    Creates a standard event structure.
    All timestamps are in UTC.
    """
    if event_id is None:
        event_id = str(uuid.uuid4())
    if timestamp is None:
        timestamp = datetime.now(timezone.utc).isoformat()

    return {
        "event_id": event_id,
        "device": device,
        "event_type": event_type,
        "timestamp": timestamp,
        "data": data,
    }


def append_event(
    event: Dict[str, Any],
    device: str = "mac",
    events_dir: Optional[str] = None,
) -> Dict[str, Any]:
    """
    Appends an event to the device's event log file.
    """
    e_dir = get_events_dir(events_dir)
    file_path = e_dir / f"{device}.jsonl"

    line = json.dumps(event, ensure_ascii=False)
    with open(file_path, "a", encoding="utf-8") as f:
        f.write(line + "\n")

    return event


def ensure_vitality_champion(conn: sqlite3.Connection):
    """
    Section 4i: Vitality Champion is a fixed champion that cannot be benched or retired.
    """
    with conn:
        row = conn.execute("SELECT id FROM champions WHERE id = 'vitality'").fetchone()
        if not row:
            conn.execute("""
            INSERT INTO champions (
                id, name, role, mode, is_benched, banked_section,
                weekly_goal, default_duration, color, icon, created_at, is_vitality
            ) VALUES (
                'vitality', 'Vitality', 'Health', 'ranked', 0, 'life',
                7, 20, '#50E3C2', 'heart', ?, 1
            )
            """, (datetime.now(timezone.utc).isoformat(),))


def rebuild_database(
    events_dir: Optional[str] = None,
    db_path: Optional[str] = None,
) -> int:
    """
    Rebuilds SQLite database from all device event files (*.jsonl).
    Skips already processed event_ids for idempotence.
    Returns the count of newly processed events.
    """
    e_dir = get_events_dir(events_dir)
    conn = init_db(db_path)
    ensure_vitality_champion(conn)

    # 1. Fetch already processed event IDs
    processed_ids = set()
    cursor = conn.execute("SELECT event_id FROM processed_events")
    for r in cursor.fetchall():
        processed_ids.add(r["event_id"])

    # 2. Collect all raw events from all jsonl files
    raw_events: List[Dict[str, Any]] = []
    for file_path in e_dir.glob("*.jsonl"):
        try:
            with open(file_path, "r", encoding="utf-8") as f:
                for line in f:
                    line = line.strip()
                    if not line:
                        continue
                    try:
                        ev = json.loads(line)
                        if ev.get("event_id") not in processed_ids:
                            raw_events.append(ev)
                    except json.JSONDecodeError:
                        continue
        except Exception:
            continue

    if not raw_events:
        conn.close()
        return 0

    # 3. Sort by timestamp ascending
    raw_events.sort(key=lambda x: x.get("timestamp", ""))

    new_count = 0
    with conn:
        for ev in raw_events:
            ev_id = ev.get("event_id")
            if not ev_id or ev_id in processed_ids:
                continue

            device = ev.get("device", "mac")
            ev_type = ev.get("event_type")
            ts = ev.get("timestamp", datetime.now(timezone.utc).isoformat())
            data = ev.get("data", {})

            # Process event based on type
            if ev_type == "champion_created":
                conn.execute("""
                INSERT OR REPLACE INTO champions (
                    id, name, role, mode, is_benched, banked_section,
                    weekly_goal, default_duration, color, icon, created_at, is_vitality
                ) VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?)
                """, (
                    data.get("id", ev_id),
                    data.get("name", "Untitled Champion"),
                    data.get("role", "Personal"),
                    data.get("mode", "ranked"),
                    1 if data.get("is_benched") else 0,
                    data.get("banked_section", "life"),
                    data.get("weekly_goal", 4),
                    data.get("default_duration", 25),
                    data.get("color", "#C8AA6E"),
                    data.get("icon", "shield"),
                    ts,
                    1 if data.get("is_vitality") else 0,
                ))

            elif ev_type == "champion_updated":
                c_id = data.get("id")
                if c_id:
                    updates = []
                    params = []
                    for key in ["mode", "is_benched", "weekly_goal", "default_duration", "is_retired", "banked_section", "color"]:
                        if key in data:
                            updates.append(f"{key} = ?")
                            params.append(data[key])
                    if updates:
                        params.append(c_id)
                        conn.execute(f"UPDATE champions SET {', '.join(updates)} WHERE id = ?", params)

            elif ev_type == "match_finished":
                conn.execute("""
                INSERT OR REPLACE INTO matches (
                    id, champion_id, start_time, end_time, duration_minutes,
                    outcome, note, blocker_note, lp_earned, is_win, created_at
                ) VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?)
                """, (
                    data.get("id", ev_id),
                    data.get("champion_id"),
                    data.get("start_time", ts),
                    data.get("end_time", ts),
                    data.get("duration_minutes", 0),
                    data.get("outcome", "progress"),
                    data.get("note", ""),
                    data.get("blocker_note", ""),
                    data.get("lp_earned", 0),
                    1 if data.get("is_win") else 0,
                    ts,
                ))

            elif ev_type == "task_created":
                conn.execute("""
                INSERT OR REPLACE INTO tasks (
                    id, champion_id, node_id, title, size, priority,
                    due_date, is_done, is_main_quest, physical_action, created_at
                ) VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?)
                """, (
                    data.get("id", ev_id),
                    data.get("champion_id"),
                    data.get("node_id"),
                    data.get("title", "New Task"),
                    data.get("size", "small"),
                    data.get("priority", 0),
                    data.get("due_date"),
                    0,
                    1 if data.get("is_main_quest") else 0,
                    data.get("physical_action", ""),
                    ts,
                ))

            elif ev_type == "task_completed":
                t_id = data.get("id")
                done_time = data.get("done_at", ts)
                if t_id:
                    conn.execute("UPDATE tasks SET is_done = 1, done_at = ? WHERE id = ?", (done_time, t_id))

            elif ev_type == "care_action_logged":
                conn.execute("""
                INSERT OR REPLACE INTO care_actions (
                    id, action_type, cp_earned, created_at
                ) VALUES (?, ?, ?, ?)
                """, (
                    data.get("id", ev_id),
                    data.get("action_type", "recall_break_finished"),
                    data.get("cp_earned", 2),
                    ts,
                ))

            elif ev_type == "busy_day_marked":
                b_date = data.get("date")
                if b_date:
                    conn.execute("""
                    INSERT OR REPLACE INTO busy_days (date, reason, created_at)
                    VALUES (?, ?, ?)
                    """, (b_date, data.get("reason", ""), ts))

            elif ev_type == "busy_day_removed":
                b_date = data.get("date")
                if b_date:
                    conn.execute("DELETE FROM busy_days WHERE date = ?", (b_date,))

            elif ev_type == "tree_node_created":
                conn.execute("""
                INSERT OR REPLACE INTO tree_nodes (
                    id, champion_id, branch_name, parent_id, title, state, order_index, created_at, done_at
                ) VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?)
                """, (
                    data.get("id", ev_id),
                    data.get("champion_id"),
                    data.get("branch_name", "Core"),
                    data.get("parent_id"),
                    data.get("title", "New Node"),
                    data.get("state", "ready"),
                    data.get("order_index", 0),
                    ts,
                    data.get("done_at")
                ))

            elif ev_type == "tree_node_updated":
                n_id = data.get("id")
                if n_id:
                    updates = []
                    params = []
                    for key in ["state", "done_at", "title", "branch_name"]:
                        if key in data:
                            updates.append(f"{key} = ?")
                            params.append(data[key])
                    if updates:
                        params.append(n_id)
                        conn.execute(f"UPDATE tree_nodes SET {', '.join(updates)} WHERE id = ?", params)

            elif ev_type == "settings_updated":
                for k, v in data.items():
                    conn.execute("INSERT OR REPLACE INTO settings (key, value, updated_at) VALUES (?, ?, ?)", (k, str(v), ts))

            elif ev_type == "shutdown_note_saved":
                note_text = data.get("note", "")
                conn.execute("INSERT OR REPLACE INTO settings (key, value, updated_at) VALUES ('last_shutdown_note', ?, ?)", (note_text, ts))
                # Also log +5 CP care action (section 4i)
                conn.execute("""
                INSERT OR REPLACE INTO care_actions (id, action_type, cp_earned, created_at)
                VALUES (?, 'shutdown_note', 5, ?)
                """, (f"care_shutdown_{ev_id}", ts))

            elif ev_type == "deadline_created":
                conn.execute("""
                INSERT OR REPLACE INTO deadlines (
                    id, champion_id, title, due_date, size, estimate_matches, next_action, created_at
                ) VALUES (?, ?, ?, ?, ?, ?, ?, ?)
                """, (
                    data.get("id", ev_id),
                    data.get("champion_id"),
                    data.get("title", ""),
                    data.get("due_date", ""),
                    data.get("size", "medium"),
                    data.get("estimate_matches", 6),
                    data.get("next_action", ""),
                    ts,
                ))

            elif ev_type == "deadline_completed":
                d_id = data.get("id")
                if d_id:
                    conn.execute("UPDATE deadlines SET is_done = 1 WHERE id = ?", (d_id,))

            elif ev_type == "clash_started":
                conn.execute("""
                INSERT OR REPLACE INTO clashes (
                    id, champion_id, deadline_id, start_date, end_date, is_active, is_victorious, created_at
                ) VALUES (?, ?, ?, ?, ?, 1, 0, ?)
                """, (
                    data.get("id", ev_id),
                    data.get("champion_id"),
                    data.get("deadline_id"),
                    data.get("start_date", ts[:10]),
                    data.get("end_date"),
                    ts,
                ))

            elif ev_type == "clash_finished":
                c_id = data.get("id")
                is_vic = 1 if data.get("is_victorious") else 0
                if c_id:
                    conn.execute("UPDATE clashes SET is_active = 0, is_victorious = ? WHERE id = ?", (is_vic, c_id))

            elif ev_type == "checkup_completed":
                conn.execute("""
                INSERT OR REPLACE INTO checkups (
                    id, week_start, worked_note, blocked_note, change_note, prev_change_helped, created_at
                ) VALUES (?, ?, ?, ?, ?, ?, ?)
                """, (
                    data.get("id", ev_id),
                    data.get("week_start", ts[:10]),
                    data.get("worked_note", ""),
                    data.get("blocked_note", ""),
                    data.get("change_note", ""),
                    data.get("prev_change_helped", "yes"),
                    ts,
                ))

            # Mark processed
            conn.execute("""
            INSERT INTO processed_events (event_id, device, event_type, timestamp)
            VALUES (?, ?, ?, ?)
            """, (ev_id, device, ev_type, ts))
            processed_ids.add(ev_id)
            new_count += 1

    conn.close()

    if new_count > 0:
        try:
            from core.sync import export_summary_json
            export_summary_json(db_path=db_path)
        except Exception:
            pass

    return new_count
