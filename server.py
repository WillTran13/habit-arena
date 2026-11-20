"""
Habit Arena Local Web Server.
Built with Python 3 standard library http.server.
Zero external dependencies required.
"""

import http.server
import socketserver
import json
import urllib.parse
from typing import Any
from pathlib import Path
from datetime import datetime, timezone
import sys

# Add project root to path
ROOT_DIR = Path(__file__).parent
sys.path.insert(0, str(ROOT_DIR))

from core.events import create_event, append_event, rebuild_database
from core.queries import get_current_app_state
from core.codex import get_codex_chapters
from core.scoring import score_match, calculate_rank, load_rules
from core.streaks import to_logical_day, to_logical_week_start
from core.database import init_db
from core.tree import update_node_state, parse_quick_capture
from core.promotions import check_promotion
from core.banked import export_match_to_banked
from core.vitality import log_care_action, accept_overload_rest_day
from core.stats import compute_stats_summary, compute_weekly_recap, submit_checkup
from core.deadlines import get_deadlines_summary, toggle_busy_day, start_clash, finish_clash
from core.seasons import generate_season_recap, generate_year_wrapped, get_unlocks_status, check_and_apply_season_transition
from core.backup import create_backup, list_backups, restore_backup
from core.sync import generate_summary_json, export_summary_json, sync_device_events, get_sync_status
from shortcuts.generate_shortcuts import get_shortcut_recipes, simulate_shortcut_event
from core.trello import fetch_trello_in_progress_cards, import_trello_cards

STATIC_DIR = ROOT_DIR / "static"


class HabitArenaHandler(http.server.SimpleHTTPRequestHandler):
    def __init__(self, *args, **kwargs):
        super().__init__(*args, directory=str(STATIC_DIR), **kwargs)

    def do_GET(self):
        parsed = urllib.parse.urlparse(self.path)
        path = parsed.path

        if path == "/api/state":
            self.send_json_response(get_current_app_state())
        elif path == "/api/codex":
            self.send_json_response({"chapters": get_codex_chapters()})
        elif path == "/api/rules":
            self.send_json_response(load_rules())
        elif path == "/api/locales":
            locales_file = ROOT_DIR / "locales" / "en.json"
            with open(locales_file, "r", encoding="utf-8") as f:
                self.send_json_response(json.load(f))
        elif path == "/api/stats":
            qs = urllib.parse.parse_qs(parsed.query)
            period = qs.get("period", ["season"])[0]
            champ_id = qs.get("champion_id", [None])[0]
            self.send_json_response(compute_stats_summary(period=period, champion_id=champ_id))
        elif path == "/api/checkup/recap":
            self.send_json_response(compute_weekly_recap())
        elif path == "/api/deadlines":
            self.send_json_response({"deadlines": get_deadlines_summary()})
        elif path == "/api/season/recap":
            qs = urllib.parse.parse_qs(parsed.query)
            s_num = int(qs.get("season", [1])[0])
            yr = int(qs.get("year", [datetime.now().year])[0])
            self.send_json_response(generate_season_recap(s_num, yr))
        elif path == "/api/year/wrapped":
            qs = urllib.parse.parse_qs(parsed.query)
            yr = int(qs.get("year", [datetime.now().year])[0])
            self.send_json_response(generate_year_wrapped(yr))
        elif path == "/api/unlocks":
            self.send_json_response(get_unlocks_status())
        elif path == "/api/backups":
            self.send_json_response({"backups": list_backups()})
        elif path == "/api/sync/status":
            self.send_json_response(get_sync_status())
        elif path == "/api/sync/summary":
            self.send_json_response(generate_summary_json())
        elif path == "/api/shortcuts/recipes":
            self.send_json_response({"shortcuts": get_shortcut_recipes()})
        elif path == "/api/nfc/start":
            qs = urllib.parse.parse_qs(parsed.query)
            cid = qs.get("champion", [None])[0]
            self.send_json_response({"action": "start_match", "champion_id": cid, "state": get_current_app_state()})
        else:
            # Fallback to index.html for SPA routing
            if path == "/" or not (STATIC_DIR / path.lstrip("/")).exists():
                self.path = "/index.html"
            super().do_GET()

    def do_POST(self):
        parsed = urllib.parse.urlparse(self.path)
        path = parsed.path
        body = self.read_json_body()

        if path == "/api/champions":
            self.handle_create_champion(body)
        elif path == "/api/champions/update":
            self.handle_update_champion(body)
        elif path == "/api/matches/finish":
            self.handle_finish_match(body)
        elif path == "/api/tasks":
            self.handle_create_task(body)
        elif path == "/api/tasks/complete":
            self.handle_complete_task(body)
        elif path == "/api/care" or path == "/api/care/log":
            self.handle_log_care(body)
        elif path == "/api/care/rest-day":
            self.handle_rest_day(body)
        elif path == "/api/nodes/create":
            self.handle_create_node(body)
        elif path == "/api/nodes/update":
            self.handle_update_node(body)
        elif path == "/api/quick-capture":
            self.handle_quick_capture(body)
        elif path == "/api/shutdown":
            self.handle_shutdown(body)
        elif path == "/api/settings":
            self.handle_settings(body)
        elif path == "/api/checkup/submit":
            self.handle_submit_checkup(body)
        elif path == "/api/deadlines":
            self.handle_create_deadline(body)
        elif path == "/api/deadlines/complete":
            self.handle_complete_deadline(body)
        elif path == "/api/busy-days/toggle":
            self.handle_toggle_busy_day(body)
        elif path == "/api/clash/start":
            self.handle_start_clash(body)
        elif path == "/api/clash/finish":
            self.handle_finish_clash(body)
        elif path == "/api/season/transition":
            res = check_and_apply_season_transition()
            res["state"] = get_current_app_state()
            self.send_json_response(res)
        elif path == "/api/backups/create":
            res = create_backup()
            res["backups"] = list_backups()
            self.send_json_response(res)
        elif path == "/api/backups/restore":
            fp = body.get("file_path", "")
            res = restore_backup(fp)
            res["state"] = get_current_app_state()
            self.send_json_response(res)
        elif path == "/api/sync/export":
            res = export_summary_json()
            self.send_json_response(res)
        elif path == "/api/sync/pull":
            res = sync_device_events()
            res["state"] = get_current_app_state()
            self.send_json_response(res)
        elif path == "/api/shortcuts/simulate":
            sid = body.get("shortcut_id", "start_match")
            params = body.get("params", {})
            ev = simulate_shortcut_event(sid, params)
            rebuild_database()
            self.send_json_response({"success": True, "event": ev, "state": get_current_app_state()})
        elif path == "/api/trello/import":
            api_key = body.get("api_key", "")
            token = body.get("token", "")
            list_id = body.get("list_id", "")
            champ_id = body.get("champion_id", "vitality")
            cards = body.get("cards")
            if not cards and api_key and token and list_id:
                cards = fetch_trello_in_progress_cards(api_key, token, list_id)
            res = import_trello_cards(cards or [], default_champion_id=champ_id)
            res["state"] = get_current_app_state()
            self.send_json_response(res)
        else:
            self.send_error(404, "Endpoint not found")

    def read_json_body(self) -> dict:
        content_length = int(self.headers.get("Content-Length", 0))
        if content_length > 0:
            raw_body = self.rfile.read(content_length).decode("utf-8")
            try:
                return json.loads(raw_body)
            except Exception:
                return {}
        return {}

    def send_json_response(self, data: Any, status: int = 200):
        body = json.dumps(data, ensure_ascii=False).encode("utf-8")
        self.send_response(status)
        self.send_header("Content-Type", "application/json; charset=utf-8")
        self.send_header("Content-Length", str(len(body)))
        self.send_header("Access-Control-Allow-Origin", "*")
        self.end_headers()
        self.wfile.write(body)

    def handle_create_champion(self, body: dict):
        rules = load_rules()
        conn = init_db()
        active_cnt = conn.execute("SELECT COUNT(*) as cnt FROM champions WHERE is_benched = 0 AND is_vitality = 0 AND is_retired = 0").fetchone()["cnt"]
        conn.close()

        # Enforce max 5 active champions (section 4d)
        is_benched = body.get("is_benched", False)
        if not is_benched and active_cnt >= rules["limits"]["max_active_champions"]:
            is_benched = True  # Automatically benches if limit reached

        c_id = body.get("id") or f"c_{int(datetime.now().timestamp()*1000)}"
        c_data = {
            "id": c_id,
            "name": body.get("name", "New Champion"),
            "role": body.get("role", "Personal"),
            "mode": body.get("mode", "ranked"),
            "is_benched": is_benched,
            "banked_section": body.get("banked_section", "life"),
            "weekly_goal": int(body.get("weekly_goal", 4)),
            "default_duration": int(body.get("default_duration", 25)),
            "color": body.get("color", "#C8AA6E"),
            "icon": body.get("icon", "shield"),
            "is_vitality": False
        }

        ev = create_event("champion_created", c_data, device="mac")
        append_event(ev, device="mac")
        rebuild_database()

        self.send_json_response({
            "success": True,
            "champion": c_data,
            "state": get_current_app_state()
        })

    def handle_update_champion(self, body: dict):
        cid = body.get("id")
        if not cid:
            self.send_json_response({"error": "Missing champion id"}, status=400)
            return

        ev = create_event("champion_updated", body, device="mac")
        append_event(ev, device="mac")
        rebuild_database()

        self.send_json_response({
            "success": True,
            "state": get_current_app_state()
        })

    def handle_finish_match(self, body: dict):
        cid = body.get("champion_id")
        duration = int(body.get("duration_minutes", 25))
        outcome = body.get("outcome", "progress")
        note = body.get("note", "")
        blocker = body.get("blocker_note", "")

        conn = init_db()
        now_utc = datetime.now(timezone.utc)
        today_logical = to_logical_day(now_utc)

        # Count today's wins for this champion (daily cap check)
        today_wins = conn.execute("""
        SELECT COUNT(*) as cnt FROM matches
        WHERE champion_id = ? AND is_win = 1 AND DATE(start_time) = ?
        """, (cid, today_logical.isoformat())).fetchone()["cnt"]

        # Today focus minutes
        focus_mins = conn.execute("""
        SELECT SUM(duration_minutes) as sm FROM matches
        WHERE is_win = 1 AND DATE(start_time) = ?
        """, (today_logical.isoformat(),)).fetchone()["sm"] or 0

        # Calculate previous rank
        champ_matches = conn.execute("SELECT lp_earned FROM matches WHERE champion_id = ?", (cid,)).fetchall()
        prev_lp = sum(r["lp_earned"] for r in champ_matches)
        prev_rank = calculate_rank(prev_lp)

        # Score the match
        is_first_win = (today_wins == 0)
        res = score_match(
            duration_minutes=duration,
            outcome=outcome,
            is_first_win_of_day=is_first_win,
            champion_today_wins_so_far=today_wins,
            daily_focus_minutes_so_far=focus_mins
        )

        match_id = f"m_{int(datetime.now().timestamp()*1000)}"
        match_data = {
            "id": match_id,
            "champion_id": cid,
            "start_time": body.get("start_time", now_utc.isoformat()),
            "end_time": now_utc.isoformat(),
            "duration_minutes": duration,
            "outcome": outcome,
            "note": note,
            "blocker_note": blocker,
            "lp_earned": res.total_lp,
            "is_win": res.is_win
        }

        ev = create_event("match_finished", match_data, device="mac")
        append_event(ev, device="mac")
        rebuild_database()

        # Fetch champion details for Banked export
        c_row = conn.execute("SELECT name, banked_section FROM champions WHERE id = ?", (cid,)).fetchone()
        champ_name = c_row["name"] if c_row else "Champion"
        banked_sec = c_row["banked_section"] if c_row else "life"

        # Export to Banked.md if outcome is shipped (section 4g & 4m)
        banked_exported = False
        if outcome.lower() == "shipped":
            banked_exported = export_match_to_banked(
                file_path=None,
                champion_name=champ_name,
                banked_section=banked_sec,
                outcome=outcome,
                note=note,
                lp_earned=res.total_lp
            )

        # Check detailed promotion and mark progression
        new_lp = prev_lp + res.total_lp
        promo_info = check_promotion(prev_lp, new_lp, weekly_streak=6)

        conn.close()

        self.send_json_response({
            "success": True,
            "match": match_data,
            "victory": {
                "lp_earned": res.total_lp,
                "base_lp": res.base_lp,
                "shipped_bonus": res.shipped_bonus_lp,
                "first_win_bonus": res.first_win_bonus_lp,
                "is_promoted": promo_info.is_promoted,
                "is_tier_promotion": promo_info.is_tier_promotion,
                "is_apex_promotion": promo_info.is_apex_promotion,
                "animation_type": promo_info.animation_type,
                "prev_rank": promo_info.prev_rank.display_name,
                "new_rank": promo_info.new_rank.display_name,
                "prev_crest_tier": promo_info.prev_rank.crest_tier,
                "new_crest_tier": promo_info.new_rank.crest_tier,
                "marks_before": promo_info.marks_before,
                "marks_after": promo_info.marks_after,
                "marks": promo_info.new_rank.marks,
                "marks_total": promo_info.new_rank.marks_total,
                "marks_gained": promo_info.marks_gained,
                "is_win": res.is_win,
                "applied_daily_cap": res.applied_daily_cap,
                "banked_exported": banked_exported
            },
            "state": get_current_app_state()
        })

    def handle_create_task(self, body: dict):
        cid = body.get("champion_id")
        title = body.get("title", "New Task")
        size = body.get("size", "small")
        is_main = bool(body.get("is_main_quest", False))
        phys_action = body.get("physical_action", "")

        t_id = f"t_{int(datetime.now().timestamp()*1000)}"
        t_data = {
            "id": t_id,
            "champion_id": cid,
            "title": title,
            "size": size,
            "is_main_quest": is_main,
            "physical_action": phys_action,
            "due_date": body.get("due_date")
        }

        ev = create_event("task_created", t_data, device="mac")
        append_event(ev, device="mac")
        rebuild_database()

        self.send_json_response({
            "success": True,
            "task": t_data,
            "state": get_current_app_state()
        })

    def handle_complete_task(self, body: dict):
        t_id = body.get("id")
        if not t_id:
            self.send_json_response({"error": "Missing task id"}, status=400)
            return

        ev = create_event("task_completed", {"id": t_id, "done_at": datetime.now(timezone.utc).isoformat()}, device="mac")
        append_event(ev, device="mac")
        rebuild_database()

        self.send_json_response({
            "success": True,
            "state": get_current_app_state()
        })

    def handle_log_care(self, body: dict):
        action_type = body.get("action_type", "recall_break_finished")
        res = log_care_action(action_type)
        self.send_json_response({
            "success": True,
            "care_action": res,
            "state": get_current_app_state()
        })

    def handle_rest_day(self, body: dict):
        res = accept_overload_rest_day()
        self.send_json_response({
            "success": True,
            "rest_day": res,
            "state": get_current_app_state()
        })

    def handle_create_node(self, body: dict):
        cid = body.get("champion_id")
        title = body.get("title", "New Node")
        branch = body.get("branch_name", "Core")
        parent_id = body.get("parent_id")
        order_idx = int(body.get("order_index", 0))

        node_id = f"node_{int(datetime.now().timestamp()*1000)}"
        node_data = {
            "id": node_id,
            "champion_id": cid,
            "branch_name": branch,
            "parent_id": parent_id,
            "title": title,
            "state": "ready" if parent_id is None else "locked",
            "order_index": order_idx
        }

        ev = create_event("tree_node_created", node_data, device="mac")
        append_event(ev, device="mac")
        rebuild_database()

        self.send_json_response({
            "success": True,
            "node": node_data,
            "state": get_current_app_state()
        })

    def handle_update_node(self, body: dict):
        node_id = body.get("id")
        new_state = body.get("state", "ready")
        if not node_id:
            self.send_json_response({"error": "Missing node id"}, status=400)
            return

        res = update_node_state(node_id, new_state)
        res["state"] = get_current_app_state()
        self.send_json_response(res)

    def handle_quick_capture(self, body: dict):
        raw_text = body.get("text", "")
        if not raw_text:
            self.send_json_response({"error": "Empty capture text"}, status=400)
            return

        state = get_current_app_state()
        parsed = parse_quick_capture(raw_text, state["champions"])

        t_id = f"t_{int(datetime.now().timestamp()*1000)}"
        task_data = {
            "id": t_id,
            "champion_id": parsed["champion_id"],
            "title": parsed["title"],
            "size": parsed["size"],
            "due_date": parsed["due_date_hint"],
            "is_main_quest": body.get("is_main_quest", False)
        }

        ev = create_event("task_created", task_data, device="mac")
        append_event(ev, device="mac")
        rebuild_database()

        self.send_json_response({
            "success": True,
            "task": task_data,
            "state": get_current_app_state()
        })

    def handle_shutdown(self, body: dict):
        note = body.get("note", "")
        ev = create_event("shutdown_note_saved", {"note": note}, device="mac")
        append_event(ev, device="mac")
        rebuild_database()

        self.send_json_response({
            "success": True,
            "note": note,
            "state": get_current_app_state()
        })

    def handle_settings(self, body: dict):
        ev = create_event("settings_updated", body, device="mac")
        append_event(ev, device="mac")
        rebuild_database()

        self.send_json_response({
            "success": True,
            "state": get_current_app_state()
        })

    def handle_submit_checkup(self, body: dict):
        res = submit_checkup(body)
        res["state"] = get_current_app_state()
        self.send_json_response(res)

    def handle_create_deadline(self, body: dict):
        cid = body.get("champion_id")
        title = body.get("title", "")
        due_date = body.get("due_date", "")
        size = body.get("size", "medium")
        estimate = int(body.get("estimate_matches", 6))
        next_action = body.get("next_action", "")

        d_id = f"dl_{int(datetime.now().timestamp()*1000)}"
        ev = create_event("deadline_created", {
            "id": d_id,
            "champion_id": cid,
            "title": title,
            "due_date": due_date,
            "size": size,
            "estimate_matches": estimate,
            "next_action": next_action
        }, device="mac")
        append_event(ev, device="mac")
        rebuild_database()

        self.send_json_response({
            "success": True,
            "deadline_id": d_id,
            "state": get_current_app_state()
        })

    def handle_complete_deadline(self, body: dict):
        d_id = body.get("id")
        if d_id:
            ev = create_event("deadline_completed", {"id": d_id}, device="mac")
            append_event(ev, device="mac")
            rebuild_database()

        self.send_json_response({
            "success": True,
            "state": get_current_app_state()
        })

    def handle_toggle_busy_day(self, body: dict):
        date_str = body.get("date", datetime.now().strftime("%Y-%m-%d"))
        reason = body.get("reason", "")
        res = toggle_busy_day(date_str, reason)
        res["state"] = get_current_app_state()
        self.send_json_response(res)

    def handle_start_clash(self, body: dict):
        deadline_id = body.get("deadline_id")
        champion_id = body.get("champion_id")
        res = start_clash(deadline_id, champion_id)
        res["state"] = get_current_app_state()
        self.send_json_response(res)

    def handle_finish_clash(self, body: dict):
        clash_id = body.get("clash_id")
        is_vic = bool(body.get("is_victorious", True))
        res = finish_clash(clash_id, is_vic)
        res["state"] = get_current_app_state()
        self.send_json_response(res)


def run_server(port: int = 8080):
    handler = HabitArenaHandler
    # Check season transition on launch (Section 4f)
    try:
        check_and_apply_season_transition()
    except Exception as e:
        print(f"Season check notice: {e}")

    # Check weekly backup on launch (Section 4k #7)
    try:
        existing_backups = list_backups()
        if not existing_backups:
            create_backup()
    except Exception as e:
        print(f"Backup notice: {e}")

    # Enable address reuse
    socketserver.TCPServer.allow_reuse_address = True
    with socketserver.TCPServer(("", port), handler) as httpd:
        print(f"Habit Arena running at http://localhost:{port}")
        httpd.serve_forever()


if __name__ == "__main__":
    port = 8080
    if len(sys.argv) > 1:
        try:
            port = int(sys.argv[1])
        except ValueError:
            pass
    run_server(port)
