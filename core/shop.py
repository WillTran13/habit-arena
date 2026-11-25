"""
Rewards (Revision 5, chunk E1): Embers and the Wishlist.

Embers are a second balance. Every LP and CP point you earn also gives
Embers (season carry-over does not count twice). LP is never spent, so
buying never moves your rank. Embers bank forever.

A wish is something you plan to buy in real life. When you buy it, you
claim it in the app: its price leaves your Embers.

World projects (chunk E2) are things to build in the campaign regions you
have visited. You fund them a little at a time; when the funds reach the
cost, the project is built and stays built.
"""
import sqlite3
from typing import Any, Dict, List, Optional

from core.clock import parse_ts
from core.scoring import load_rules
from core.streaks import to_logical_day


class ShopError(ValueError):
    def __init__(self, code: str, message: str):
        super().__init__(message)
        self.code = code


def embers(conn: sqlite3.Connection, rules: Optional[Dict[str, Any]] = None) -> Dict[str, Any]:
    """Earned, spent, and the balance left; plus how many Embers an hour of matches gives on average."""
    shop = (rules or load_rules())["shop"]
    excluded = shop["excluded_sources"]
    marks = ", ".join("?" for _ in excluded) or "''"
    # Reward points keep today's values (rank revamp): Embers never move with the rank rules.
    points = conn.execute(f"SELECT COALESCE(SUM(reward_points), 0) FROM lp_ledger WHERE source NOT IN ({marks})",
                          excluded).fetchone()[0] or 0
    bonus = backup_bonus(conn, rules)["total"]
    earned = max(0, int(points)) * int(shop["embers_per_point"]) + bonus
    spent = conn.execute("SELECT COALESCE(SUM(claimed_price), 0) FROM wishes WHERE claimed_at IS NOT NULL").fetchone()[0] or 0
    spent += conn.execute("SELECT COALESCE(SUM(amount), 0) FROM project_funds").fetchone()[0] or 0
    minutes = conn.execute("SELECT COALESCE(SUM(duration_minutes), 0) FROM matches").fetchone()[0] or 0
    per_hour = round(earned / (minutes / 60.0)) if minutes >= 60 else None
    return {"earned": earned, "spent": int(spent), "balance": earned - int(spent), "per_hour": per_hour,
            "backup_bonus": bonus}


def backup_bonus(conn: sqlite3.Connection, rules: Optional[Dict[str, Any]] = None) -> Dict[str, Any]:
    """
    Embers for Time Machine backups (Revision 6, D3). Computed from the facts, never stored in events:
    a confirmed backup earns reward_embers when it is the first one, or when at least
    reward_every_days have passed since the last one that earned. Embers only: LP and ranks never move.
    """
    tm = (rules or load_rules()).get("backup", {}).get("time_machine", {})
    reward, every = int(tm.get("reward_embers", 0)), int(tm.get("reward_every_days", 90))
    total, last_day = 0, None
    try:
        rows = conn.execute("SELECT confirmed_at FROM backup_checks ORDER BY confirmed_at").fetchall()
    except sqlite3.OperationalError:
        rows = []
    for r in rows:
        stamp = parse_ts(r["confirmed_at"])
        if stamp is None:
            continue  # a time that cannot be read (an odd line) is skipped, as in Swift
        day = to_logical_day(stamp)
        if last_day is None or (day - last_day).days >= every:
            total += reward
            last_day = day
    return {"total": total, "last_rewarded_day": last_day.isoformat() if last_day else None,
            "next_reward_day": (last_day.fromordinal(last_day.toordinal() + every)).isoformat() if last_day else None}


def wishlist(conn: sqlite3.Connection, rules: Optional[Dict[str, Any]] = None) -> Dict[str, Any]:
    """Open wishes (cheapest first) with progress, and claimed ones (newest first)."""
    e = embers(conn, rules)
    bal, per_hour = e["balance"], e["per_hour"]
    open_, claimed = [], []
    for r in conn.execute("SELECT * FROM wishes WHERE removed = 0 OR claimed_at IS NOT NULL ORDER BY price, created_at"):
        if r["claimed_at"]:
            if not r["removed"]:
                claimed.append({"id": r["id"], "name": r["name"], "note": r["note"], "price": r["claimed_price"],
                                "claimed_at": r["claimed_at"], "claimed_day": _day(r["claimed_at"]),
                                "hours": round(r["claimed_price"] / per_hour, 1) if per_hour else None})
            continue
        price = int(r["price"])
        open_.append({"id": r["id"], "name": r["name"], "note": r["note"], "price": price,
                      "can_claim": bal >= price, "missing": max(0, price - bal),
                      "progress_pct": min(100, int(max(0, bal) * 100 // price)) if price else 100,
                      "hours": round(price / per_hour, 1) if per_hour else None,
                      "created_at": r["created_at"]})
    claimed.sort(key=lambda x: x["claimed_at"], reverse=True)
    return {"embers": e, "wishes": open_, "claimed": claimed}


def _day(ts: str) -> str:
    """The local day (04:00 boundary) of a UTC timestamp."""
    dt = parse_ts(ts)
    return to_logical_day(dt).isoformat() if dt else ts[:10]


def clean_wish(body: Dict[str, Any], rules: Optional[Dict[str, Any]] = None, partial: bool = False) -> Dict[str, Any]:
    """Check and trim a wish from the screen. partial=True for edits: only the fields given."""
    shop = (rules or load_rules())["shop"]
    out: Dict[str, Any] = {}
    if not partial or "name" in body:
        name = " ".join(str(body.get("name") or "").split())[: shop["name_max"]]
        if not name:
            raise ShopError("wish_name", "Give the reward a name.")
        out["name"] = name
    if not partial or "price" in body:
        try:
            price = int(str(body.get("price")).strip())
        except (TypeError, ValueError):
            price = 0
        if not shop["price_min"] <= price <= shop["price_max"]:
            raise ShopError("wish_price", f"Set a price from {shop['price_min']} to {shop['price_max']} Embers.")
        out["price"] = price
    if not partial or "note" in body:
        out["note"] = str(body.get("note") or "").strip()[: shop["note_max"]]
    return out


# ── World projects (E2) ────────────────────────────────────────────────────
def world_projects(conn: sqlite3.Connection, regions: List[Dict[str, Any]],
                   rules: Optional[Dict[str, Any]] = None) -> Dict[str, Any]:
    """Projects in the regions shown so far (from the campaign), with funding and what is built."""
    costs = (rules or load_rules())["shop"]["project_costs"]
    funded: Dict[str, int] = {}
    last: Dict[str, str] = {}
    for r in conn.execute("SELECT project_id, amount, created_at FROM project_funds ORDER BY created_at"):
        funded[r["project_id"]] = funded.get(r["project_id"], 0) + int(r["amount"])
        last[r["project_id"]] = r["created_at"]
    out, built = [], []
    for reg in regions:
        items = []
        for p in reg.get("projects", []):
            cost = int(costs[p["size"]])
            got = min(cost, funded.get(p["id"], 0))
            item = {"id": p["id"], "art": p.get("art", "lamp"), "name": p["name"], "size": p["size"], "about": p["about"], "cost": cost,
                    "funded": got, "left": cost - got, "pct": got * 100 // cost, "done": got >= cost}
            if item["done"]:
                item["built"] = p["built"]
                item["built_day"] = _day(last[p["id"]])
                built.append({**item, "region": reg["name"], "region_id": reg["id"]})
            items.append(item)
        out.append({"id": reg["id"], "name": reg["name"], "feeling": reg.get("feeling", ""), "kind": reg.get("kind"),
                    "colors": reg.get("colors"), "projects": items})
    built.sort(key=lambda b: b["built_day"], reverse=True)
    return {"regions": out, "built": built}


def fund_amount(asked: int, left: int, balance: int) -> int:
    """How many Embers a fund click really puts in: never more than is left, and only what you have."""
    if left <= 0:
        raise ShopError("project_done", "This project is already built.")
    try:
        asked = int(asked)
    except (TypeError, ValueError):
        asked = 0
    if asked <= 0:
        raise ShopError("fund_amount", "Choose how many Embers to give.")
    amount = min(asked, left)
    if amount > balance:
        raise ShopError("not_enough_embers", f"You need {amount - balance} more Embers.")
    return amount

