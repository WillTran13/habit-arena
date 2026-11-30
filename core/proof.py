"""
Rank context (rank revamp, docs/RANK_REVAMP.md): a Champion's preset and what its
skill tree proves for one season, so every rank on every page uses the same gates.
"""
import sqlite3
from datetime import date, timedelta
from typing import Any, Dict, List, Optional, Tuple

from core.clock import now_utc, parse_local
from core.horizon import horizon_days, parse_end_date
from core.streaks import to_logical_day
from core.scoring import TreeProof, preset_name, rank_progress, rules_readonly
from core.seasons_calc import parse_season_key, season_bounds


def _logical_day(ts: Optional[str], dsh: int) -> Optional[date]:
    dt = parse_local(ts) if ts else None
    return (dt - timedelta(hours=dsh)).date() if dt is not None else None


def season_window(skey: str, today: date, rules: Optional[Dict[str, Any]] = None) -> Tuple[date, date]:
    """First day of a season and the last day that counts (its end, or today if sooner)."""
    rules = rules or rules_readonly()
    try:
        year, number = parse_season_key(skey)
        cfg = next(s for s in rules["seasons"] if s["season"] == number)
        start = date(year, cfg["start_month"], cfg["start_day"])
    except Exception:
        start, _ = season_bounds(today, rules)
    _, end = season_bounds(start, rules)
    return start, min(end, today)


def tree_proof(conn: sqlite3.Connection, champion_id: str, start: date, until: date,
               rules: Optional[Dict[str, Any]] = None) -> TreeProof:
    """Branches and nodes done by `until`, and nodes finished from `start` on."""
    rules = rules or rules_readonly()
    dsh = rules.get("day_start_hour", 4)
    branches: Dict[str, List[bool]] = {}
    fresh = 0
    for r in conn.execute("SELECT branch_name, state, created_at, done_at FROM tree_nodes WHERE champion_id = ?",
                          (champion_id,)):
        made = _logical_day(r["created_at"], dsh)
        if made is not None and made > until:
            continue
        done_day = _logical_day(r["done_at"], dsh)
        is_done = r["state"] == "done" and (done_day is None or done_day <= until)
        branches.setdefault(str(r["branch_name"] or ""), []).append(is_done)
        if is_done and done_day is not None and done_day >= start:
            fresh += 1
    total = sum(len(v) for v in branches.values())
    done = sum(sum(1 for x in v if x) for v in branches.values())
    finished = sum(1 for v in branches.values() if v and all(v))
    return TreeProof(branches_total=len(branches), branches_done=finished, nodes_total=total, nodes_done=done,
                     fresh_nodes=fresh)


def preset_at(conn: sqlite3.Connection, champion_id: str, until: date,
              rules: Optional[Dict[str, Any]] = None) -> str:
    """The Champion's rank preset as it was on `until` (Vitality: its own table)."""
    rules = rules or rules_readonly()
    c = conn.execute("SELECT is_vitality, rank_preset, end_date, created_at FROM champions WHERE id = ?",
                     (champion_id,)).fetchone()
    if c is None:
        return preset_name(None, rules)
    if c["is_vitality"] or champion_id == "vitality":
        return "vitality"
    dsh = rules.get("day_start_hour", 4)
    value = end_value = None
    for r in conn.execute("SELECT key, value, effective_at FROM champion_history WHERE champion_id = ? "
                          "AND key IN ('rank_preset', 'end_date') ORDER BY id", (champion_id,)):
        d = _logical_day(r["effective_at"], dsh)
        if d is None or d <= until:
            if r["key"] == "rank_preset":
                value = r["value"]
            else:
                end_value = r["value"]
    base = preset_name(value if value is not None else c["rank_preset"], rules)
    # A horizon (core/horizon.py): the preset's ladder scaled to the days from start to end.
    end = parse_end_date(end_value if end_value is not None else c["end_date"])
    start = _logical_day(c["created_at"], dsh)
    if end is None or start is None:
        return base
    return preset_name(f"{base}@{horizon_days(start, end)}", rules)


def season_rank(conn: sqlite3.Connection, champion_id: str, lp: int, streak: Optional[int], skey: str,
                today: Optional[date] = None, rules: Optional[Dict[str, Any]] = None) -> Dict[str, Any]:
    """rank_progress with the Champion's preset and its tree proof for that season."""
    rules = rules or rules_readonly()
    if today is None:
        today = to_logical_day(now_utc())
    start, until = season_window(skey, today, rules)
    preset = preset_at(conn, champion_id, until, rules)
    if "@" in preset:
        # A horizon has no seasons: "a node finished this season" means since it started.
        row = conn.execute("SELECT created_at FROM champions WHERE id = ?", (champion_id,)).fetchone()
        first = _logical_day(row["created_at"], rules.get("day_start_hour", 4)) if row else None
        start = first if first is not None else start
    proof = None if preset == "vitality" else tree_proof(conn, champion_id, start, until, rules)
    return rank_progress(lp, 6 if streak is None else streak, preset, proof)
