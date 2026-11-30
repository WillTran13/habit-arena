"""
Event sourcing engine for Habit Arena (section 4n).

Each device appends events to its own file: events/<device>.jsonl.
rebuild_database() replays new events into SQLite (skipping event ids it
has seen), then recomputes the LP ledger. Point values inside events are
never trusted: core/ledger.py computes every point from the facts.
"""

import json
import os
import threading
import uuid
from contextlib import contextmanager
from datetime import datetime, timezone, timedelta
from pathlib import Path
from typing import Dict, Any, List, Optional
import sqlite3

from core import paths
from core.clock import now_utc, parse_ts, parse_local, utc_iso
from core.database import init_db, get_db_path, reset_derived
from core.horizon import parse_end_date
from core.scoring import load_rules

TRACKED_CHAMPION_KEYS = ["weekly_goal", "mode", "is_benched", "is_retired", "rank_preset", "end_date"]
UPDATABLE_CHAMPION_KEYS = ["name", "role", "icon", "color", "mode", "is_benched", "weekly_goal",
                           "default_duration", "is_retired", "banked_section", "rank_preset", "parallel_branches",
                           "end_date"]
RANK_PRESETS = ("light", "standard", "intense")
NODE_SIZES = ("small", "medium", "large")


def _preset(v: Any) -> str:
    """A rank preset name (rank revamp); anything else is Standard."""
    text = str(v).strip().lower() if v is not None else ""
    return text if text in RANK_PRESETS else "standard"


def _end_date(v: Any) -> str:
    """A Target End Date as 'YYYY-MM-DD', or '' for none (a horizon, core/horizon.py)."""
    d = parse_end_date(v)
    return d.isoformat() if d else ""


def _node_size(v: Any) -> str:
    text = str(v).strip().lower() if v is not None else ""
    return text if text in NODE_SIZES else "medium"


def _stretch_goal(v: Any, rules: Dict[str, Any]) -> Optional[str]:
    if v is None or isinstance(v, (dict, list)):
        return None
    text = " ".join(str(v).split())
    return text[: int(rules.get("rank", {}).get("stretch_goal_max", 120))] or None


def _stretch_result(v: Any) -> Optional[str]:
    text = str(v).strip().lower() if isinstance(v, str) else ""
    return text if text in ("hit", "missed") else None
UPDATABLE_TASK_KEYS = ["title", "champion_id", "size", "due_date", "physical_action", "priority",
                       "node_id", "is_archived"]


def get_events_dir(custom_path: Optional[str] = None) -> Path:
    if custom_path:
        p = Path(custom_path)
        p.mkdir(parents=True, exist_ok=True)
        return p
    return paths.events_dir()


# ── The writer lock (docs/SWIFT_TRANSITION.md, section 9) ─────────────────
WRITER_FILE = ".writer"
READ_ONLY_MESSAGE = "Read-only: the other app is active."


class WriteRefused(Exception):
    """events/.writer names another app, so this one only reads."""

    def __init__(self, message: str = READ_ONLY_MESSAGE):
        super().__init__(message)


def writer_lock_owner(events_dir: Optional[str] = None) -> Optional[str]:
    """The app the lock names ("python" or "swift"), or None when there is no readable name."""
    try:
        data = json.loads((get_events_dir(events_dir) / WRITER_FILE).read_text(encoding="utf-8"))
    except (OSError, ValueError):
        return None
    app = data.get("app") if isinstance(data, dict) else None
    return app if isinstance(app, str) else None


def can_write(events_dir: Optional[str] = None) -> bool:
    """Python writes with no lock file (as before the switch) or a lock that names python.
    A lock file that exists but can't be read is never a yes."""
    if not (get_events_dir(events_dir) / WRITER_FILE).exists():
        return True
    return writer_lock_owner(events_dir) == "python"


def require_writer(events_dir: Optional[str] = None) -> None:
    if not can_write(events_dir):
        raise WriteRefused()


def new_id(prefix: str) -> str:
    """Short unique id, readable in the event log, for example "m_1a2b3c4d5e"."""
    return f"{prefix}_{uuid.uuid4().hex[:10]}"


# ── User actions (Undo) ─────────────────────────────────────────────────
# One user action (one click) can write several events, for example the
# Weekly Checkup. Every event written inside user_action() carries the same
# action_id, and one "action_logged" event describes the action. Undo writes
# "action_undone"; the replay then skips every event of that action.
_ACTION = threading.local()

# Appends to a device's file and copies of that file to iCloud take turns (core/sync.py), so a log
# written during a copy is never left out of the copy while the copy takes the file's new time.
APPEND_LOCK = threading.Lock()
META_EVENT_TYPES = {"action_logged", "action_undone", "action_restored"}


class ActionContext:
    def __init__(self, kind: str, variables: Dict[str, Any]):
        self.id = new_id("act")
        self.kind = kind
        self.vars = dict(variables)
        self.events = 0
        self.first_at: Optional[str] = None

    def info(self) -> Dict[str, Any]:
        return {"id": self.id, "kind": self.kind, "vars": self.vars}


@contextmanager
def user_action(kind: str, device: str = "mac", events_dir: Optional[str] = None, **variables):
    """Group the events written inside this block into one undoable action."""
    ctx = ActionContext(kind, variables)
    previous = getattr(_ACTION, "current", None)
    _ACTION.current = ctx
    try:
        yield ctx
    finally:
        _ACTION.current = previous
    if ctx.events:
        append_event(create_event("action_logged", {"id": ctx.id, "kind": ctx.kind, "vars": ctx.vars,
                                                    "at": ctx.first_at}, device=device),
                     device=device, events_dir=events_dir)


def set_action_vars(**variables) -> None:
    """Add details to the current action's label (a quest title, a name)."""
    ctx = getattr(_ACTION, "current", None)
    if ctx is not None:
        ctx.vars.update({k: v for k, v in variables.items() if v is not None})


def action_key(ev: Dict[str, Any]) -> str:
    """The action an event belongs to; a phone event is its own action."""
    return ev.get("action_id") or ev.get("event_id")


def create_event(
    event_type: str,
    data: Dict[str, Any],
    device: str = "mac",
    event_id: Optional[str] = None,
    timestamp: Optional[str] = None,
) -> Dict[str, Any]:
    """One event: unique id, device, UTC timestamp, type, and data."""
    ev = {
        "event_id": event_id or str(uuid.uuid4()),
        "device": device,
        "event_type": event_type,
        "timestamp": timestamp or now_utc().isoformat(),
        "data": data,
    }
    ctx = getattr(_ACTION, "current", None)
    if ctx is not None and event_type not in META_EVENT_TYPES:
        ev["action_id"] = ctx.id
        ctx.events += 1
        ctx.first_at = ctx.first_at or ev["timestamp"]
    return ev


def append_event(
    event: Dict[str, Any],
    device: str = "mac",
    events_dir: Optional[str] = None,
) -> Dict[str, Any]:
    """Append one event to this device's own file. Devices never share a file.
    Refused (WriteRefused) when the writer lock names another app."""
    require_writer(events_dir)
    file_path = get_events_dir(events_dir) / f"{device}.jsonl"
    line = (json.dumps(event, ensure_ascii=False) + "\n").encode("utf-8")
    with APPEND_LOCK:
        # A line cut short (a crash mid-write, a half-synced copy) has no newline at the end.
        # Start on a fresh line, or the new event joins the broken one and both are lost (as Swift).
        try:
            with open(file_path, "rb") as r:
                r.seek(0, os.SEEK_END)
                if r.tell() > 0:
                    r.seek(-1, os.SEEK_END)
                    if r.read(1) != b"\n":
                        line = b"\n" + line
        except FileNotFoundError:
            pass
        with open(file_path, "ab") as f:
            f.write(line)
            f.flush()
            os.fsync(f.fileno())   # on disk before the action counts as done (as Swift)
    return event


def log_event(event_type: str, data: Dict[str, Any], device: str = "mac",
              events_dir: Optional[str] = None, db_path: Optional[str] = None,
              rebuild: bool = True) -> Dict[str, Any]:
    """Create, append, and (by default) apply one event."""
    ev = create_event(event_type, data, device=device)
    append_event(ev, device=device, events_dir=events_dir)
    if rebuild:
        rebuild_database(events_dir=events_dir, db_path=db_path)
    return ev


def ensure_vitality_champion(conn: sqlite3.Connection, created_at: Optional[str] = None):
    """Section 4i: Vitality is a fixed Champion. It cannot be benched or retired."""
    with conn:
        row = conn.execute("SELECT id FROM champions WHERE id = 'vitality'").fetchone()
        if not row:
            when = created_at or now_utc().isoformat()
            conn.execute("""
            INSERT INTO champions (
                id, name, role, mode, is_benched, banked_section,
                weekly_goal, default_duration, color, icon, created_at, is_vitality
            ) VALUES ('vitality', 'Vitality', 'Health', 'ranked', 0, 'life', 1, 20, '#8FB89A', 'leaf', ?, 1)
            """, (when,))


def _record_champion_history(conn, cid: str, data: Dict[str, Any], ts: str, keys: List[str]):
    for key in keys:
        if key in data:
            conn.execute(
                "INSERT INTO champion_history (champion_id, key, value, effective_at) VALUES (?, ?, ?, ?)",
                (cid, key, str(data[key]), ts))


PRIORITY_WORDS = {"high": 2, "urgent": 3, "normal": 1, "medium": 1, "low": 0}
SIZE_WORDS = {"1": "small", "s": "small", "small": "small", "2": "medium", "3": "medium", "m": "medium",
              "medium": "medium", "l": "large", "large": "large"}


def _int(v: Any, default: int = 0) -> int:
    """Lenient integer: numbers, numeric strings, or priority words (high, normal, low)."""
    if v is None or v == "":
        return default
    if isinstance(v, bool):
        return int(v)
    if isinstance(v, (int, float)):
        return int(v)
    text = str(v).strip().lower()
    if text in PRIORITY_WORDS:
        return PRIORITY_WORDS[text]
    try:
        return int(float(text))
    except ValueError:
        return default


def _size(v: Any) -> str:
    text = str(v).strip().lower() if v is not None else "small"
    if text in SIZE_WORDS:
        return SIZE_WORDS[text]
    n = _int(text, 1)
    return "small" if n <= 1 else "medium" if n <= 3 else "large"


def _bool_int(v: Any) -> int:
    if isinstance(v, str):
        return 1 if v.strip().lower() in ("1", "true", "yes") else 0
    return 1 if v else 0


def _apply_event(conn: sqlite3.Connection, ev: Dict[str, Any], rules: Dict[str, Any]):
    ev_id = ev.get("event_id")
    device = ev.get("device", "mac")
    ev_type = ev.get("event_type")
    ts = ev.get("timestamp") or now_utc().isoformat()
    data = ev.get("data", {}) or {}

    if ev_type == "champion_created":
        cid = data.get("id", ev_id)
        conn.execute("""
        INSERT OR REPLACE INTO champions (
            id, name, role, mode, is_benched, banked_section,
            weekly_goal, default_duration, color, icon, created_at, is_vitality, rank_preset, parallel_branches,
            end_date
        ) VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?)
        """, (
            cid,
            data.get("name", "Untitled Champion"),
            data.get("role", "Personal"),
            data.get("mode", "ranked"),
            _bool_int(data.get("is_benched")),
            data.get("banked_section", "life"),
            _int(data.get("weekly_goal"), 4),
            _int(data.get("default_duration"), rules["match"]["default_duration_minutes"]),
            data.get("color", "#C8AA6E"),
            data.get("icon", "shield"),
            ts,
            _bool_int(data.get("is_vitality")),
            _preset(data.get("rank_preset")),
            _bool_int(data.get("parallel_branches")),
            _end_date(data.get("end_date")),
        ))
        hist = {"weekly_goal": _int(data.get("weekly_goal"), 4), "mode": data.get("mode", "ranked"),
                "is_benched": _bool_int(data.get("is_benched")), "is_retired": 0,
                "rank_preset": _preset(data.get("rank_preset")), "end_date": _end_date(data.get("end_date"))}
        _record_champion_history(conn, cid, hist, ts, TRACKED_CHAMPION_KEYS)

    elif ev_type == "champion_updated":
        cid = data.get("id")
        if cid:
            if cid == "vitality":
                # Vitality cannot be benched or retired (section 4i).
                data = {k: v for k, v in data.items() if k not in ("is_benched", "is_retired", "mode")}
            updates, params = [], []
            for key in UPDATABLE_CHAMPION_KEYS:
                if key in data:
                    value = data[key]
                    if key in ("is_benched", "is_retired", "parallel_branches"):
                        value = _bool_int(value)
                    elif key in ("weekly_goal", "default_duration"):
                        value = _int(value, 1)
                    elif key == "rank_preset":
                        value = _preset(value)
                    elif key == "end_date":
                        value = _end_date(value)
                    updates.append(f"{key} = ?")
                    params.append(value)
            if updates:
                params.append(cid)
                conn.execute(f"UPDATE champions SET {', '.join(updates)} WHERE id = ?", params)
                tracked = {k: (_bool_int(data[k]) if k in ("is_benched", "is_retired")
                               else _preset(data[k]) if k == "rank_preset"
                               else _end_date(data[k]) if k == "end_date" else data[k])
                           for k in TRACKED_CHAMPION_KEYS if k in data}
                _record_champion_history(conn, cid, tracked, ts, TRACKED_CHAMPION_KEYS)

    elif ev_type == "match_started":
        mid = data.get("id", ev_id)
        conn.execute("""
        INSERT OR REPLACE INTO active_matches (
            id, champion_id, task_id, deadline_id, start_time, planned_minutes, is_warmup, energy, device, created_at,
            stretch, stretch_goal
        ) VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?)
        """, (
            mid, data.get("champion_id"), data.get("task_id"), data.get("deadline_id"),
            data.get("start_time", ts),
            _int(data.get("planned_duration_minutes", data.get("planned_minutes")),
                 rules["match"]["default_duration_minutes"]),
            _bool_int(data.get("is_warmup")), data.get("energy"), device, ts,
            _bool_int(data.get("stretch")), _stretch_goal(data.get("stretch_goal"), rules),
        ))

    elif ev_type == "match_canceled":
        conn.execute("DELETE FROM active_matches WHERE id = ?", (data.get("id"),))

    elif ev_type == "match_finished":
        mid = data.get("id", ev_id)
        start = data.get("start_time")
        end = data.get("end_time", ts)
        duration = data.get("duration_minutes")
        if duration is None:
            s_dt, e_dt = parse_ts(start), parse_ts(end)
            duration = int((e_dt - s_dt).total_seconds() // 60) if s_dt and e_dt else 0
        if not start:
            e_dt = parse_ts(end) or now_utc()
            start = (e_dt - timedelta(minutes=int(duration))).isoformat()
        duration = _int(duration, 0)
        if abs(duration) > 5_000_000_000:
            # Longer than the calendar: an odd line (as Swift). Two of them stored would overflow
            # every SUM of minutes and stop the state read.
            raise ValueError("date value out of range")
        conn.execute("""
        INSERT OR REPLACE INTO matches (
            id, champion_id, start_time, end_time, duration_minutes, planned_minutes,
            outcome, note, blocker_note, task_id, deadline_id, is_warmup, energy, device,
            lp_earned, is_win, created_at, stretch, stretch_goal, stretch_result
        ) VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, 0, 0, ?, ?, ?, ?)
        """, (
            mid, data.get("champion_id"), start, end, int(duration),
            data.get("planned_minutes"), (data.get("outcome") or "progress").lower(),
            data.get("note", ""), data.get("blocker_note", ""), data.get("task_id"),
            data.get("deadline_id"), _bool_int(data.get("is_warmup")), data.get("energy"), device, ts,
            _bool_int(data.get("stretch")), _stretch_goal(data.get("stretch_goal"), rules),
            _stretch_result(data.get("stretch_result")) if _bool_int(data.get("stretch")) else None,
        ))
        # A finished match closes the active match with the same id (or the
        # start id the phone sent along).
        conn.execute("DELETE FROM active_matches WHERE id = ? OR id = ?", (mid, data.get("start_id")))

    elif ev_type == "task_created":
        if not data.get("title") and data.get("capture_text"):
            # The iPhone Quick Capture sends raw text; parse it like the Mac bar does.
            from core.tree import parse_quick_capture
            from core.streaks import to_logical_day
            champs = [dict(r) for r in conn.execute(
                "SELECT id, name, is_vitality, is_benched FROM champions WHERE is_retired = 0 "
                "ORDER BY is_vitality ASC, is_benched ASC, created_at ASC")]
            ev_dt = parse_ts(ts) or now_utc()
            parsed = parse_quick_capture(data["capture_text"], champs, today=to_logical_day(ev_dt))
            data = {**data, "title": parsed["title"] or data["capture_text"],
                    "champion_id": data.get("champion_id") or parsed["champion_id"],
                    "due_date": data.get("due_date") or parsed["due_date"], "size": parsed["size"]}
        if not data.get("champion_id"):
            row = conn.execute("SELECT id FROM champions WHERE is_retired = 0 ORDER BY is_vitality ASC, "
                               "is_benched ASC, created_at ASC LIMIT 1").fetchone()
            data = {**data, "champion_id": row["id"] if row else "vitality"}
        conn.execute("""
        INSERT OR REPLACE INTO tasks (
            id, champion_id, node_id, title, size, priority,
            due_date, is_done, is_main_quest, physical_action, created_at
        ) VALUES (?, ?, ?, ?, ?, ?, ?, 0, ?, ?, ?)
        """, (
            data.get("id", ev_id), data.get("champion_id"), data.get("node_id"),
            data.get("title", "New quest"), _size(data.get("size", "small")), _int(data.get("priority"), 0),
            data.get("due_date"), _bool_int(data.get("is_main_quest")), data.get("physical_action", ""), ts,
        ))
        if _bool_int(data.get("is_main_quest")):
            conn.execute("UPDATE tasks SET is_main_quest = 0 WHERE id != ?", (data.get("id", ev_id),))

    elif ev_type == "task_updated":
        tid = data.get("id")
        if tid:
            updates, params = [], []
            for key in UPDATABLE_TASK_KEYS:
                if key in data:
                    updates.append(f"{key} = ?")
                    params.append(_bool_int(data[key]) if key == "is_archived" else data[key])
            if updates:
                params.append(tid)
                conn.execute(f"UPDATE tasks SET {', '.join(updates)} WHERE id = ?", params)

    elif ev_type == "main_quest_set":
        tid = data.get("id")
        conn.execute("UPDATE tasks SET is_main_quest = 0")
        if tid:
            conn.execute("UPDATE tasks SET is_main_quest = 1 WHERE id = ?", (tid,))

    elif ev_type == "task_completed":
        tid = data.get("id")
        if tid:
            conn.execute("UPDATE tasks SET is_done = 1, done_at = ?, is_main_quest = 0 WHERE id = ?",
                         (data.get("done_at", ts), tid))

    elif ev_type == "task_reopened":
        conn.execute("UPDATE tasks SET is_done = 0, done_at = NULL WHERE id = ?", (data.get("id"),))

    elif ev_type == "care_action_logged":
        conn.execute("""
        INSERT OR REPLACE INTO care_actions (id, action_type, base_cp, cp_earned, device, created_at)
        VALUES (?, ?, ?, 0, ?, ?)
        """, (
            data.get("id", ev_id), data.get("action_type", "recall_break_finished"),
            int(data.get("base_cp", data.get("cp_earned", 0)) or 0), device, data.get("at", ts),
        ))

    elif ev_type == "shield_granted":
        conn.execute("INSERT OR REPLACE INTO shield_grants (id, reason, granted_at) VALUES (?, ?, ?)",
                     (data.get("id", ev_id), data.get("reason", ""), ts))

    elif ev_type == "busy_day_marked":
        if data.get("date"):
            conn.execute("INSERT OR REPLACE INTO busy_days (date, reason, created_at) VALUES (?, ?, ?)",
                         (data["date"], data.get("reason", ""), ts))

    elif ev_type == "busy_day_removed":
        if data.get("date"):
            conn.execute("DELETE FROM busy_days WHERE date = ?", (data["date"],))

    elif ev_type == "tree_node_created":
        conn.execute("""
        INSERT OR REPLACE INTO tree_nodes (
            id, champion_id, branch_name, parent_id, title, state, order_index, created_at, done_at, size
        ) VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?)
        """, (
            data.get("id", ev_id), data.get("champion_id"), data.get("branch_name", "Core"),
            data.get("parent_id"), data.get("title", "New node"), data.get("state", "ready"),
            _int(data.get("order_index"), 0), ts, data.get("done_at"), _node_size(data.get("size")),
        ))

    elif ev_type == "tree_node_updated":
        nid = data.get("id")
        if nid:
            updates, params = [], []
            for key in ["state", "done_at", "title", "branch_name", "parent_id", "order_index", "size"]:
                if key in data:
                    updates.append(f"{key} = ?")
                    params.append(_node_size(data[key]) if key == "size" else data[key])
            if updates:
                params.append(nid)
                conn.execute(f"UPDATE tree_nodes SET {', '.join(updates)} WHERE id = ?", params)

    elif ev_type == "settings_updated":
        for k, v in data.items():
            value = v if isinstance(v, str) else json.dumps(v) if isinstance(v, (dict, list)) else str(v)
            conn.execute("INSERT OR REPLACE INTO settings (key, value, updated_at) VALUES (?, ?, ?)", (k, value, ts))
            conn.execute("INSERT INTO settings_history (key, value, effective_at) VALUES (?, ?, ?)", (k, value, ts))

    elif ev_type == "shutdown_note_saved":
        conn.execute("INSERT OR REPLACE INTO settings (key, value, updated_at) VALUES ('last_shutdown_note', ?, ?)",
                     (data.get("note", ""), ts))
        conn.execute("INSERT OR REPLACE INTO settings (key, value, updated_at) VALUES ('last_shutdown_at', ?, ?)",
                     (ts, ts))
        conn.execute("""
        INSERT OR REPLACE INTO care_actions (id, action_type, base_cp, cp_earned, device, created_at)
        VALUES (?, 'shutdown_note', ?, 0, ?, ?)
        """, (f"care_shutdown_{ev_id}", int(rules["care_points"].get("shutdown_note", 5)), device, ts))

    elif ev_type == "wish_added":
        conn.execute("""INSERT OR REPLACE INTO wishes (id, name, price, note, created_at) VALUES (?, ?, ?, ?, ?)""",
                     (data.get("id", ev_id), data.get("name", ""), _int(data.get("price"), 1), data.get("note", ""), ts))

    elif ev_type == "wish_updated":
        wid = data.get("id")
        sets = [(k, data[k]) for k in ("name", "price", "note") if k in data]
        if wid and sets:
            conn.execute(f"UPDATE wishes SET {', '.join(k + ' = ?' for k, _ in sets)} WHERE id = ? AND claimed_at IS NULL",
                         [v for _, v in sets] + [wid])

    elif ev_type == "wish_removed":
        if data.get("id"):
            conn.execute("UPDATE wishes SET removed = 1 WHERE id = ?", (data["id"],))

    elif ev_type == "wish_claimed":
        if data.get("id"):
            if abs(_int(data.get("price"), 0)) > 5_000_000_000:
                raise ValueError("number out of range")  # two such prices would overflow the Embers sum (as Swift)
            conn.execute("UPDATE wishes SET claimed_at = ?, claimed_price = ? WHERE id = ? AND claimed_at IS NULL",
                         (ts, _int(data.get("price"), 0), data["id"]))

    elif ev_type == "project_funded":
        if abs(_int(data.get("amount"), 0)) > 5_000_000_000:
            raise ValueError("number out of range")  # two such amounts would overflow the Embers sum (as Swift)
        if data.get("project_id") and _int(data.get("amount"), 0) > 0:
            conn.execute("INSERT OR REPLACE INTO project_funds (id, project_id, amount, created_at) VALUES (?, ?, ?, ?)",
                         (data.get("id", ev_id), data["project_id"], _int(data["amount"], 0), ts))

    elif ev_type == "backup_confirmed":
        # A Time Machine backup you confirmed (Revision 6, D3). Its Ember reward is computed in core/shop.py.
        from core.streaks import to_logical_day
        day = str(data.get("backup_date") or "")[:10] or to_logical_day(parse_ts(ts) or now_utc()).isoformat()
        conn.execute("INSERT OR REPLACE INTO backup_checks (id, confirmed_at, backup_date, detected) VALUES (?, ?, ?, ?)",
                     (data.get("id", ev_id), ts, day, _bool_int(data.get("detected"))))

    elif ev_type == "deadline_created":
        conn.execute("""
        INSERT OR REPLACE INTO deadlines (
            id, champion_id, title, due_date, size, estimate_matches, next_action, created_at
        ) VALUES (?, ?, ?, ?, ?, ?, ?, ?)
        """, (
            data.get("id", ev_id), data.get("champion_id"), data.get("title", ""), data.get("due_date", ""),
            data.get("size", "medium"), _int(data.get("estimate_matches"), 6) or 6, data.get("next_action", ""), ts,
        ))

    elif ev_type == "deadline_updated":
        did = data.get("id")
        if did:
            updates, params = [], []
            for key in ["title", "due_date", "size", "estimate_matches", "next_action", "champion_id"]:
                if key in data:
                    updates.append(f"{key} = ?")
                    params.append(data[key])
            if updates:
                params.append(did)
                conn.execute(f"UPDATE deadlines SET {', '.join(updates)} WHERE id = ?", params)

    elif ev_type == "deadline_completed":
        if data.get("id"):
            conn.execute("UPDATE deadlines SET is_done = 1, completed_at = ? WHERE id = ?", (ts, data["id"]))

    elif ev_type == "clash_started":
        conn.execute("""
        INSERT OR REPLACE INTO clashes (
            id, champion_id, deadline_id, start_date, end_date, is_active, is_victorious, created_at
        ) VALUES (?, ?, ?, ?, ?, 1, 0, ?)
        """, (
            data.get("id", ev_id), data.get("champion_id"), data.get("deadline_id"),
            data.get("start_date", ts[:10]), data.get("end_date") or data.get("start_date", ts[:10]), ts,
        ))

    elif ev_type == "clash_finished":
        if data.get("id"):
            conn.execute("UPDATE clashes SET is_active = 0, is_victorious = ?, finished_at = ? WHERE id = ?",
                         (_bool_int(data.get("is_victorious")), ts, data["id"]))

    elif ev_type == "checkup_completed":
        conn.execute("""
        INSERT OR REPLACE INTO checkups (
            id, week_start, worked_note, blocked_note, change_note, prev_change_helped, main_quest_id,
            main_quest_title, plan_json, created_at
        ) VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?)
        """, (
            data.get("id", ev_id), data.get("week_start", ts[:10]), data.get("worked_note", ""),
            data.get("blocked_note", ""), data.get("change_note", ""), data.get("prev_change_helped", ""),
            data.get("main_quest_id"), data.get("main_quest_title", ""),
            json.dumps(data.get("champion_plans", [])), ts,
        ))

    elif ev_type in ("schedule_week_set", "schedule_day_set"):
        from core.schedule import clean_day
        items = data.get("days", []) if ev_type == "schedule_week_set" else [data]
        for item in items:
            day = clean_day(item or {})
            if day is None:
                continue
            if day["type"] == "unset":
                conn.execute("DELETE FROM schedule_days WHERE date = ?", (day["date"],))
            else:
                conn.execute("""INSERT OR REPLACE INTO schedule_days (date, type, start, end, updated_at)
                                VALUES (?, ?, ?, ?, ?)""", (day["date"], day["type"], day["start"], day["end"], ts))
            conn.execute("""INSERT INTO schedule_history (date, type, start, end, effective_at)
                            VALUES (?, ?, ?, ?, ?)""", (day["date"], day["type"], day["start"], day["end"], ts))

    elif ev_type == "changelog_entry":
        conn.execute("INSERT OR REPLACE INTO changelog (id, date, rule_name, reason, created_at) VALUES (?, ?, ?, ?, ?)",
                     (data.get("id", ev_id), data.get("date", ts[:10]), data.get("rule_name", ""),
                      data.get("reason", ""), ts))

    conn.execute(
        "INSERT INTO processed_events (event_id, device, event_type, timestamp) VALUES (?, ?, ?, ?)",
        (ev_id, device, ev_type or "unknown", ts),
    )


def _read_events(e_dir: Path, skip_ids: set) -> List[Dict[str, Any]]:
    events: List[Dict[str, Any]] = []
    for file_path in sorted(e_dir.glob("*.jsonl")):
        try:
            # Bytes that are not UTF-8 (a line cut inside a letter by a stopped app or a half-done
            # sync) spoil only their own line, as in the Swift reader; strict reading stopped every
            # rebuild at them.
            with open(file_path, "r", encoding="utf-8", errors="replace") as f:
                for line in f:
                    line = line.strip()
                    if not line:
                        continue
                    try:
                        ev = json.loads(line)
                    except json.JSONDecodeError:
                        continue  # a half-written line from a sync; the next sync completes it
                    if not isinstance(ev, dict):
                        continue
                    # A line a Shortcut or a hand edit got wrong never stops the rebuild: an id must
                    # be text or a number, and data that is not an object reads as empty (as Swift).
                    eid = ev.get("event_id")
                    if isinstance(eid, bool) or not isinstance(eid, (str, int, float)) or not eid or eid in skip_ids:
                        continue
                    if not isinstance(ev.get("data"), dict):
                        ev["data"] = {}
                    # The envelope's other fields go into the database as they are: text only.
                    if not isinstance(ev.get("device", "mac"), str):
                        ev["device"] = "?"
                    if not isinstance(ev.get("event_type", ""), str):
                        ev["event_type"] = ""
                    ts = ev.get("timestamp")
                    if ts is not None and (isinstance(ts, bool) or not isinstance(ts, (str, int, float))):
                        ev["timestamp"] = None
                    events.append(ev)
        except OSError:
            continue
    return events


def compute_voided(events: List[Dict[str, Any]]):
    """
    Which events to skip, from the undo and redo events in the log.
    Returns (event ids to skip, {action id: (is_undone, time of the last undo or redo)}).
    Undoing a finished match also skips its start, so the match disappears.
    """
    state: Dict[str, Any] = {}
    for ev in events:  # already in time order
        if ev.get("event_type") in ("action_undone", "action_restored"):
            aid = (ev.get("data") or {}).get("action_id")
            if aid and isinstance(aid, (str, int)) and not isinstance(aid, bool):   # never a list or an object
                state[aid] = (ev["event_type"] == "action_undone", ev.get("timestamp"))
    undone = {aid for aid, (flag, _) in state.items() if flag}
    voided = set()
    match_ids = set()
    for ev in events:
        if ev.get("event_type") in META_EVENT_TYPES:
            continue
        if action_key(ev) in undone:
            voided.add(ev["event_id"])
            if ev.get("event_type") == "match_finished":
                data = ev.get("data") or {}
                match_ids.update(x for x in (data.get("id"), data.get("start_id")) if x)
    if match_ids:
        for ev in events:
            if ev.get("event_type") == "match_started" and (ev.get("data") or {}).get("id") in match_ids:
                voided.add(ev["event_id"])
    return voided, state


# Events that arrive without an action (the iPhone, older logs) still show in
# today's list, with a simple label from their type.
FALLBACK_ACTION_KINDS = {
    "care_action_logged": "care", "match_finished": "match", "task_created": "quest_added",
    "task_completed": "quest_done", "busy_day_marked": "busy_day", "busy_day_removed": "busy_day_off",
    "shutdown_note_saved": "shutdown_note", "deadline_completed": "deadline_done",
    "backup_confirmed": "backup_done",
}


def _record_action(conn: sqlite3.Connection, ev: Dict[str, Any]) -> None:
    from core.streaks import to_logical_day
    ev_type = ev.get("event_type")
    data = ev.get("data") or {}
    if ev_type == "action_logged":
        aid, kind, variables = data.get("id"), data.get("kind"), data.get("vars") or {}
        if not isinstance(variables, dict):
            raise ValueError("vars is not an object")  # as Swift: the line is kept, marked as an error
    elif not ev.get("action_id") and ev_type in FALLBACK_ACTION_KINDS:
        aid, kind = ev["event_id"], FALLBACK_ACTION_KINDS[ev_type]
        variables = {k: data[k] for k in ("action_type", "champion_id", "outcome", "title", "date", "id")
                     if data.get(k) is not None}
        if ev_type == "care_action_logged":
            variables = {"type": data.get("action_type", "recall_break_finished")}
    else:
        return
    if not aid or not kind:
        return
    at = (data.get("at") if ev_type == "action_logged" else None) or ev.get("timestamp")
    when = parse_ts(at) or now_utc()
    conn.execute(
        "INSERT OR IGNORE INTO actions (id, kind, vars, created_at, local_day, device) VALUES (?, ?, ?, ?, ?, ?)",
        (aid, kind, json.dumps(variables, ensure_ascii=False), at or utc_iso(when),
         to_logical_day(when).isoformat(), ev.get("device", "mac")))


def _event_sort_key(ev: Dict[str, Any]):
    dt = parse_ts(ev.get("timestamp"))
    if dt is None:
        return (1, "")
    if dt.tzinfo is None:
        return (0, utc_iso(dt))
    return (0, dt.astimezone(timezone.utc).isoformat())


_REBUILD_LOCK = threading.RLock()


def rebuild_database(
    events_dir: Optional[str] = None,
    db_path: Optional[str] = None,
    force_ledger: bool = False,
) -> int:
    """Thread-safe wrapper: the server answers requests on several threads."""
    with _REBUILD_LOCK:
        return _rebuild_database(events_dir, db_path, force_ledger)


def _rebuild_database(
    events_dir: Optional[str] = None,
    db_path: Optional[str] = None,
    force_ledger: bool = False,
) -> int:
    """
    Replay new events into SQLite, then refresh the LP ledger.
    Idempotent: an event id is applied once. Returns the count of applied events.
    When the set of undone actions changes, every table is rebuilt from the
    whole log, skipping the undone events (the log itself never changes).
    The ledger also refreshes when the logical day changes (a week can close
    or a season can start with no new events).
    """
    from core.ledger import recompute_ledger
    from core.streaks import to_logical_day

    e_dir = get_events_dir(events_dir)
    conn = init_db(db_path)
    rules = load_rules()

    all_events = _read_events(e_dir, set())
    # Each time is read once: the sort key, and whether the event has a readable time.
    keyed = sorted(((_event_sort_key(e), i, e) for i, e in enumerate(all_events)), key=lambda t: (t[0], t[1]))
    all_events = [e for _, _, e in keyed]
    timed = [k[0] == 0 for k, _, _ in keyed]
    voided, undo_state = compute_voided(all_events)
    stored = conn.execute("SELECT value FROM meta WHERE key = 'voided_events'").fetchone()
    stored_set = set(json.loads(stored["value"])) if stored and stored["value"] else set()
    replay = stored_set != voided

    processed_ids = set()
    if not replay:
        processed_ids = {r["event_id"] for r in conn.execute("SELECT event_id FROM processed_events")}
        # An event older than one already applied (another device's event that came in late,
        # through iCloud) means a replay in time order: applied on top, the numbers would depend
        # on when it arrived. Events with no readable time always sort last, so they are left out.
        seen_new = False
        for ev, has_time in zip(all_events, timed):
            if not has_time:
                continue
            if ev["event_id"] not in processed_ids:
                seen_new = True
            elif seen_new:
                replay = True
                break

    if replay:
        with conn:
            reset_derived(conn)
        processed_ids = set()
        raw_events = all_events
    else:
        raw_events = [e for e in all_events if e["event_id"] not in processed_ids]

    first_ts = all_events[0].get("timestamp") if all_events else None
    ensure_vitality_champion(conn, created_at=first_ts)

    new_count = 0
    if raw_events or replay:
        with conn:
            conn.execute("BEGIN")  # one transaction; each event gets its own savepoint
            for ev in raw_events:
                if ev["event_id"] in processed_ids:
                    continue
                try:
                    conn.execute("SAVEPOINT ev")
                    _record_action(conn, ev)
                    if ev["event_id"] in voided:
                        conn.execute(
                            "INSERT INTO processed_events (event_id, device, event_type, timestamp) VALUES (?, ?, ?, ?)",
                            (ev["event_id"], ev.get("device", "?"), f"undone:{ev.get('event_type')}",
                             str(ev.get("timestamp", ""))))
                    else:
                        _apply_event(conn, ev, rules)
                    conn.execute("RELEASE SAVEPOINT ev")
                except Exception as err:  # noqa: BLE001 (any error in one line stays in that line)
                    # One broken line must never block the whole log. Keep it
                    # marked as seen, with the error, and go on.
                    conn.execute("ROLLBACK TO SAVEPOINT ev")
                    conn.execute("RELEASE SAVEPOINT ev")
                    conn.execute(
                        "INSERT OR IGNORE INTO processed_events (event_id, device, event_type, timestamp) "
                        "VALUES (?, ?, ?, ?)",
                        (str(ev["event_id"]), str(ev.get("device", "?")), f"error:{ev.get('event_type')}:{err}"[:200],
                         str(ev.get("timestamp", ""))))
                processed_ids.add(ev["event_id"])
                new_count += 1
            for aid, (is_undone, when) in undo_state.items():
                conn.execute("UPDATE actions SET undone = ?, undone_at = ? WHERE id = ?",
                             (1 if is_undone else 0, when, aid))
            conn.execute("INSERT OR REPLACE INTO meta (key, value) VALUES ('voided_events', ?)",
                         (json.dumps(sorted(voided)),))
            # Vitality exists from the first event on, so its weeks start then.
            row = conn.execute("SELECT MIN(timestamp) AS t FROM processed_events").fetchone()
            if row and row["t"]:
                conn.execute("UPDATE champions SET created_at = ? WHERE id = 'vitality' AND created_at > ?",
                             (row["t"], row["t"]))
        if replay:
            force_ledger = True

    today = to_logical_day(now_utc()).isoformat()
    ledger_row = conn.execute("SELECT value FROM meta WHERE key = 'ledger_day'").fetchone()
    if new_count > 0 or force_ledger or not ledger_row or ledger_row["value"] != today:
        recompute_ledger(conn)
    conn.close()

    if new_count > 0 and events_dir is None and db_path is None:
        # Only the real app writes the iPhone summary (tests use their own folders).
        try:
            from core.sync import export_summary_json
            export_summary_json()
        except Exception:
            pass

    return new_count
