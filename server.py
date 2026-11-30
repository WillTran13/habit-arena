"""
Habit Arena local web server.

Python 3 standard library only. A small JSON API under /api/: the Python engine's door for the
tests, the contract and the parity tools. Listens on 127.0.0.1 (this Mac only) by default.
The web pages it used to serve (static/) were archived on November 25, 2026 (archive/web, see
archive/README.md); without them, every page answers with a short note.

Run:  python3 server.py [port] [--lan]
"""

import html
import http.server
import json
import os
import mimetypes
import sys
import threading
import urllib.parse
from datetime import datetime
from pathlib import Path
from typing import Any, Dict, Optional

ROOT_DIR = Path(__file__).resolve().parent
sys.path.insert(0, str(ROOT_DIR))

from core import paths  # noqa: E402
from core.backup import create_backup, ensure_backup, list_backups, restore_backup  # noqa: E402
from core import history  # noqa: E402
from core.recovery import last_drill  # noqa: E402
from core.timemachine import detect_last_backup  # noqa: E402
from core.banked import export_match_to_banked  # noqa: E402
from core.clock import now_utc, parse_ts  # noqa: E402
from core.horizon import created_day, parse_end_date  # noqa: E402
from core.codex import get_codex_chapters, get_changelog, write_codex_markdown  # noqa: E402
from core.database import init_db  # noqa: E402
from core.deadlines import (finish_clash, get_deadlines_summary, start_clash, toggle_busy_day)  # noqa: E402
from core.events import WriteRefused, append_event, can_write, create_event, new_id, rebuild_database, user_action  # noqa: E402
from core.events import _node_size as clean_node_size, _preset as clean_preset, _stretch_goal  # noqa: E402
from core.undo import UndoError, redo_action, undo_action  # noqa: E402
from core.health import REST, SHORT_NIGHT, busy_map, check_weeks  # noqa: E402
from core.schedule import clean_day, load_entries, plan_days, prefs_from  # noqa: E402
from core.focus import set_macos_focus_mode  # noqa: E402
from core.shop import ShopError, clean_wish, fund_amount, wishlist, world_projects  # noqa: E402
from core.profile import champion_profile, season_history  # noqa: E402
from core.queries import get_current_app_state  # noqa: E402
from core.scoring import load_rules, match_minutes, rank_progress  # noqa: E402
from core.seasons import (check_and_apply_season_transition, generate_season_recap,  # noqa: E402
                          generate_year_wrapped, get_season_for_date, get_unlocks_status)
from core.seasons_calc import parse_season_key  # noqa: E402
from core.streaks import to_logical_day  # noqa: E402
from core.stats import compute_stats_summary, compute_weekly_recap, submit_checkup  # noqa: E402
from core.sync import (export_summary_json, generate_summary_json, get_sync_status,  # noqa: E402
                       pull_if_changed, sync_device_events)
from core.tree import parse_quick_capture, update_node_state  # noqa: E402
from core.trello import fetch_trello_in_progress_cards, import_trello_cards  # noqa: E402
from core.vitality import CareRefused, accept_overload_rest_day, log_care_action, manual_care_type  # noqa: E402
from shortcuts.generate_shortcuts import get_shortcut_recipes, simulate_shortcut_event  # noqa: E402

STATIC_DIR = ROOT_DIR / "static"


def retired_page() -> bytes:
    """The note every page gets while the web pages are archived (its words: locales/en.json)."""
    with open(ROOT_DIR / "locales" / "en.json", "r", encoding="utf-8") as f:
        text = html.escape(json.load(f)["server"]["retired"])
    return ("<!doctype html><html lang='en'><head><meta charset='utf-8'><title>Habit Arena</title></head>"
            f"<body><p>{text}</p></body></html>").encode("utf-8")
mimetypes.add_type("text/javascript", ".js")
mimetypes.add_type("font/woff2", ".woff2")
mimetypes.add_type("application/manifest+json", ".webmanifest")

# Settings the app may change through /api/settings.
SETTINGS_KEYS = {
    "low_decision_mode", "capacity", "obsidian_vault", "icloud_folder", "focus_mode", "sound",
    "trello_api_key", "trello_token", "trello_list_id", "trello_champion_id", "year_goal", "reduce_motion",
    # Work schedule (Revision 3): default shift times, sleep, and prime hours by day type.
    "day_am_start", "day_am_end", "day_pm_start", "day_pm_end", "day_full_start", "day_full_end",
    "get_ready_minutes", "wind_down_minutes", "travel_minutes", "regular_bedtime",
    "prime_am_start", "prime_am_end", "prime_pm_start", "prime_pm_end",
    "prime_full_start", "prime_full_end", "prime_off_start", "prime_off_end",
    # Backups (Revision 6, D3): the Time Machine reminder, off until you turn it on.
    "tm_reminder",
}


def _event(event_type: str, data: Dict[str, Any]) -> Dict[str, Any]:
    return append_event(create_event(event_type, data))


def _shop() -> Dict[str, Any]:
    """The Wishlist, and the world projects in the regions the campaign has shown so far."""
    from core.content import campaign, campaign_today
    rebuild_database()
    conn = init_db()
    try:
        out = wishlist(conn)
        try:
            c = campaign(campaign_today())
            regions = c["world"]["regions"] if c.get("available") else []
            # Each region wears the colors of the season that took you there.
            shown = (c.get("past") or []) + ([c["current"]] if c.get("current") else [])
            colors = {x["region"]["id"]: {**x["theme"]["colors"], "mode": x["theme"].get("mode", "dark")} for x in shown}
            regions = [{**r, "colors": colors.get(r["id"])} for r in regions]
            out["projects_open"] = bool(c.get("current") or c.get("past"))
            out["climb_starts"] = (c.get("locked") or [{}])[0].get("starts")
        except Exception:
            regions = []
            out["projects_open"] = False
        out["projects"] = world_projects(conn, regions)
        return out
    finally:
        conn.close()


def _open_wish(wid: Optional[str]) -> Dict[str, Any]:
    """A wish that is still open (not claimed, not removed)."""
    w = next((x for x in _shop()["wishes"] if x["id"] == wid), None)
    if not w:
        raise ApiError("This reward is not on your list.", 404, "wish_not_found")
    return {"id": w["id"], "name": w["name"], "price": w["price"], "note": w["note"]}


def _champion(state: Dict[str, Any], cid: str) -> Optional[Dict[str, Any]]:
    return next((c for c in state["champions"] if c["id"] == cid), None)


def _focus(enabled: bool):
    """Turn macOS Focus on or off in the background, only if the user turned this option on."""
    conn = init_db()
    row = conn.execute("SELECT value FROM settings WHERE key = 'focus_mode'").fetchone()
    conn.close()
    if row and str(row["value"]).lower() == "true":
        threading.Thread(target=set_macos_focus_mode, args=(enabled,), daemon=True).start()


# The server answers requests on several threads. Two commands at once (a double click) both
# passed checks like "a match is already running" and both wrote: two matches ran. Commands now
# run one at a time, as in the Swift engine (an actor); state reads do not wait (November 23, 2026).
_COMMAND_LOCK = threading.Lock()


# Request keys that name a thing by its id. A list or a number there would be written into a
# line first, then refused by the database with a 500 (November 23, 2026), so every command
# refuses it before it starts. Swift: ID_KEYS in Commands.swift.
ID_KEYS = ("id", "champion_id", "deadline_id", "task_id", "main_quest_id", "start_id", "node_id",
           "clash_id", "action_id", "project_id", "parent_id", "list_id")


def _odd_id_key(body: Any) -> Optional[str]:
    """The first id key whose value is given but is not text (null is fine: it means none)."""
    if not isinstance(body, dict):
        return None
    return next((k for k in ID_KEYS if body.get(k) is not None and not isinstance(body.get(k), str)), None)


# Requests that log something become one undoable action (core/undo.py).
# Settings, match start, and Champion creation are not in the list: they are
# changed directly, ended with "End match", or retired.
ACTION_KINDS = {
    "/api/champions/update": "champion_changed",
    "/api/matches/finish": "match",
    "/api/tasks": "quest_added",
    "/api/tasks/update": "quest_edited",
    "/api/tasks/complete": "quest_done",
    "/api/tasks/reopen": "quest_reopened",
    "/api/tasks/archive": "quest_archived",
    "/api/tasks/main": "main_quest",
    "/api/care": "care",
    "/api/care/log": "care",
    "/api/care/rest-day": "rest_day",
    "/api/nodes/create": "node_added",
    "/api/nodes/update": "node_state",
    "/api/nodes/edit": "node_edited",
    "/api/quick-capture": "quest_added",
    "/api/shutdown": "shutdown_note",
    "/api/checkup/submit": "checkup",
    "/api/deadlines": "deadline_added",
    "/api/deadlines/update": "deadline_edited",
    "/api/deadlines/complete": "deadline_done",
    "/api/busy-days/toggle": "busy_day",
    "/api/clash/start": "clash_started",
    "/api/clash/finish": "clash_finished",
    "/api/codex/propose": "rule_proposed",
    "/api/trello/import": "trello_import",
    "/api/schedule/week": "schedule_week",
    "/api/schedule/day": "schedule_day",
    "/api/schedule/apply": "schedule_apply",
    "/api/backup/confirm": "backup_done",
    "/api/shop/wish": "wish_added",
    "/api/shop/wish/update": "wish_edited",
    "/api/shop/wish/remove": "wish_removed",
    "/api/shop/claim": "wish_claimed",
    "/api/shop/fund": "project_funded",
}


def _lookup(table: str, column: str, row_id: Optional[str]) -> Optional[str]:
    if not row_id:
        return None
    conn = init_db()
    row = conn.execute(f"SELECT {column} FROM {table} WHERE id = ?", (row_id,)).fetchone()
    conn.close()
    return row[column] if row else None


def _describe_action(ctx, path: str, body: Dict[str, Any], result: Dict[str, Any]) -> None:
    """Words for today's list: titles and names as they were at that moment."""
    v = ctx.vars
    kind = ctx.kind
    if kind == "match":
        vic = result.get("victory") or {}
        v.update(champion=vic.get("champion_name"), outcome=vic.get("outcome"), lp=vic.get("lp_earned"))
    elif kind in ("quest_added",) and result.get("task"):
        v.update(title=result["task"].get("title"))
    elif kind.startswith("quest_") or kind == "main_quest":
        v.update(title=body.get("title") or _lookup("tasks", "title", body.get("id")))
    elif kind == "care":
        care = result.get("care_action") or {}
        v.update(type=care.get("action_type") or body.get("action_type"), cp=care.get("cp_awarded"))
    elif kind in ("node_added", "node_state", "node_edited"):
        v.update(title=body.get("title") or _lookup("tree_nodes", "title", body.get("id")), state=body.get("state"))
    elif kind in ("deadline_added", "deadline_edited", "deadline_done"):
        v.update(title=body.get("title") or _lookup("deadlines", "title", body.get("id")))
    elif kind == "backup_done":
        v.update(n=result.get("reward", 0))
    elif kind == "project_funded":
        v.update(name=(result.get("project") or {}).get("name"), n=result.get("amount"))
    elif kind.startswith("wish_"):
        w = result.get("wish") or {}
        v.update(name=w.get("name") or body.get("name") or _lookup("wishes", "name", body.get("id")), price=w.get("price"))
    elif kind == "busy_day":
        v.update(date=result.get("date"), reason=result.get("reason"))
        if result.get("is_busy") is False:
            ctx.kind = "busy_day_off"
    elif kind == "clash_started":
        v.update(title=_lookup("deadlines", "title", body.get("deadline_id")))
    elif kind == "clash_finished":
        did = _lookup("clashes", "deadline_id", body.get("clash_id"))
        v.update(title=_lookup("deadlines", "title", did), victory=bool(body.get("is_victorious", True)))
    elif kind == "champion_changed":
        v.update(name=body.get("name") or _lookup("champions", "name", body.get("id")))
        if body.get("is_retired") is True:
            ctx.kind = "champion_retired"
        elif body.get("is_benched") is True:
            ctx.kind = "champion_benched"
        elif body.get("is_benched") is False:
            ctx.kind = "champion_activated"
    elif kind == "rule_proposed":
        v.update(title=str(body.get("what", ""))[:80])
    elif kind == "trello_import":
        v.update(n=result.get("imported_count", 0))
    elif kind == "schedule_week":
        v.update(date=result.get("week_start"), n=len(result.get("days") or []))
    elif kind == "schedule_day":
        v.update(date=result.get("date"), type=result.get("type"))
    elif kind == "schedule_apply":
        marked = result.get("marked") or []
        v.update(n=len(marked), date=marked[0]["date"] if len(marked) == 1 else None,
                 reason=marked[0]["reason"] if len(marked) == 1 else None)
        if len(marked) == 1:
            ctx.kind = "schedule_apply_one"
    for key in [k for k, val in v.items() if val is None]:
        del v[key]


def to_logical_day_now(rules) -> "date":
    """Today as a habit day (it starts at day_start_hour)."""
    from core.horizon import created_day as _day
    return _day(now_utc().isoformat(), rules.get("day_start_hour", 4))


def _clean_end_date(value, start) -> str:
    """A Target End Date: '' clears it; otherwise a real date on or after the horizon's first day."""
    if value is None or str(value).strip() == "":
        return ""
    end = parse_end_date(value)
    if end is None:
        raise ApiError("Pick a date for the Target End Date.", code="bad_end_date")
    if start is not None and end < start:
        raise ApiError("The Target End Date must be on or after the day the Champion started.", code="end_before_start")
    return end.isoformat()


class ApiError(Exception):
    def __init__(self, message: str, status: int = 400, code: str = "bad_request"):
        super().__init__(message)
        self.status = status
        self.code = code


# Who may call this server (section 4k, item 11). Any web page can send a request to
# http://localhost:8080, so the server checks two headers before it answers anything.
LOCAL_HOSTS = ("localhost", "127.0.0.1", "[::1]")
LAN_MODE = False   # True when started with --lan: other devices on the network may call in


def _name_of(host: str) -> str:
    """localhost:8080 -> localhost, [::1]:8080 -> [::1]"""
    if host.startswith("["):
        return host[:host.find("]") + 1]
    return host.split(":", 1)[0]


def request_allowed(host: Optional[str], origin: Optional[str], lan: bool) -> bool:
    """Host: without --lan the request must be addressed to this Mac by a local name, so a
    foreign name pointed at 127.0.0.1 (DNS rebinding) gets nothing. Origin: when a browser
    sends one, it must be the host the request went to, so another site cannot call in.
    Shortcuts, curl and menubar.py send no Origin."""
    host = (host or "").strip().lower()
    if not host:
        return False
    if not lan and _name_of(host) not in LOCAL_HOSTS:
        return False
    if origin is None:
        return True
    return urllib.parse.urlparse(origin.strip().lower()).netloc == host


class HabitArenaHandler(http.server.SimpleHTTPRequestHandler):
    def __init__(self, *args, **kwargs):
        super().__init__(*args, directory=str(STATIC_DIR), **kwargs)

    def log_message(self, fmt, *args):  # quiet console: only errors
        if args and str(args[1]).startswith(("4", "5")) and not str(args[1]).startswith("404"):
            super().log_message(fmt, *args)

    def end_headers(self):
        if not self.path.startswith("/api/"):
            self.send_header("Cache-Control", "no-cache")
        super().end_headers()

    def _foreign(self, head_only: bool = False) -> bool:
        """Refuses a request that is not from this app's own pages. True when refused."""
        headers = getattr(self, "headers", None)
        if headers is None:   # called in-process (apple/tools/commands.py), not from the network
            return False
        if request_allowed(headers.get("Host"), headers.get("Origin"), LAN_MODE):
            return False
        if head_only:
            self.send_response(403)
            self.end_headers()
        else:
            self.send_json({"success": False, "code": "foreign_request",
                            "error": "This address is not allowed. Open http://localhost:8080, "
                                     "or start with ./run.sh --lan to use another device."}, 403)
        return True

    def do_HEAD(self):
        if self._foreign(head_only=True):
            return
        super().do_HEAD()

    # ------------------------------------------------------------- GET
    def do_GET(self):
        if self._foreign():
            return
        parsed = urllib.parse.urlparse(self.path)
        path = parsed.path
        qs = urllib.parse.parse_qs(parsed.query)
        q = lambda k, d=None: qs.get(k, [d])[0]  # noqa: E731
        try:
            if path == "/api/state":
                pull_if_changed()  # picks up iPhone events when their file changes
                return self.send_json(get_current_app_state())
            if path == "/api/codex":
                return self.send_json({"chapters": get_codex_chapters(), "changelog": get_changelog()})
            if path == "/api/rules":
                return self.send_json(load_rules())
            if path == "/api/locales":
                with open(ROOT_DIR / "locales" / "en.json", "r", encoding="utf-8") as f:
                    return self.send_json(json.load(f))
            if path == "/api/stats":
                return self.send_json(compute_stats_summary(period=q("period", "season"), champion_id=q("champion_id")))
            if path == "/api/checkup/recap":
                return self.send_json(compute_weekly_recap())
            if path == "/api/deadlines":
                return self.send_json({"deadlines": get_deadlines_summary()})
            if path == "/api/shop":
                return self.send_json(_shop())
            if path == "/api/campaign/preview":
                # A season's look, for checking a theme. A sealed season only with HABIT_ARENA_DEV=1.
                from core.content import season as content_season, stage
                key = q("key") or ""
                s = content_season(key)
                if not s:
                    raise ApiError("Unknown season", 404, "not_found")
                from core.content import campaign_today
                if stage(key, campaign_today()) == "sealed" and os.environ.get("HABIT_ARENA_DEV") != "1":
                    raise ApiError("This season is still sealed.", 403, "sealed")
                return self.send_json({"key": key, "kind": s["kind"], "theme": s["theme"]})
            if path == "/api/campaign":
                # Season content of Vael: only what today may show (core/content.py).
                from core.content import campaign, campaign_today
                return self.send_json(campaign(campaign_today()))
            if path == "/api/season/recap":
                key = q("key")
                if key:
                    try:
                        year, season = parse_season_key(key)
                    except (ValueError, AttributeError):
                        raise ApiError("Unknown season", 400, "not_found")
                else:
                    current = get_season_for_date(to_logical_day(now_utc()))
                    try:
                        year, season = int(q("year", current.year)), int(q("season", current.season_number))
                    except ValueError:
                        raise ApiError("Unknown season", 400, "not_found")
                if not 1 <= year <= 9999 or abs(season) > 1_000_000:
                    raise ApiError("Unknown season", 400, "not_found")
                return self.send_json(self._season_recap(season, year))
            if path == "/api/season/history":
                return self.send_json(season_history())
            if path == "/api/year/wrapped":
                try:
                    year = int(q("year", to_logical_day(now_utc()).year))
                except ValueError:
                    raise ApiError("Unknown year", 400, "bad_request")
                if not 1 <= year <= 9999:
                    raise ApiError("Unknown year", 400, "bad_request")
                return self.send_json(self._year_wrapped(year))
            if path == "/api/schedule":
                return self.send_json(self._schedule(q("week")))
            if path == "/api/unlocks":
                return self.send_json(get_unlocks_status())
            if path.startswith("/api/champions/"):
                cid = urllib.parse.unquote(path.rsplit("/", 1)[-1])
                profile = champion_profile(cid)
                if profile is None:
                    raise ApiError("Champion not found", 404, "not_found")
                return self.send_json(profile)
            if path == "/api/backups":
                return self.send_json({"backups": list_backups()})
            if path == "/api/storage":
                return self.send_json(_storage_overview())
            if path == "/api/sync/status":
                return self.send_json(get_sync_status())
            if path == "/api/sync/summary":
                return self.send_json(generate_summary_json())
            if path == "/api/shortcuts/recipes":
                return self.send_json({"shortcuts": get_shortcut_recipes()})
            if path == "/api/quick-capture/preview":
                state = get_current_app_state()
                return self.send_json(parse_quick_capture(q("text", ""), state["champions"]))
            if path in ("/start", "/api/nfc/start"):
                # NFC tag or Shortcut: open http://localhost:8080/start?champion=ID
                cid = q("champion", "")
                self.send_response(302)
                self.send_header("Location", f"/?start={urllib.parse.quote(cid)}")
                self.end_headers()
                return
            if path.startswith("/api/"):
                raise ApiError("Endpoint not found", 404, "not_found")
        except ApiError as err:
            return self.send_json({"success": False, "error": str(err), "code": err.code}, err.status)
        except WriteRefused as err:  # the writer lock names the other app
            return self.send_json({"success": False, "error": str(err), "code": "read_only"}, 409)
        except Exception as err:  # keep the app usable; report the error to the screen
            return self.send_json({"success": False, "error": str(err), "code": "server_error"}, 500)

        # The web pages are archived (archive/web): every page gets a short note, the API stays.
        if not STATIC_DIR.is_dir():
            body = retired_page()
            self.send_response(200)
            self.send_header("Content-Type", "text/html; charset=utf-8")
            self.send_header("Content-Length", str(len(body)))
            self.end_headers()
            self.wfile.write(body)
            return None
        # Static files; unknown paths fall back to the app shell.
        if path == "/" or not (STATIC_DIR / path.lstrip("/")).is_file():
            self.path = "/index.html"
        return super().do_GET()

    # ------------------------------------------------------------ POST
    def do_POST(self):
        if self._foreign():
            return
        path = urllib.parse.urlparse(self.path).path
        body = self.read_json_body()
        routes = {
            "/api/champions": self.create_champion,
            "/api/champions/update": self.update_champion,
            "/api/matches/start": self.start_match,
            "/api/matches/finish": self.finish_match,
            "/api/matches/cancel": self.cancel_match,
            "/api/tasks": self.create_task,
            "/api/tasks/update": self.update_task,
            "/api/tasks/complete": self.complete_task,
            "/api/tasks/reopen": self.reopen_task,
            "/api/tasks/archive": self.archive_task,
            "/api/tasks/main": self.set_main_quest,
            "/api/care": self.log_care,
            "/api/care/log": self.log_care,
            "/api/care/rest-day": self.rest_day,
            "/api/overload/dismiss": self.dismiss_overload,
            "/api/nodes/create": self.create_node,
            "/api/nodes/update": self.update_node,
            "/api/nodes/edit": self.edit_node,
            "/api/quick-capture": self.quick_capture,
            "/api/shutdown": self.shutdown_note,
            "/api/settings": self.save_settings,
            "/api/checkup/submit": self.submit_checkup,
            "/api/deadlines": self.create_deadline,
            "/api/deadlines/update": self.update_deadline,
            "/api/deadlines/complete": self.complete_deadline,
            "/api/busy-days/toggle": self.toggle_busy,
            "/api/clash/start": self.start_clash,
            "/api/clash/finish": self.finish_clash,
            "/api/season/transition": self.season_transition,
            "/api/season/recap-seen": self.recap_seen,
            "/api/rank-recalibration/seen": self.rank_recalibration_seen,
            "/api/codex/propose": self.propose_rule,
            "/api/backups/create": self.backup_now,
            "/api/history/run": lambda b: {"history": history.snapshot(), "storage": _storage_overview()},
            "/api/storage/reveal": self.reveal,
            "/api/backup/confirm": self.backup_confirm,
            "/api/backup/snooze": self.backup_snooze,
            "/api/backup/open-time-machine": self.open_time_machine,
            "/api/backups/restore": self.backup_restore,
            "/api/sync/export": lambda b: export_summary_json(),
            "/api/sync/pull": self.sync_pull,
            "/api/shortcuts/simulate": self.simulate_shortcut,
            "/api/trello/import": self.trello_import,
            "/api/actions/undo": self.undo,
            "/api/schedule/week": self.schedule_week,
            "/api/schedule/day": self.schedule_day,
            "/api/schedule/preview": self.schedule_preview,
            "/api/schedule/apply": self.schedule_apply,
            "/api/actions/redo": self.redo,
            "/api/shop/wish": self.add_wish,
            "/api/shop/wish/update": self.update_wish,
            "/api/shop/wish/remove": self.remove_wish,
            "/api/shop/claim": self.claim_wish,
            "/api/shop/fund": self.fund_project,
        }
        handler = routes.get(path)
        try:
            if handler is None:
                raise ApiError("Endpoint not found", 404, "not_found")
            odd = _odd_id_key(body)
            if odd:
                raise ApiError(f"{odd} must be text.", 400, "bad_request")
            with _COMMAND_LOCK:  # one command at a time: its checks and its lines go together
                kind = ACTION_KINDS.get(path)
                if kind:
                    with user_action(kind) as ctx:
                        result = handler(body) or {}
                        _describe_action(ctx, path, body, result)
                    if ctx.events:
                        result["action"] = ctx.info()
                        result["state"] = get_current_app_state()  # includes the new action
                else:
                    result = handler(body) or {}
                result.setdefault("success", True)
                if "state" not in result:
                    result["state"] = get_current_app_state()
            return self.send_json(result)
        except ApiError as err:
            return self.send_json({"success": False, "error": str(err), "code": err.code}, err.status)
        except WriteRefused as err:  # the writer lock names the other app
            return self.send_json({"success": False, "error": str(err), "code": "read_only"}, 409)
        except Exception as err:
            return self.send_json({"success": False, "error": str(err), "code": "server_error"}, 500)

    def read_json_body(self) -> Dict[str, Any]:
        length = int(self.headers.get("Content-Length", 0) or 0)
        if length <= 0:
            return {}
        try:
            data = json.loads(self.rfile.read(length).decode("utf-8"))
            return data if isinstance(data, dict) else {}
        except Exception:
            return {}

    def send_json(self, data: Any, status: int = 200):
        body = json.dumps(data, ensure_ascii=False, default=str).encode("utf-8")
        self.send_response(status)
        self.send_header("Content-Type", "application/json; charset=utf-8")
        self.send_header("Content-Length", str(len(body)))
        self.send_header("Cache-Control", "no-store")
        self.end_headers()
        self.wfile.write(body)

    # -------------------------------------------------------- champions
    def create_champion(self, body):
        rules = load_rules()
        name = str(body.get("name", "")).strip()
        if not name:
            raise ApiError("Give the Champion a name.", code="name_required")
        conn = init_db()
        active = conn.execute("SELECT COUNT(*) AS n FROM champions WHERE is_benched = 0 AND is_vitality = 0 "
                              "AND is_retired = 0").fetchone()["n"]
        conn.close()
        benched = bool(body.get("is_benched", False))
        auto_benched = False
        if not benched and active >= rules["limits"]["max_active_champions"]:
            benched = auto_benched = True  # section 4d: extra Champions go to the Bench
        cid = body.get("id") or new_id("c")
        data = {
            "id": cid, "name": name[:40], "role": body.get("role", "Personal"), "mode": "ranked",
            "is_benched": benched, "banked_section": body.get("banked_section", "life"),
            "weekly_goal": max(1, min(21, int(body.get("weekly_goal", 4)))),
            "default_duration": max(10, min(120, int(body.get("default_duration", rules["match"]["default_duration_minutes"])))),
            "color": body.get("color", "#C8AA6E"), "icon": body.get("icon", "shield"), "is_vitality": False,
        }
        if "rank_preset" in body:  # rank revamp: Light, Standard or Intense
            data["rank_preset"] = clean_preset(body["rank_preset"])
        if "parallel_branches" in body:  # one node In Progress per branch (several books at once)
            data["parallel_branches"] = bool(body["parallel_branches"])
        if "end_date" in body:  # a horizon: the Target End Date (core/horizon.py)
            data["end_date"] = _clean_end_date(body["end_date"], to_logical_day_now(rules))
        _event("champion_created", data)
        return {"champion": data, "auto_benched": auto_benched}

    def update_champion(self, body):
        cid = body.get("id")
        if not cid:
            raise ApiError("Missing champion id")
        if body.get("is_benched") is False or body.get("is_retired") is False:
            rules = load_rules()
            conn = init_db()
            row = conn.execute("SELECT is_benched, is_retired FROM champions WHERE id = ?", (cid,)).fetchone()
            active = conn.execute("SELECT COUNT(*) AS n FROM champions WHERE is_benched = 0 AND is_vitality = 0 "
                                  "AND is_retired = 0").fetchone()["n"]
            conn.close()
            if row and (row["is_benched"] or row["is_retired"]) and active >= rules["limits"]["max_active_champions"]:
                raise ApiError("Limit reached: 5 active Champions. Bench one first.", code="max_active")
        allowed = {k: v for k, v in body.items() if k in ("id", "name", "role", "icon", "color", "mode", "is_benched",
                                                          "weekly_goal", "default_duration", "is_retired",
                                                          "banked_section", "rank_preset", "parallel_branches",
                                                          "end_date")}
        if "rank_preset" in allowed:
            allowed["rank_preset"] = clean_preset(allowed["rank_preset"])
        if "end_date" in allowed:
            rules = load_rules()
            conn = init_db()
            row = conn.execute("SELECT created_at FROM champions WHERE id = ?", (cid,)).fetchone()
            conn.close()
            start = created_day(row["created_at"], rules.get("day_start_hour", 4)) if row else None
            allowed["end_date"] = _clean_end_date(allowed["end_date"], start or to_logical_day_now(rules))
        _event("champion_updated", allowed)
        return {}

    # ---------------------------------------------------------- matches
    def start_match(self, body):
        state = get_current_app_state()
        if state["active_match"]:
            raise ApiError("A match is already running.", code="match_running")
        cid = body.get("champion_id")
        champ = _champion(state, cid)
        if not champ or champ["is_vitality"]:
            raise ApiError("Pick a Champion first.", code="champion_required")
        rules = load_rules()
        warmup = bool(body.get("is_warmup"))
        energy = body.get("energy")
        planned = (rules["match"]["warmup_minutes"] if warmup
                   else int(body.get("planned_minutes") or match_minutes(champ["default_duration"], energy, rules)))
        # Rank revamp: a stretch goal set at the start counts the match x1.25, hit or missed.
        stretch = bool(body.get("stretch")) and not warmup
        # The same cleaning as the projection (core/events.py): a list or an object is no goal.
        goal = _stretch_goal(body.get("stretch_goal") or "", rules) or ""
        if stretch and not goal:
            raise ApiError("Write the stretch goal first.", code="stretch_goal_required")
        mid = new_id("m")
        started = {
            "id": mid, "champion_id": cid, "task_id": body.get("task_id"), "deadline_id": body.get("deadline_id"),
            "start_time": now_utc().isoformat(), "planned_duration_minutes": max(1, min(180, planned)),
            "is_warmup": warmup, "energy": energy,
        }
        if stretch:
            started.update({"stretch": True, "stretch_goal": goal})
        _event("match_started", started)
        _focus(True)
        return {"match_id": mid}

    def cancel_match(self, body):
        state = get_current_app_state()
        active = state["active_match"]
        if not active:
            return {}
        rules = load_rules()
        elapsed_min = active["elapsed_seconds"] // 60
        if elapsed_min >= rules["match"]["min_win_minutes"]:
            # 10 minutes or more is a win even when ended early (glossary: Win).
            raise ApiError("This match already counts. Pick an outcome to finish it.", code="counts_as_win")
        _event("match_canceled", {"id": active["id"], "elapsed_minutes": elapsed_min})
        _focus(False)
        return {"canceled": True, "elapsed_minutes": elapsed_min}

    def finish_match(self, body):
        rules = load_rules()
        before = get_current_app_state()
        active = before["active_match"]
        outcome = str(body.get("outcome", "progress")).lower()
        if outcome not in ("shipped", "progress", "stuck"):
            outcome = "progress"
        complete_task = bool(body.get("complete_task"))
        if complete_task:
            outcome = "shipped"  # section 4m: marking the linked quest done counts as Shipped

        if active:
            cid = active["champion_id"]
            start_iso = active["start_time"]
            elapsed = max(0, active["elapsed_seconds"]) // 60
            duration = min(int(active["planned_minutes"]), elapsed)
            data = {"id": active["id"], "champion_id": cid, "start_time": start_iso,
                    "end_time": now_utc().isoformat(), "duration_minutes": duration,
                    "planned_minutes": active["planned_minutes"], "task_id": active["task_id"],
                    "deadline_id": active["deadline_id"], "is_warmup": active["is_warmup"]}
            if active.get("stretch"):
                result = str(body.get("stretch_result") or "").lower()
                data.update({"stretch": True, "stretch_goal": active.get("stretch_goal"),
                             "stretch_result": result if result in ("hit", "missed") else "missed"})
        else:
            # Direct log (older clients and the menu bar): a finished match with a length.
            cid = body.get("champion_id")
            if not _champion(before, cid):
                raise ApiError("No match is running.", code="no_match")
            duration = max(0, int(body.get("duration_minutes", rules["match"]["default_duration_minutes"])))
            start = parse_ts(body.get("start_time")) or now_utc()
            data = {"id": new_id("m"), "champion_id": cid, "start_time": start.isoformat(),
                    "end_time": now_utc().isoformat(), "duration_minutes": duration, "planned_minutes": duration,
                    "task_id": body.get("task_id")}
        data.update({"outcome": outcome, "note": str(body.get("note", ""))[:500],
                     "blocker_note": str(body.get("blocker_note", ""))[:300] if outcome == "stuck" else ""})
        _event("match_finished", data)
        task_id = data.get("task_id")
        if complete_task and task_id:
            _event("task_completed", {"id": task_id, "done_at": now_utc().isoformat()})
        _focus(False)

        after = get_current_app_state()
        victory = self._victory(before, after, data["id"], cid)
        if outcome == "shipped" and victory["is_win"]:
            champ = _champion(after, cid) or {}
            victory["banked_exported"] = export_match_to_banked(
                file_path=self._banked_path(), champion_name=champ.get("name", "Champion"),
                banked_section=champ.get("banked_section", "life"), outcome=outcome,
                note=data["note"] or (body.get("task_title") or ""), lp_earned=victory["lp_earned"])
        return {"match": data, "victory": victory, "state": after}

    def _banked_path(self) -> Optional[str]:
        conn = init_db()
        row = conn.execute("SELECT value FROM settings WHERE key = 'obsidian_vault'").fetchone()
        conn.close()
        if row and row["value"].strip():
            return str(Path(row["value"].strip()).expanduser() / "Banked.md")
        return str(paths.local_data_dir() / "Banked.md")

    def _victory(self, before, after, match_id, cid) -> Dict[str, Any]:
        b = _champion(before, cid) or {}
        a = _champion(after, cid) or {}
        conn = init_db()
        m = conn.execute("SELECT * FROM matches WHERE id = ?", (match_id,)).fetchone()
        bonus_rows = conn.execute("SELECT source, points FROM lp_ledger WHERE ref_id = ? AND source != 'match'",
                                  (match_id,)).fetchall()
        # Rank revamp: Embers follow reward points, not rank LP.
        reward = conn.execute("SELECT COALESCE(SUM(reward_points), 0) FROM lp_ledger WHERE ref_id = ?",
                              (match_id,)).fetchone()[0]
        conn.close()
        breakdown = json.loads(m["lp_breakdown"] or "{}") if m else {}
        rb, ra = b.get("rank", rank_progress(0)), a.get("rank", rank_progress(0))
        tier_up = ra["tier_index"] > rb["tier_index"]
        div_up = not tier_up and ra.get("division") != rb.get("division")
        apex_up = ra["is_apex"] and not rb["is_apex"]
        marks_gained = 0
        if not tier_up and not div_up:
            marks_gained = max(0, ra["marks"] - rb["marks"])
        anim = "apex_promo" if apex_up else "tier_promo" if tier_up else "division_promo" if div_up \
            else "mark_fill" if marks_gained else "lp_only" if (m and m["lp_earned"]) else "none"
        lp_total = a.get("season_lp", 0) - b.get("season_lp", 0)
        return {
            "match_id": match_id,
            "champion_id": cid,
            "champion_name": a.get("name"),
            "champion_color": a.get("color"),
            "is_win": bool(m and m["is_win"]),
            "duration_minutes": m["duration_minutes"] if m else 0,
            "outcome": m["outcome"] if m else None,
            "lp_earned": lp_total,
            "reward_points": int(reward or 0),
            "match_lp": m["lp_earned"] if m else 0,
            "breakdown": breakdown,
            "bonuses": [dict(r) for r in bonus_rows],
            "guard": m["guard"] if m else None,
            "prev_rank": rb, "new_rank": ra,
            "prev_lp": b.get("season_lp", 0), "new_lp": a.get("season_lp", 0),
            "marks_before": rb["marks"], "marks_after": ra["marks"], "marks_gained": marks_gained,
            "is_promoted": tier_up or div_up or apex_up, "is_tier_promotion": tier_up,
            "is_apex_promotion": apex_up, "animation_type": anim,
            "weekly_before": b.get("weekly"), "weekly_after": a.get("weekly"),
            "weekly_streak": a.get("weekly_streak"),
            "daily_streak_before": before["daily_streak"]["current"],
            "daily_streak_after": after["daily_streak"]["current"],
            "placements_left": a.get("placements_left", 0),
            "suggest_long_break": after["matches_in_row"] >= load_rules()["match"]["long_break_threshold_matches"],
        }

    # ------------------------------------------------------------ tasks
    def create_task(self, body):
        title = str(body.get("title", "")).strip()
        if not title:
            raise ApiError("Give the quest a title.", code="title_required")
        tid = new_id("t")
        data = {"id": tid, "champion_id": body.get("champion_id"), "title": title[:140],
                "size": body.get("size", "small"), "is_main_quest": bool(body.get("is_main_quest")),
                "physical_action": str(body.get("physical_action", ""))[:200], "due_date": body.get("due_date") or None,
                "node_id": body.get("node_id")}
        _event("task_created", data)
        return {"task": data}

    def update_task(self, body):
        if not body.get("id"):
            raise ApiError("Missing task id")
        _event("task_updated", {k: v for k, v in body.items()
                                if k in ("id", "title", "champion_id", "size", "due_date", "physical_action",
                                         "priority", "node_id")})
        return {}

    def complete_task(self, body):
        if not body.get("id"):
            raise ApiError("Missing task id")
        _event("task_completed", {"id": body["id"], "done_at": now_utc().isoformat()})
        return {}

    def reopen_task(self, body):
        _event("task_reopened", {"id": body.get("id")})
        return {}

    def archive_task(self, body):
        _event("task_updated", {"id": body.get("id"), "is_archived": True})
        return {}

    def set_main_quest(self, body):
        _event("main_quest_set", {"id": body.get("id")})
        return {}

    def quick_capture(self, body):
        text = str(body.get("text", "")).strip()
        if not text:
            raise ApiError("Type a quest first.", code="empty")
        state = get_current_app_state()
        parsed = parse_quick_capture(text, state["champions"])
        if not parsed["title"]:
            raise ApiError("Type a quest first.", code="empty")
        tid = new_id("t")
        data = {"id": tid, "champion_id": body.get("champion_id") or parsed["champion_id"], "title": parsed["title"],
                "size": parsed["size"], "due_date": parsed["due_date"],
                "is_main_quest": bool(body.get("is_main_quest") or parsed["is_main_quest"])}
        _event("task_created", data)
        return {"task": data, "parsed": parsed}

    # ------------------------------------------------------ care & tree
    def log_care(self, body):
        # Only the care you log by hand, and the break screen's recall break (manual_care_type).
        kind = body.get("action_type", "recall_break_finished")
        try:
            manual_care_type(kind, body.get("source"))
        except CareRefused as e:
            raise ApiError(str(e), code=e.code)
        res = log_care_action(kind)
        return {"care_action": res}

    def rest_day(self, body):
        return {"rest_day": accept_overload_rest_day()}

    def dismiss_overload(self, body):
        state = get_current_app_state()
        _event("settings_updated", {"overload_dismissed_week": state["now"]["week_start"]})
        return {}

    def create_node(self, body):
        cid = body.get("champion_id")
        title = str(body.get("title", "")).strip()
        branch = str(body.get("branch_name", "")).strip() or "Core"
        if not cid or not title:
            raise ApiError("A node needs a title.", code="title_required")
        conn = init_db()
        rules = load_rules()
        branches = {r["branch_name"] for r in conn.execute("SELECT DISTINCT branch_name FROM tree_nodes WHERE champion_id = ?", (cid,))}
        if branch not in branches and len(branches) >= rules["tree"]["max_branches"]:
            conn.close()
            raise ApiError(f"A tree has at most {rules['tree']['max_branches']} branches.", code="max_branches")
        last = conn.execute("""SELECT id, order_index, state FROM tree_nodes WHERE champion_id = ? AND branch_name = ?
                               ORDER BY order_index DESC LIMIT 1""", (cid, branch)).fetchone()
        conn.close()
        parent = last["id"] if last else None
        # The first node of a branch is ready; later nodes unlock when the one before is done.
        state = "ready" if (last is None or last["state"] == "done") else "locked"
        nid = new_id("node")
        data = {"id": nid, "champion_id": cid, "branch_name": branch[:40], "parent_id": parent,
                "title": title[:80], "state": state, "order_index": (last["order_index"] + 1) if last else 0}
        if "size" in body:  # rank revamp: the node bonus follows its size
            data["size"] = clean_node_size(body["size"])
        _event("tree_node_created", data)
        return {"node_id": nid}

    def update_node(self, body):
        if not body.get("id"):
            raise ApiError("Missing node id")
        res = update_node_state(body["id"], body.get("state", "ready"))
        if not res.get("success"):
            raise ApiError(res.get("error", "Could not change the node"), code=res.get("code", "node_error"))
        return res

    def edit_node(self, body):
        if not body.get("id"):
            raise ApiError("Missing node id")
        data = {k: v for k, v in body.items() if k in ("id", "title", "branch_name", "size")}
        if "size" in data:
            data["size"] = clean_node_size(data["size"])
        _event("tree_node_updated", data)
        return {}

    def shutdown_note(self, body):
        note = str(body.get("note", "")).strip()[:200]
        if not note:
            raise ApiError("Write the first step for tomorrow.", code="empty")
        _event("shutdown_note_saved", {"note": note})
        return {"note": note}

    def save_settings(self, body):
        clean = {k: (v if isinstance(v, str) else json.dumps(v) if isinstance(v, (dict, list)) else str(v).lower()
                     if isinstance(v, bool) else str(v)) for k, v in body.items() if k in SETTINGS_KEYS}
        if not clean:
            raise ApiError("Nothing to save.", code="empty")
        _event("settings_updated", clean)
        return {}

    def submit_checkup(self, body):
        return submit_checkup(body)

    # ------------------------------------------------------- deadlines
    def create_deadline(self, body):
        title = str(body.get("title", "")).strip()
        due = str(body.get("due_date", "")).strip()
        if not title or not due:
            raise ApiError("A deadline needs a title and a due date.", code="fields_required")
        rules = load_rules()
        size = body.get("size", "medium")
        estimate = int(body.get("estimate_matches") or rules["deadlines"]["sizes"].get(size, 6))
        did = new_id("dl")
        _event("deadline_created", {"id": did, "champion_id": body.get("champion_id"), "title": title[:120],
                                    "due_date": due[:10], "size": size, "estimate_matches": max(1, estimate),
                                    "next_action": str(body.get("next_action", ""))[:200]})
        return {"deadline_id": did}

    def update_deadline(self, body):
        if not body.get("id"):
            raise ApiError("Missing deadline id")
        _event("deadline_updated", {k: v for k, v in body.items()
                                    if k in ("id", "title", "due_date", "size", "estimate_matches", "next_action")})
        return {}

    def complete_deadline(self, body):
        if body.get("id"):
            _event("deadline_completed", {"id": body["id"]})
        return {}

    def toggle_busy(self, body):
        state = get_current_app_state()
        return toggle_busy_day(body.get("date") or state["now"]["logical_day"], body.get("reason", ""))

    def start_clash(self, body):
        res = start_clash(body.get("deadline_id"), body.get("champion_id"))
        if not res.get("success"):
            raise ApiError(res.get("error", "Could not start Clash"), code="clash_error")
        return res

    def finish_clash(self, body):
        return finish_clash(body.get("clash_id"), bool(body.get("is_victorious", True)))

    # ----------------------------------------------------------- rewards
    def add_wish(self, body):
        try:
            w = clean_wish(body)
        except ShopError as err:
            raise ApiError(str(err), code=err.code)
        w["id"] = new_id("wish")
        _event("wish_added", w)
        return {"wish": w, "shop": _shop()}

    def update_wish(self, body):
        wish = _open_wish(body.get("id"))
        try:
            changes = clean_wish(body, partial=True)
        except ShopError as err:
            raise ApiError(str(err), code=err.code)
        if changes:
            _event("wish_updated", {"id": wish["id"], **changes})
        return {"wish": {**wish, **changes}, "shop": _shop()}

    def remove_wish(self, body):
        wish = _open_wish(body.get("id"))
        _event("wish_removed", {"id": wish["id"]})
        return {"wish": wish, "shop": _shop()}

    def claim_wish(self, body):
        """You bought it in real life: its price leaves your Embers."""
        wish = _open_wish(body.get("id"))
        shop = _shop()
        if shop["embers"]["balance"] < wish["price"]:
            raise ApiError(f"You need {wish['price'] - shop['embers']['balance']} more Embers.", code="not_enough_embers")
        _event("wish_claimed", {"id": wish["id"], "price": wish["price"]})
        after = _shop()
        return {"wish": wish, "shop": after, "balance_before": shop["embers"]["balance"]}

    def fund_project(self, body):
        """Put Embers into a world project. When the funds reach the cost, it is built."""
        shop = _shop()
        project = next((p for r in shop["projects"]["regions"] for p in r["projects"] if p["id"] == body.get("id")), None)
        if not project:
            raise ApiError("This project is not open yet.", 404, "project_not_found")
        try:
            amount = fund_amount(body.get("amount"), project["left"], shop["embers"]["balance"])
        except ShopError as err:
            raise ApiError(str(err), code=err.code)
        _event("project_funded", {"id": new_id("fund"), "project_id": project["id"], "amount": amount})
        after = _shop()
        done = next(p for r in after["projects"]["regions"] for p in r["projects"] if p["id"] == project["id"])
        region = next(r for r in after["projects"]["regions"] if any(p["id"] == project["id"] for p in r["projects"]))
        return {"project": done, "region": {"id": region["id"], "name": region["name"]}, "amount": amount,
                "built_now": done["done"], "shop": after}

    # ---------------------------------------------------------- schedule
    def schedule_week(self, body):
        """Save many days at once. Each day: date, type (am, pm, full, off, unset), optional start and end."""
        given = body.get("days")
        days = [clean_day(x) for x in (given if isinstance(given, list) else []) if isinstance(x, dict)]
        days = [d for d in days if d]
        if not days:
            raise ApiError("Pick a shift for at least one day.", code="schedule_empty")
        week_start = body.get("week_start") or min(d["date"] for d in days)
        _event("schedule_week_set", {"week_start": week_start, "days": days})
        return {"week_start": week_start, "days": days}

    def schedule_day(self, body):
        day = clean_day(body)
        if not day:
            raise ApiError("Pick a date and a shift.", code="schedule_empty")
        _event("schedule_day_set", day)
        return day

    # -------------------------------------------------------- undo, redo
    def undo(self, body):
        try:
            return {"action": undo_action(body.get("action_id"))}
        except UndoError as err:
            raise ApiError(str(err), 409, err.code)

    def redo(self, body):
        try:
            return {"action": redo_action(body.get("action_id"))}
        except UndoError as err:
            raise ApiError(str(err), 409, err.code)

    def schedule_apply(self, body):
        """Apply healthy-week suggestions you approved: mark rest days and Busy days. Never changes a shift."""
        reasons = {"rest": REST, "busy": SHORT_NIGHT}
        marked, seen = [], set()
        for item in body.get("items") or []:
            if not isinstance(item, dict) or item.get("kind") not in reasons:
                continue
            day = clean_day({"date": item.get("date"), "type": "off"})
            if not day or day["date"] in seen:
                continue
            seen.add(day["date"])
            marked.append({"date": day["date"], "reason": reasons[item["kind"]]})
        if not marked:
            raise ApiError("Nothing to apply.", code="apply_empty")
        for m in marked:
            _event("busy_day_marked", m)
        return {"marked": marked}

    def schedule_preview(self, body):
        """The same two weeks with unsaved changes on top. Nothing is saved."""
        given = body.get("days")
        changes = [clean_day(x) for x in (given if isinstance(given, list) else []) if isinstance(x, dict)]
        week = body.get("week_start")
        data = self._schedule(str(week) if week else None, [c for c in changes if c])
        data["state"] = None  # a preview never changes the app state
        return data

    def _schedule(self, week: Optional[str], overrides: Optional[list] = None) -> Dict[str, Any]:
        """Two weeks of day plans (shift, bedtime, sleep, prime hours) from a Monday."""
        from datetime import date as _date, timedelta as _td
        from core.streaks import week_start_of
        try:
            start = week_start_of(_date.fromisoformat(week) if week else to_logical_day(now_utc()))
        except (ValueError, TypeError):
            raise ApiError("Unknown week", 400, "bad_request")
        conn = init_db()
        settings = {r["key"]: r["value"] for r in conn.execute("SELECT key, value FROM settings")}
        entries = load_entries(conn, start - _td(days=1), start + _td(days=15))
        conn.close()
        for c in overrides or []:
            d = _date.fromisoformat(c["date"])
            if c["type"] == "unset":
                entries.pop(d, None)
            else:
                entries[d] = {"type": c["type"], "start": c["start"], "end": c["end"]}
        prefs = prefs_from(settings.get)
        days = plan_days((start + _td(days=i) for i in range(14)), entries, prefs)
        conn = init_db()
        today = to_logical_day(now_utc())
        health = check_weeks(conn, [start, start + _td(days=7)], entries, prefs, today)
        busy = {d.isoformat(): r for d, r in busy_map(conn, start, start + _td(days=13)).items()}
        conn.close()
        return {"week_start": start.isoformat(), "days": days, "health": health, "busy": busy,
                "defaults": {t: prefs["types"][t] for t in prefs["types"]}}

    # ---------------------------------------------------------- seasons
    def _season_recap(self, season: int, year: int) -> Dict[str, Any]:
        conn = init_db()
        row = conn.execute("SELECT snapshot_data FROM season_snapshots WHERE season_number = ? AND year = ?",
                           (season, year)).fetchone()
        conn.close()
        if row:
            data = json.loads(row["snapshot_data"])
            data["frozen"] = True
            return data
        return generate_season_recap(season, year)

    def _year_wrapped(self, year: int) -> Dict[str, Any]:
        conn = init_db()
        row = conn.execute("SELECT snapshot_data FROM year_snapshots WHERE year = ?", (year,)).fetchone()
        conn.close()
        data = json.loads(row["snapshot_data"]) if row else generate_year_wrapped(year)
        # The goal card always shows the latest goal the user wrote.
        conn = init_db()
        goal = conn.execute("SELECT value FROM settings WHERE key = 'year_goal'").fetchone()
        conn.close()
        for card in data.get("cards", []):
            if card.get("input") == "year_goal" and goal and goal["value"]:
                card["stat"] = goal["value"]
        return data

    def season_transition(self, body):
        return check_and_apply_season_transition()

    def recap_seen(self, body):
        _event("settings_updated", {"pending_recap": ""})
        return {}

    def rank_recalibration_seen(self, body):
        """The one-time "ranks were recalculated" note is read. Not in the log: it is cache bookkeeping."""
        conn = init_db()
        try:
            with conn:
                conn.execute("DELETE FROM meta WHERE key = 'rank_recalibration'")
        finally:
            conn.close()
        return {}

    def propose_rule(self, body):
        what = str(body.get("what", "")).strip()
        if not what:
            raise ApiError("Write what should change.", code="empty")
        _event("changelog_entry", {"id": new_id("rule"), "date": to_logical_day(now_utc()).isoformat(),
                                   "rule_name": f"{body.get('chapter_title', 'Codex')}: {what}"[:200],
                                   "reason": str(body.get("why", "")).strip()[:400]})
        return {}

    # ------------------------------------------------------ backup, sync
    def backup_now(self, body):
        res = create_backup()
        res["backups"] = list_backups()
        return res

    def backup_restore(self, body):
        name = Path(str(body.get("file_name", ""))).name
        target = paths.backups_dir() / name
        if not name or not target.is_file():
            raise ApiError("Backup file not found.", code="not_found")
        res = restore_backup(str(target))
        res["backups"] = list_backups()
        return res

    def reveal(self, body):
        """Show a data folder in Finder (macOS only; known folders only)."""
        lay = paths.layout()
        kind = str(body.get("kind", ""))
        target = {"history": str(history.history_dir())}.get(kind) or lay.get(kind)
        if kind not in ("events", "data", "backups", "cloud", "history") or not target:
            raise ApiError("Unknown folder", code="not_found")
        if sys.platform != "darwin" or paths.is_sandboxed():
            return {"path": target, "opened": False}
        import subprocess
        subprocess.Popen(["open", target])
        return {"path": target, "opened": True}

    def backup_confirm(self, body):
        """You made a Time Machine backup. macOS confirms the date when it will tell us."""
        from datetime import date as _date
        from core.shop import backup_bonus
        rules = load_rules()
        today = to_logical_day(now_utc())
        det = detect_last_backup(force=True)
        if det.get("date") and (today - _date.fromisoformat(det["date"])).days > 1:
            raise ApiError(f"Time Machine still shows {det['date']} as the last backup. Back up first, then tap Done.",
                           code="tm_not_recent")
        conn = init_db()
        before = backup_bonus(conn, rules)["total"]
        conn.close()
        _event("backup_confirmed", {"id": new_id("bk"), "backup_date": det.get("date") or today.isoformat(),
                                    "detected": bool(det.get("date"))})
        rebuild_database()
        conn = init_db()
        after = backup_bonus(conn, rules)["total"]
        conn.close()
        return {"reward": after - before, "backup_date": det.get("date") or today.isoformat()}

    def backup_snooze(self, body):
        from datetime import timedelta as _td
        days = int(load_rules()["backup"]["time_machine"].get("snooze_days", 7))
        until = (to_logical_day(now_utc()) + _td(days=days)).isoformat()
        _event("settings_updated", {"tm_reminder_snooze_until": until})
        return {"snoozed_until": until}

    def open_time_machine(self, body):
        if sys.platform != "darwin" or paths.is_sandboxed():
            return {"opened": False}
        import subprocess
        subprocess.Popen(["open", "x-apple.systempreferences:com.apple.Time-Machine-Settings.extension"])
        return {"opened": True}

    def sync_pull(self, body):
        return sync_device_events()

    def simulate_shortcut(self, body):
        ev = simulate_shortcut_event(body.get("shortcut_id", "start_match"), body.get("params", {}))
        rebuild_database()
        return {"event": ev}

    def trello_import(self, body):
        conn = init_db()
        s = {r["key"]: r["value"] for r in conn.execute("SELECT key, value FROM settings WHERE key LIKE 'trello_%'")}
        conn.close()
        cards = body.get("cards")
        if not cards:
            cards = fetch_trello_in_progress_cards(body.get("api_key") or s.get("trello_api_key", ""),
                                                   body.get("token") or s.get("trello_token", ""),
                                                   body.get("list_id") or s.get("trello_list_id", ""))
        champ = body.get("champion_id") or s.get("trello_champion_id") or None
        if not champ:
            state = get_current_app_state()
            champ = next((c["id"] for c in state["champions"] if not c["is_vitality"] and not c["is_benched"]), "vitality")
        return import_trello_cards(cards or [], default_champion_id=champ)


def _folder_info(folder: Path, pattern: str) -> Dict[str, Any]:
    try:
        files = sorted(folder.glob(pattern)) if folder.exists() else []
    except OSError:
        files = []
    return {"path": str(folder), "files": len(files), "bytes": sum(f.stat().st_size for f in files if f.is_file())}


def _storage_overview() -> Dict[str, Any]:
    """Settings, Data: where every kind of file lives and how each safety copy is doing (D2, D3)."""
    lay = paths.layout()
    rules = load_rules()
    events = _folder_info(Path(lay["events"]), "*.jsonl")
    events["count"] = 0
    for f in Path(lay["events"]).glob("*.jsonl"):
        try:
            events["count"] += sum(1 for line in f.read_text(encoding="utf-8").splitlines() if line.strip())
        except OSError:
            pass
    backups = list_backups()
    sync = {}
    try:
        sync = get_sync_status()
    except Exception:
        pass
    return {
        "configured": lay["configured"], "storage_file": lay["storage_file"],
        "events": events,
        "data": {"path": str(paths.db_file()), "bytes": paths.db_file().stat().st_size if paths.db_file().exists() else 0},
        "backups": {"path": lay["backups"], "count": len(backups), "newest": backups[0]["modified"] if backups else None,
                    "every_minutes": rules["backup"]["every_minutes"], "keep_all_hours": rules["backup"]["keep_all_hours"],
                    "keep_daily_days": rules["backup"]["keep_daily_days"], "keep_weekly_weeks": rules["backup"]["keep_weekly_weeks"]},
        "cloud": {"path": lay["cloud"], "last_sync": sync.get("last_sync"), "devices": sync.get("known_devices", [])},
        "history": history.status(),
        "drill": last_drill(),
        "time_machine": detect_last_backup(),
    }


def _safe(job):
    try:
        job()
    except Exception as err:  # a safety copy must never stop the app
        print(f"Housekeeping notice: {err}")


def _housekeeping():
    """While the app runs, every backup.every_minutes (an hour at most): the backup and the
    daily history copy, when due."""
    import time
    from core.scoring import rules_readonly
    while True:
        try:
            minutes = int(rules_readonly().get("backup", {}).get("every_minutes", 60))
        except Exception:
            minutes = 60
        time.sleep(60 * max(1, min(60, minutes)))
        for job in (ensure_backup, history.snapshot_if_due):
            _safe(job)


def run_server(port: int = 8080, host: str = "127.0.0.1"):
    global LAN_MODE
    LAN_MODE = host not in ("127.0.0.1", "localhost", "::1")
    if not can_write():
        print("Retired: the Mac app writes your data now (events/.writer names it). This web app only reads.\n"
              "The way back, if you ever need it: quit the Mac app, then python3 apple/tools/writer.py python")
    try:
        check_and_apply_season_transition()
    except Exception as err:
        print(f"Season check notice: {err}")
    try:
        ensure_backup()
    except Exception as err:
        print(f"Backup notice: {err}")
    pull_if_changed()  # read iPhone events on launch
    # The daily history copy can wait for the network, so it never holds up the launch.
    threading.Thread(target=lambda: _safe(history.snapshot_if_due), daemon=True).start()
    threading.Thread(target=_housekeeping, daemon=True).start()
    try:
        write_codex_markdown()
    except Exception:
        pass
    http.server.ThreadingHTTPServer.allow_reuse_address = True
    with http.server.ThreadingHTTPServer((host, port), HabitArenaHandler) as httpd:
        shown = "localhost" if host in ("127.0.0.1", "") else host
        print(f"Habit Arena running at http://{shown}:{port}")
        httpd.serve_forever()


if __name__ == "__main__":
    args = [a for a in sys.argv[1:] if not a.startswith("--")]
    port = int(args[0]) if args and args[0].isdigit() else 8080
    host = "0.0.0.0" if "--lan" in sys.argv else "127.0.0.1"
    run_server(port, host)
