"""
Rewards (Revision 5, chunk E1): Embers and the Wishlist.

Embers are a second balance. Every LP and CP point you earn also gives
Embers (season carry-over does not count twice). LP is never spent, so
buying never moves your rank. Embers bank forever.

A wish is something you plan to buy in real life. When you buy it, you
claim it in the app: its price leaves your Embers.
"""
import sqlite3
from typing import Any, Dict, Optional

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
    points = conn.execute(f"SELECT COALESCE(SUM(points), 0) FROM lp_ledger WHERE source NOT IN ({marks})",
                          excluded).fetchone()[0] or 0
    earned = max(0, int(points)) * int(shop["embers_per_point"])
    spent = conn.execute("SELECT COALESCE(SUM(claimed_price), 0) FROM wishes WHERE claimed_at IS NOT NULL").fetchone()[0] or 0
    minutes = conn.execute("SELECT COALESCE(SUM(duration_minutes), 0) FROM matches").fetchone()[0] or 0
    per_hour = round(earned / (minutes / 60.0)) if minutes >= 60 else None
    return {"earned": earned, "spent": int(spent), "balance": earned - int(spent), "per_hour": per_hour}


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
