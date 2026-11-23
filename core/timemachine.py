"""
The Time Machine reminder (Revision 6, D3; SPEC section 4t).

Off until you turn it on in Settings. When your last Time Machine backup is older
than remind_after_days (config/rules.json, backup.time_machine), a quiet card on
Today asks for one, with Done, Remind me in a week, and Turn off. Done earns a few
Embers, at most once per reward_every_days (core/shop.py backup_bonus). LP and
ranks never move.

The last backup date comes from macOS when it will tell us (`tmutil latestbackup`,
then the Time Machine settings file), else from the last backup you confirmed.
macOS may refuse both without Full Disk Access; then your Done is trusted.
"""

import platform
import plistlib
import re
import subprocess
import time
from datetime import date, datetime
from typing import Any, Dict, Optional

from core import paths

_STAMP = re.compile(r"(\d{4})-(\d{2})-(\d{2})-(\d{6})")
_CACHE: Dict[str, Any] = {"at": 0.0, "value": None}
PREFS = "/Library/Preferences/com.apple.TimeMachine.plist"


def _from_tmutil() -> Optional[date]:
    try:
        out = subprocess.run(["tmutil", "latestbackup"], capture_output=True, text=True, timeout=6)
    except (OSError, subprocess.SubprocessError):
        return None
    found = _STAMP.findall(out.stdout or "")
    if not found:
        return None
    y, m, d, _ = found[-1]
    return date(int(y), int(m), int(d))


def _from_prefs() -> Optional[date]:
    try:
        with open(PREFS, "rb") as f:
            prefs = plistlib.load(f)
    except (OSError, ValueError, plistlib.InvalidFileException):
        return None  # no Full Disk Access, or no Time Machine set up
    best: Optional[datetime] = None
    for dest in prefs.get("Destinations", []) or []:
        for d in dest.get("SnapshotDates", []) or []:  # finished backups only, not attempts
            if isinstance(d, datetime) and (best is None or d > best):
                best = d
    return best.date() if best else None


def detect_last_backup(force: bool = False, max_age_seconds: int = 3600) -> Dict[str, Any]:
    """
    {"date": "YYYY-MM-DD" or None, "source": "tmutil" | "prefs" | None, "checked": bool}.
    Cached (one check an hour), because tmutil can take a second. Never runs in tests or off macOS.
    """
    if paths.is_sandboxed() or platform.system() != "Darwin":
        return {"date": None, "source": None, "checked": False}
    now = time.monotonic()
    if not force and _CACHE["value"] is not None and now - _CACHE["at"] < max_age_seconds:
        return _CACHE["value"]
    value: Dict[str, Any] = {"date": None, "source": None, "checked": True}
    for source, fn in (("tmutil", _from_tmutil), ("prefs", _from_prefs)):
        d = fn()
        if d:
            value = {"date": d.isoformat(), "source": source, "checked": True}
            break
    _CACHE.update(at=now, value=value)
    return value


def reminder(conn, settings: Dict[str, str], today: date, rules: Dict[str, Any],
             detected: Optional[Dict[str, Any]] = None) -> Dict[str, Any]:
    """Everything the Today card and the Settings row need. `detected` lets tests skip macOS."""
    from core.shop import backup_bonus
    tm = rules.get("backup", {}).get("time_machine", {})
    remind_after = int(tm.get("remind_after_days", 90))
    enabled = str(settings.get("tm_reminder", "false")).strip().lower() in ("1", "true", "yes")
    detected = detected if detected is not None else detect_last_backup(
        max_age_seconds=int(tm.get("check_every_minutes", 60)) * 60)

    row = conn.execute("SELECT backup_date, confirmed_at FROM backup_checks ORDER BY confirmed_at DESC LIMIT 1").fetchone()
    noted = row["backup_date"] if row else None
    candidates = [d for d in (detected.get("date"), noted) if d]
    last = max(candidates) if candidates else None
    source = "mac" if last and last == detected.get("date") else ("you" if last else None)
    try:
        days_since = (today - date.fromisoformat(last)).days if last else None
    except (TypeError, ValueError):
        days_since = None  # a date that cannot be read counts as none noted (as Swift)

    snooze = str(settings.get("tm_reminder_snooze_until", "") or "")[:10]
    snoozed = bool(snooze) and today.isoformat() < snooze
    due = enabled and not snoozed and (days_since is None or days_since >= remind_after)

    bonus = backup_bonus(conn, rules)
    next_reward = bonus["next_reward_day"]
    reward = int(tm.get("reward_embers", 0)) if (not next_reward or today.isoformat() >= next_reward) else 0

    first = conn.execute("SELECT MIN(timestamp) AS t FROM processed_events").fetchone()
    matches = conn.execute("SELECT COUNT(*) FROM matches").fetchone()[0] or 0
    return {
        "enabled": enabled, "due": due, "last_backup": last, "source": source, "days_since": days_since,
        "remind_after_days": remind_after, "snoozed_until": snooze if snoozed else None,
        "reward": reward, "next_reward_day": next_reward, "mac_checked": bool(detected.get("checked")),
        "at_stake": {"matches": int(matches), "since": (first["t"] or "")[:10] if first else ""},
    }
