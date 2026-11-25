"""
Skill trees, quests, and quick capture (sections 4d, 4e, 4g).
"""

import re
from datetime import date, timedelta
from typing import Any, Dict, List, Optional, Tuple

from core.clock import now_utc
from core.database import init_db
from core.events import append_event, create_event, rebuild_database
from core.scoring import load_rules
from core.streaks import to_logical_day


# Section 4g: WIP limit of 1 node In Progress across Champions. A Champion with
# parallel_branches (several books at once, November 25, 2026) has its own limit instead:
# one node In Progress per branch, and its nodes never block the other Champions. A retired
# Champion's node never blocks (it can not be seen any more).
WIP_SQL = """SELECT n.id, n.title FROM tree_nodes n JOIN champions c ON c.id = n.champion_id
             WHERE n.state = 'in_progress' AND c.parallel_branches = 0 AND c.is_retired = 0
             ORDER BY n.created_at, n.id LIMIT 1"""
WIP_BRANCH_SQL = """SELECT n.id, n.title FROM tree_nodes n
                    WHERE n.state = 'in_progress' AND n.champion_id = ? AND n.branch_name = ?
                    ORDER BY n.created_at, n.id LIMIT 1"""


def wip_blocker(conn, node) -> Optional[Tuple[str, str]]:
    """(code, title) of the node that keeps `node` from going In Progress, or None."""
    champ = conn.execute("SELECT parallel_branches FROM champions WHERE id = ?", (node["champion_id"],)).fetchone()
    if champ is not None and champ["parallel_branches"]:
        row = conn.execute(WIP_BRANCH_SQL, (node["champion_id"], node["branch_name"])).fetchone()
        return ("wip_branch", row["title"]) if row else None
    row = conn.execute(WIP_SQL).fetchone()
    return ("wip_limit", row["title"]) if row else None


def can_set_in_progress(db_path: Optional[str] = None, node_id: Optional[str] = None) -> Tuple[bool, Optional[str]]:
    """Section 4g: can a node go In Progress now? Without a node: is any counted node In Progress?"""
    conn = init_db(db_path)
    try:
        node = conn.execute("SELECT * FROM tree_nodes WHERE id = ?", (node_id,)).fetchone() if node_id else None
        if node is not None:
            block = wip_blocker(conn, node)
            title = block[1] if block else None
        else:
            row = conn.execute(WIP_SQL).fetchone()
            title = row["title"] if row else None
    finally:
        conn.close()
    if title is not None:
        return False, f"Node: {title}"
    return True, None


def update_node_state(node_id: str, new_state: str, events_dir: Optional[str] = None,
                      db_path: Optional[str] = None) -> Dict[str, Any]:
    """
    Change a node's state.
    - In progress: only one node at a time (WIP limit of 1).
    - Done: the ledger adds the node bonus once per node (by size, rank revamp), and the
      next locked node in the branch unlocks.
    """
    if new_state not in ("locked", "ready", "in_progress", "done"):
        return {"success": False, "error": "Unknown state"}
    conn = init_db(db_path)
    node = conn.execute("SELECT * FROM tree_nodes WHERE id = ?", (node_id,)).fetchone()
    if not node:
        conn.close()
        return {"success": False, "error": "Node not found"}

    prev_state = node["state"]
    if new_state == "in_progress" and prev_state != "in_progress":
        block = wip_blocker(conn, node)
        if block:
            conn.close()
            return {"success": False, "error": f"WIP limit reached: Node: {block[1]} is already in progress",
                    "code": block[0]}

    rules = load_rules()
    now_iso = now_utc().isoformat()
    lp_awarded = 0
    unlocked: List[str] = []

    data = {"id": node_id, "champion_id": node["champion_id"], "state": new_state}
    if new_state == "done":
        data["done_at"] = node["done_at"] or now_iso
    append_event(create_event("tree_node_updated", data), events_dir=events_dir)

    if new_state == "done" and prev_state != "done":
        from core.scoring import node_bonus
        lp_awarded = node_bonus(node["size"] if "size" in node.keys() else None, rules)
        children = conn.execute("SELECT id FROM tree_nodes WHERE parent_id = ? AND state = 'locked'",
                                (node_id,)).fetchall()
        if not children and node["parent_id"] is None:
            # No explicit child: unlock the next locked node in the same branch.
            children = conn.execute("""
                SELECT id FROM tree_nodes WHERE champion_id = ? AND branch_name = ? AND state = 'locked'
                AND order_index > ? ORDER BY order_index ASC LIMIT 1""",
                (node["champion_id"], node["branch_name"], node["order_index"])).fetchall()
        for child in children:
            unlocked.append(child["id"])
            append_event(create_event("tree_node_updated", {"id": child["id"], "champion_id": node["champion_id"],
                                                            "state": "ready"}), events_dir=events_dir)
    conn.close()
    rebuild_database(events_dir=events_dir, db_path=db_path)
    return {"success": True, "new_state": new_state, "lp_awarded": lp_awarded, "unlocked_node_ids": unlocked}


WEEKDAYS = ["monday", "tuesday", "wednesday", "thursday", "friday", "saturday", "sunday"]
MONTHS = ["jan", "feb", "mar", "apr", "may", "jun", "jul", "aug", "sep", "oct", "nov", "dec"]


def resolve_due_hint(hint: Optional[str], today: Optional[date] = None) -> Optional[str]:
    """Turn a date word into an ISO date: today, tonight, tomorrow, a weekday, next week, in 3 days, dec 5."""
    if not hint:
        return None
    if today is None:
        today = to_logical_day(now_utc())
    h = hint.strip().lower()
    if h in ("today", "tonight"):
        return today.isoformat()
    if h == "tomorrow":
        return (today + timedelta(days=1)).isoformat()
    if h == "next week":
        return (today + timedelta(days=7 - today.weekday())).isoformat()
    m = re.fullmatch(r"in (\d{1,3}) days?", h)
    if m:
        return (today + timedelta(days=int(m.group(1)))).isoformat()
    for i, name in enumerate(WEEKDAYS):
        if h in (name, name[:3]):
            delta = (i - today.weekday()) % 7 or 7
            return (today + timedelta(days=delta)).isoformat()
    m = re.fullmatch(r"([a-z]{3})[a-z]* (\d{1,2})", h)
    if m and m.group(1) in MONTHS:
        month = MONTHS.index(m.group(1)) + 1
        try:
            d = date(today.year, month, int(m.group(2)))
            if d < today:
                d = date(today.year + 1, month, int(m.group(2)))
            return d.isoformat()
        except ValueError:
            return None
    try:
        return date.fromisoformat(h).isoformat()
    except ValueError:
        return None


DATE_PATTERNS = [
    r"\bin \d{1,3} days?\b",
    r"\bnext week\b",
    r"\b(?:today|tonight|tomorrow)\b",
    r"\b(?:monday|tuesday|wednesday|thursday|friday|saturday|sunday)\b",
    r"\b(?:jan|feb|mar|apr|may|jun|jul|aug|sep|oct|nov|dec)[a-z]* \d{1,2}\b",
    r"\b\d{4}-\d{2}-\d{2}\b",
]


def default_champion_id(champions_list: List[Dict[str, Any]]) -> Optional[str]:
    """The first active Champion that is not Vitality, else the first one."""
    for c in champions_list:
        if not c.get("is_vitality") and not c.get("is_benched") and c.get("id") != "vitality":
            return c["id"]
    return champions_list[0]["id"] if champions_list else None


def parse_quick_capture(text: str, champions_list: List[Dict[str, Any]], today: Optional[date] = None) -> Dict[str, Any]:
    """
    Fast capture (section 4e): "read ch 4 #DL tomorrow"
    - #tag picks a Champion by id, name, a word of the name, or initials (DL = Deep Learning)
    - a date word sets the due date
    - !main makes it the Main Quest; "s", "m", "l" sizes come from "~s", "~m", "~l"
    """
    raw = text.strip()
    target = None
    tag_match = re.search(r"#([\w-]+)", raw)
    if tag_match:
        tag = tag_match.group(1).lower()
        for c in champions_list:
            name = c["name"].lower()
            initials = "".join(w[0] for w in name.split() if w)
            if tag in (c["id"].lower(), initials) or name.replace(" ", "").startswith(tag) or tag in name.split():
                target = c["id"]
                break
        if target is None:
            for c in champions_list:
                if tag in c["name"].lower():
                    target = c["id"]
                    break
        raw = re.sub(r"#[\w-]+", "", raw).strip()

    size = "small"
    size_match = re.search(r"(?:^|\s)~([sml])\b", raw, re.IGNORECASE)
    if size_match:
        size = {"s": "small", "m": "medium", "l": "large"}[size_match.group(1).lower()]
        raw = re.sub(r"(?:^|\s)~[sml]\b", " ", raw, flags=re.IGNORECASE).strip()

    is_main = bool(re.search(r"(?:^|\s)!main\b", raw, re.IGNORECASE))
    raw = re.sub(r"(?:^|\s)!main\b", " ", raw, flags=re.IGNORECASE).strip()

    hint = None
    for pat in DATE_PATTERNS:
        m = re.search(pat, raw, re.IGNORECASE)
        if m:
            hint = m.group(0).lower()
            raw = (raw[:m.start()] + raw[m.end():]).strip()
            break

    title = re.sub(r"\s+", " ", raw).strip(" ,.-")
    return {
        "title": title,
        "champion_id": target or default_champion_id(champions_list),
        "champion_matched": target is not None,
        "due_date_hint": hint,
        "due_date": resolve_due_hint(hint, today),
        "size": size,
        "is_main_quest": is_main,
    }
