"""
iCloud Drive and Multi-Device Sync Engine for Habit Arena.
Implements Section 4n (iPhone and sync).

1. Source of truth: append-only JSONL event logs (mac.jsonl, iphone.jsonl).
2. Two-way sync: Merges device event logs into local SQLite without conflicts.
3. Summary exporter: Generates summary.json after rebuilds for iOS Lock Screen & Widgets.
"""

import os
import json
import uuid
import shutil
import threading
from pathlib import Path
from datetime import datetime, timezone
from typing import Dict, Any, List, Optional
import sqlite3

from core import paths
from core.database import init_db, get_db_path
from core.events import rebuild_database, get_events_dir, require_writer, can_write, APPEND_LOCK
from core.queries import get_current_app_state
from core.scoring import load_rules
from core.clock import now_utc


DEFAULT_ICLOUD_HABIT_ARENA = Path.home() / "Library" / "Mobile Documents" / "com~apple~CloudDocs" / "HabitArena"


def resolve_icloud_path(custom_path: Optional[str] = None, db_path: Optional[str] = None) -> Path:
    """
    Resolves the iCloud Drive target directory.
    Checks custom path, database settings, and system default path.
    Falls back to events/sync if iCloud Drive is not accessible.
    """
    if custom_path:
        p = Path(custom_path).expanduser().resolve()
        p.mkdir(parents=True, exist_ok=True)
        return p

    if paths.is_sandboxed() or paths.storage_config().get("cloud"):
        # Tests and demos never touch the real iCloud Drive; a storage file names the folder.
        return paths.cloud_dir()

    # Check database settings
    conn = init_db(db_path)
    row = conn.execute("SELECT value FROM settings WHERE key = 'icloud_folder'").fetchone()
    conn.close()

    if row and row["value"]:
        p = Path(row["value"]).expanduser().resolve()
        p.mkdir(parents=True, exist_ok=True)
        return p

    # The standard iCloud Drive folder, when iCloud Drive is on
    p = paths.cloud_dir()
    if p:
        return p

    # Fallback to a local sync folder next to the data
    fallback = paths.data_home() / "events" / "sync"
    fallback.mkdir(parents=True, exist_ok=True)
    return fallback


def generate_summary_json(db_path: Optional[str] = None) -> Dict[str, Any]:
    """
    Section 4n Phase B: Generates read-only summary.json for iPhone companion
    and Lock Screen widgets (weekly streak flame, today's main quest, ranks & marks).
    """
    state = get_current_app_state(db_path=db_path)
    now_iso = now_utc().isoformat()

    # Find today's main quest
    main_quest = None
    for q in state.get("today_quests", []):
        if q.get("is_main_quest"):
            main_quest = {
                "id": q["id"],
                "champion_id": q["champion_id"],
                "champion_name": q.get("champion_name", ""),
                "champion_color": q.get("champion_color", "#C8AA6E"),
                "title": q["title"],
                "physical_action": q.get("physical_action", ""),
                "due_date": q.get("due_date"),
                "size": q.get("size", 1),
            }
            break

    # If no quest is explicitly main_quest, pick first active quest
    if not main_quest and state.get("today_quests"):
        q = state["today_quests"][0]
        main_quest = {
            "id": q["id"],
            "champion_id": q["champion_id"],
            "champion_name": q.get("champion_name", ""),
            "champion_color": q.get("champion_color", "#C8AA6E"),
            "title": q["title"],
            "physical_action": q.get("physical_action", ""),
            "due_date": q.get("due_date"),
            "size": q.get("size", 1),
        }

    # Format champion list
    champions_summary = []
    for c in state.get("champions", []):
        champions_summary.append({
            "id": c["id"],
            "name": c["name"],
            "role": c["role"],
            "mode": c["mode"],
            "color": c["color"],
            "icon": c["icon"],
            "is_benched": c["is_benched"],
            "is_vitality": c["is_vitality"],
            "season_lp": c["season_lp"],
            "total_hours": c["total_hours"],
            "mastery_level": c["mastery_level"],
            "weekly_goal": c["weekly_goal"],
            "default_duration": c.get("default_duration"),
            "effective_weekly_goal": c.get("effective_weekly_goal", c["weekly_goal"]),
            "wins_this_week": c["wins_this_week"],
            "rank": {
                "tier": c["rank"]["tier"],
                "division": c["rank"]["division"],
                "marks": c["rank"]["marks"],
                "marks_total": c["rank"]["marks_total"],
                "display_name": c["rank"]["display_name"],
                "sub_label": c["rank"]["sub_label"],
                "crest_tier": c["rank"]["crest_tier"],
                "is_apex": c["rank"]["is_apex"]
            },
            "weekly_streak": {
                "current": c["weekly_streak"]["current"],
                "best": c["weekly_streak"]["best"],
                "status_message": c["weekly_streak"]["status_message"]
            }
        })

    # Determine streak flame level
    current_streak = state.get("daily_streak", {}).get("current", 0)
    flame_level = "flame-sm"
    if current_streak >= 28:
        flame_level = "flame-blaze"
    elif current_streak >= 14:
        flame_level = "flame-lg"
    elif current_streak >= 7:
        flame_level = "flame-md"

    active = state.get("active_match")
    summary_payload = {
        "app_version": "2.0.0",
        "weekly_streak": state.get("weekly_streak", {}),
        "active_match": {
            "champion_id": active["champion_id"], "champion_name": active["champion_name"],
            "start_time": active["start_time"], "planned_minutes": active["planned_minutes"],
            # The phone (Scriptable, phone/) finishes a match the Mac started by its id.
            "id": active["id"], "task_id": active.get("task_id"), "device": active.get("device"),
        } if active else None,
        # Today's quests for the phone to check off (Scriptable, phone/).
        "today_quests": [{
            "id": q["id"], "title": q["title"], "champion_id": q["champion_id"],
            "champion_name": q.get("champion_name", ""), "is_main_quest": bool(q.get("is_main_quest")),
        } for q in state.get("today_quests", [])[:12]],
        "app_name": "Habit Arena",
        "generated_at": now_iso,
        "season": state.get("season", {}),
        "daily_streak": {
            **state.get("daily_streak", {}),
            "flame_level": flame_level
        },
        "balance": state.get("balance", {}),
        "focus": state.get("focus", {}),
        "main_quest": main_quest,
        "champions": champions_summary,
        "active_clash": state.get("clash"),
        "is_recovery_week": state.get("is_recovery_week", False),
        "account_level": state.get("account_level", 1),
        "account_points": state.get("account_points", 0),
        "shift": state.get("shift", "off"),
        "bedtime": state.get("bedtime"),
        "is_prime_hours": state.get("is_prime_hours", False),
    }

    return summary_payload


def export_summary_json(
    db_path: Optional[str] = None,
    target_dir: Optional[str] = None,
    local_fallback_dir: Optional[str] = None,
) -> Dict[str, Any]:
    """
    Writes summary.json to target iCloud Drive directory and local events directory.
    """
    # summary.json is the writer's file: only the app that writes the log keeps it.
    require_writer(local_fallback_dir)
    summary = generate_summary_json(db_path=db_path)
    summary_text = json.dumps(summary, indent=2, ensure_ascii=False)

    target_path = resolve_icloud_path(target_dir, db_path=db_path)
    target_file = target_path / "summary.json"

    # Also always write to local events directory
    if local_fallback_dir:
        loc_dir = Path(local_fallback_dir)
    else:
        loc_dir = get_events_dir()
    loc_dir.mkdir(parents=True, exist_ok=True)
    local_file = loc_dir / "summary.json"

    # Write target
    with open(target_file, "w", encoding="utf-8") as f:
        f.write(summary_text)

    # Write local fallback
    with open(local_file, "w", encoding="utf-8") as f:
        f.write(summary_text)

    return {
        "success": True,
        "generated_at": summary["generated_at"],
        "icloud_path": str(target_file),
        "local_path": str(local_file),
        "champions_count": len(summary["champions"]),
        "has_main_quest": bool(summary["main_quest"])
    }


def sync_device_events(
    icloud_events_dir: Optional[str] = None,
    local_events_dir: Optional[str] = None,
    db_path: Optional[str] = None,
    summary_target_dir: Optional[str] = None,
) -> Dict[str, Any]:
    """
    Performs conflict-free multi-device synchronization:
    1. Scans iCloud events folder (e.g. HabitArena/events/*.jsonl) for remote devices (iphone.jsonl).
    2. Copies or merges remote device files into local events_dir.
    3. Copies local mac.jsonl to iCloud events folder so iPhone has access if needed.
    4. Rebuilds SQLite database idempotently from local events.
    5. Exports updated summary.json to iCloud root for iPhone consumption.
    6. Records sync timestamp in settings.
    """
    loc_dir = Path(local_events_dir) if local_events_dir else get_events_dir()
    loc_dir.mkdir(parents=True, exist_ok=True)
    require_writer(str(loc_dir))  # pulling and pushing write files the writer owns

    if icloud_events_dir:
        cloud_dir = Path(icloud_events_dir).expanduser().resolve()
    else:
        cloud_root = resolve_icloud_path(summary_target_dir, db_path=db_path)
        cloud_dir = cloud_root / "events"
    cloud_dir.mkdir(parents=True, exist_ok=True)

    synced_files: List[str] = []

    # 1. Pull remote files into local events (e.g. iphone.jsonl)
    for remote_file in sorted(cloud_dir.glob("*.jsonl")):
        device_name = remote_file.stem
        local_dest = loc_dir / remote_file.name

        # If it's another device (not mac), copy it locally
        if device_name != "mac":
            if not local_dest.exists() or remote_file.stat().st_mtime > local_dest.stat().st_mtime:
                _copy_whole(remote_file, local_dest)
                synced_files.append(remote_file.name)

    # 2. Push local mac.jsonl to cloud events if newer
    local_mac = loc_dir / "mac.jsonl"
    cloud_mac = cloud_dir / "mac.jsonl"
    with APPEND_LOCK:  # a log written during the copy waits, so it is never left out of it
        if local_mac.exists():
            if not cloud_mac.exists() or local_mac.stat().st_mtime > cloud_mac.stat().st_mtime:
                _copy_whole(local_mac, cloud_mac)

    # 3. Rebuild database
    new_events = rebuild_database(events_dir=str(loc_dir), db_path=db_path)

    # 4. Export fresh summary.json
    export_res = export_summary_json(
        db_path=db_path,
        target_dir=str(cloud_dir.parent if icloud_events_dir else resolve_icloud_path(summary_target_dir, db_path=db_path)),
        local_fallback_dir=str(loc_dir)
    )

    # 5. Record sync timestamp
    now_iso = now_utc().isoformat()
    conn = init_db(db_path)
    with conn:
        conn.execute("""
        INSERT INTO settings (key, value, updated_at) VALUES ('last_sync_timestamp', ?, ?)
        ON CONFLICT(key) DO UPDATE SET value = excluded.value, updated_at = excluded.updated_at
        """, (now_iso, now_iso))
    conn.close()

    return {
        "success": True,
        "sync_time": now_iso,
        "new_events_processed": new_events,
        "synced_files": synced_files,
        "summary_exported": export_res["success"],
        "icloud_summary_path": export_res["icloud_path"]
    }


_last_remote_signature = None


def _copy_whole(src: Path, dest: Path) -> None:
    """shutil.copy2 (the bytes, then the source's time), but a copy that fails half-way never
    leaves half a file: the bytes go to a temporary file beside the target, which then takes
    its place in one step (as Swift's atomic write in copyKeepingTime)."""
    # One name per thread (requests run in threads), and no uuid4: ids stay the same in every run.
    tmp = dest.with_name(f".{dest.name}.{os.getpid()}-{threading.get_ident()}.tmp")
    try:
        shutil.copy2(src, tmp)
        os.replace(tmp, dest)
    finally:
        if tmp.exists():
            try:
                tmp.unlink()
            except OSError:
                pass


def push_own_log(cloud_dir: Path, local_events_dir: Optional[str] = None) -> bool:
    """
    Sends this Mac's own file (mac.jsonl) to the iCloud folder when it changed, so the iPhone
    sees a log from the Mac at its next sync, not only after the phone's own file changes
    (the Swift app's pushOwnLog; November 23, 2026). Two file times, so cheap on every request.
    """
    loc = (Path(local_events_dir) if local_events_dir else get_events_dir()) / "mac.jsonl"
    dest = cloud_dir / "mac.jsonl"
    if not loc.exists() or not cloud_dir.is_dir():
        return False
    with APPEND_LOCK:  # a log written during the copy waits, so it is never left out of it
        if dest.exists() and loc.stat().st_mtime <= dest.stat().st_mtime + 0.001:
            return False
        _copy_whole(loc, dest)
    return True


def pull_if_changed(db_path: Optional[str] = None) -> Optional[Dict[str, Any]]:
    """
    Section 4n.3: on launch and when another device's file changes, read it.
    Cheap enough to call on every state request: one folder listing. This Mac's own file goes
    the other way first, when it changed.
    """
    global _last_remote_signature
    if not can_write():
        return None  # the other app pulls
    try:
        cloud_dir = resolve_icloud_path(None, db_path=db_path) / "events"
        if not cloud_dir.is_dir():
            return None
        push_own_log(cloud_dir)
        signature = tuple(sorted((f.name, f.stat().st_size, int(f.stat().st_mtime))
                                 for f in cloud_dir.glob("*.jsonl") if f.stem != "mac"))
        if signature == _last_remote_signature:
            return None
        if not signature:
            _last_remote_signature = signature
            return None
        result = sync_device_events(db_path=db_path)
        _last_remote_signature = signature  # only a pull that worked: a failed one is tried again
        return result
    except Exception:
        return None  # iCloud can be offline; the Mac keeps working and syncs later


def get_sync_status(
    db_path: Optional[str] = None,
    icloud_dir: Optional[str] = None,
    local_events_dir: Optional[str] = None
) -> Dict[str, Any]:
    """
    Returns current sync diagnostics: iCloud path, last sync timestamp,
    active device logs found, and summary.json file status.
    """
    cloud_path = resolve_icloud_path(icloud_dir, db_path=db_path)
    loc_dir = Path(local_events_dir) if local_events_dir else get_events_dir()

    conn = init_db(db_path)
    row = conn.execute("SELECT value FROM settings WHERE key = 'last_sync_timestamp'").fetchone()
    cfg_row = conn.execute("SELECT value FROM settings WHERE key = 'icloud_folder'").fetchone()
    conn.close()

    last_sync = row["value"] if row else None
    configured_folder = cfg_row["value"] if cfg_row else str(cloud_path)

    summary_file = cloud_path / "summary.json"
    has_summary = summary_file.exists()

    # Find devices in local and cloud
    local_devices = sorted(f.stem for f in loc_dir.glob("*.jsonl"))
    cloud_events = cloud_path / "events"
    cloud_devices = sorted(f.stem for f in cloud_events.glob("*.jsonl")) if cloud_events.exists() else []

    all_devices = sorted(list(set(local_devices + cloud_devices)))

    return {
        "is_configured": True,
        "icloud_path": str(cloud_path),
        "configured_folder": configured_folder,
        "last_sync": last_sync,
        "has_summary_file": has_summary,
        "summary_file_size": summary_file.stat().st_size if has_summary else 0,
        "summary_last_modified": datetime.fromtimestamp(summary_file.stat().st_mtime, timezone.utc).isoformat() if has_summary else None,
        "known_devices": all_devices,
        "local_devices": local_devices,
        "cloud_devices": cloud_devices
    }
