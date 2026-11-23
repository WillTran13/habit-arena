"""
Undo and redo for today's actions.

The event log is append-only, so Undo never deletes a line. It appends an
"action_undone" event; the rebuild then skips every event of that action and
recomputes points, streaks, and stats. Redo appends "action_restored".
Only actions from today's logical day (after 04:00) can be undone.
"""

import json
from typing import Any, Dict, List, Optional

from core.clock import now_utc, to_local
from core.database import init_db
from core.events import append_event, create_event, rebuild_database
from core.clock import parse_ts
from core.streaks import to_logical_day


class UndoError(ValueError):
    def __init__(self, message: str, code: str):
        super().__init__(message)
        self.code = code


def _today() -> str:
    return to_logical_day(now_utc()).isoformat()


def _row_to_action(row, names: Dict[str, str]) -> Dict[str, Any]:
    variables = json.loads(row["vars"] or "{}")
    if not isinstance(variables, dict):
        variables = {}  # never stored by the rebuild; a hand-made database could hold one
    cid = variables.get("champion_id")
    if cid and "champion" not in variables and cid in names:
        variables["champion"] = names[cid]
    when = parse_ts(row["created_at"])
    return {
        "id": row["id"], "kind": row["kind"], "vars": variables,
        "time": to_local(when).strftime("%H:%M") if when else "",
        "created_at": row["created_at"], "device": row["device"],
        "undone": bool(row["undone"]), "undone_at": row["undone_at"],
    }


def today_actions(conn=None, today: Optional[str] = None, limit: int = 50) -> List[Dict[str, Any]]:
    """Today's actions, newest first."""
    own = conn is None
    conn = conn or init_db()
    day = today or _today()
    names = {r["id"]: r["name"] for r in conn.execute("SELECT id, name FROM champions")}
    rows = conn.execute("SELECT * FROM actions WHERE local_day = ? ORDER BY created_at DESC LIMIT ?",
                        (day, limit)).fetchall()
    if own:
        conn.close()
    return [_row_to_action(r, names) for r in rows]


def _find(conn, action_id: Optional[str], want_undone: bool) -> Dict[str, Any]:
    day = _today()
    if action_id:
        row = conn.execute("SELECT * FROM actions WHERE id = ?", (action_id,)).fetchone()
        if row is None:
            raise UndoError("This action was not found.", "action_not_found")
        if row["local_day"] != day:
            raise UndoError("Only today's actions can be undone.", "undo_too_old")
        if bool(row["undone"]) != want_undone:
            raise UndoError("This action is already undone." if not want_undone else "This action is not undone.",
                            "undo_already" if not want_undone else "redo_nothing")
        return row
    if want_undone:
        row = conn.execute("""SELECT * FROM actions WHERE local_day = ? AND undone = 1
                              ORDER BY undone_at DESC LIMIT 1""", (day,)).fetchone()
        if row is None:
            raise UndoError("Nothing to redo.", "redo_nothing")
    else:
        row = conn.execute("""SELECT * FROM actions WHERE local_day = ? AND undone = 0
                              ORDER BY created_at DESC LIMIT 1""", (day,)).fetchone()
        if row is None:
            raise UndoError("Nothing to undo today.", "undo_nothing")
    return row


def _set(action_id: Optional[str], undo: bool, events_dir: Optional[str], db_path: Optional[str],
         device: str) -> Dict[str, Any]:
    rebuild_database(events_dir=events_dir, db_path=db_path)
    conn = init_db(db_path)
    row = _find(conn, action_id, want_undone=not undo)
    names = {r["id"]: r["name"] for r in conn.execute("SELECT id, name FROM champions")}
    action = _row_to_action(row, names)
    conn.close()
    kind = "action_undone" if undo else "action_restored"
    append_event(create_event(kind, {"action_id": row["id"]}, device=device), device=device, events_dir=events_dir)
    rebuild_database(events_dir=events_dir, db_path=db_path)
    action["undone"] = undo
    return action


def undo_action(action_id: Optional[str] = None, events_dir: Optional[str] = None,
                db_path: Optional[str] = None, device: str = "mac") -> Dict[str, Any]:
    """Undo one of today's actions (the newest one when no id is given)."""
    return _set(action_id, True, events_dir, db_path, device)


def redo_action(action_id: Optional[str] = None, events_dir: Optional[str] = None,
                db_path: Optional[str] = None, device: str = "mac") -> Dict[str, Any]:
    """Bring back an undone action (the most recently undone one when no id is given)."""
    return _set(action_id, False, events_dir, db_path, device)
