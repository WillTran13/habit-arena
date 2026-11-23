"""
The Codex: the in-app rulebook (section 4h).

Chapter text lives in locales/en.json ("codex" > "chapters"), so wording can
change without code. Every number is a placeholder filled from
config/rules.json here, so the Codex can never go out of date.
Chapters are also written as Markdown files to data/codex/ for Obsidian.
"""

import json
from typing import Any, Dict, List

from core import paths
from core.paths import PROJECT_ROOT
from core.scoring import load_rules


def codex_values(rules: Dict[str, Any] = None) -> Dict[str, Any]:
    """Every live number a chapter may use, by placeholder name."""
    r = rules or load_rules()
    s, lim, care, m = r["scoring"], r["limits"], r["care_points"], r["match"]
    reset, dl, bal = r["season_reset"], r["deadlines"], r["balance"]
    tiers = {t["name"].lower(): t["start_lp"] for t in r["tiers"]}
    seasons = {f"s{x['season']}": x for x in r["seasons"]}

    def season_text(x):
        months = ["Jan", "Feb", "Mar", "Apr", "May", "Jun", "Jul", "Aug", "Sep", "Oct", "Nov", "Dec"]
        return f"{months[x['start_month'] - 1]} {x['start_day']} – {months[x['end_month'] - 1]} {x['end_day']}"

    v = {
        "day_start": f"{r['day_start_hour']:02d}:00",
        "match_default": m["default_duration_minutes"], "min_win": m["min_win_minutes"],
        "long_factor": f"{(m.get('energy_length') or {}).get('high', 1):g}", "long_max": m.get("long_match_max_minutes", 90),
        "warmup": m["warmup_minutes"], "recall": m["recall_break_minutes"], "long_break": m["long_break_minutes"],
        "long_break_after": m["long_break_threshold_matches"],
        "lp_shipped": s["outcome_lp"]["shipped"], "lp_progress": s["outcome_lp"]["progress"],
        "lp_stuck": s["outcome_lp"]["stuck"], "shipped_bonus": s["shipped_bonus_lp"],
        "first_win": s["first_win_of_day_bonus_lp"], "weekly_goal_bonus": s["weekly_goal_met_bonus_lp"],
        "balanced_bonus": s["balanced_week_bonus_lp"], "node_bonus": s["node_completed_bonus_lp"],
        "clash_bonus": s["clash_victory_bonus_lp"], "placements": s["placements_win_count"],
        "placements_mult": f"{s['placements_multiplier']:g}",
        "max_active": lim["max_active_champions"], "daily_cap": lim["max_daily_lp_wins_per_champion"],
        "focus_limit": f"{lim['daily_focus_hours_limit']:g}", "focus_limit_clash": f"{lim['daily_focus_hours_limit_clash']:g}",
        "bedtime_guard": f"{lim['bedtime_cutoff_hours']:g}", "max_shields": lim["max_shields"],
        "wins_per_shield": lim["wins_per_shield"], "max_cp": lim["max_daily_cp"],
        "cp_recall": care["recall_break_finished"], "cp_sleep": care["sleep_in_window"],
        "cp_workout": care["workout_or_run"], "cp_rest": care["planned_rest_day"],
        "cp_meal": care["meal_outside_people"], "cp_shutdown": care["shutdown_note"],
        "cp_checkup": care["weekly_checkup"],
        "target_cp": f"{bal['target_cp_percent']:g}", "balanced_min": f"{bal['balanced_week_min_cp_percent']:g}",
        "overload_cp": f"{bal['overload_warning_cp_percent']:g}", "overload_weeks": bal["overload_consecutive_weeks"],
        "inactive_days": bal["inactive_champion_days_hint"],
        "apex_streak": r["apex_weekly_streak_requirement"],
        "active_pct": int(reset["active_lp_multiplier"] * 100), "active_max": reset["active_max_lp"],
        "light_pct": int(reset["light_lp_multiplier"] * 100), "active_min_weeks": reset["active_min_weeks"],
        "yearly_pct": int(reset["yearly_reset_multiplier"] * 100), "yearly_max": reset["yearly_reset_max_lp"],
        "buffer_days": dl["buffer_days"], "size_small": dl["sizes"]["small"], "size_medium": dl["sizes"]["medium"],
        "size_large": dl["sizes"]["large"], "clash_days": dl["clash_max_duration_days"],
        "clash_trigger": dl["clash_trigger_days_before"], "clash_cooldown": dl["clash_recovery_cooldown_days"],
        "recovery_cp": f"{dl['recovery_cp_multiplier']:g}", "recovery_goal": int(dl["recovery_goal_factor"] * 100),
        "checkup_window": "Sunday 16:00 – Monday 23:59",
        "max_branches": r["tree"]["max_branches"], "min_branches": r["tree"]["min_branches"],
        "tier_scale": f"{r.get('tier_scale', 1.0):g}",
    }
    # Work schedule and sleep (Revision 3): the defaults from rules.json.
    sc = r.get("schedule", {})
    v.update({
        "sleep_target": f"{sc.get('sleep_target_hours', 7.5):g}", "travel": sc.get("travel_minutes", 0),
        "wind_down": sc.get("wind_down_minutes", 60), "get_ready": sc.get("get_ready_minutes", 60),
        "regular_bedtime": sc.get("regular_bedtime", "23:30"),
    })
    for key, w in r.get("prime_hours", {}).items():
        if isinstance(w, dict) and w.get("start"):
            v[f"prime_{key}"] = f"{w['start']}–{w['end']}"
    for name, lp in tiers.items():
        v[f"t_{name}"] = lp
    for key, x in seasons.items():
        v[f"{key}_theme"] = x["theme"]
        v[f"{key}_dates"] = season_text(x)
    mastery = r["mastery_levels"]
    shop = r["shop"]
    v.update(embers_per_point=shop["embers_per_point"], price_min=shop["price_min"], price_max=f"{shop['price_max']:,}",
             **{f"cost_{k}": f"{n:,}" for k, n in shop["project_costs"].items()})
    tm = r.get("backup", {}).get("time_machine", {})
    v.update(tm_reward=tm.get("reward_embers", 0), tm_every=tm.get("reward_every_days", 90))
    v["mastery_list"] = ", ".join(f"M{x['level']} {x['hours']}h" for x in mastery)
    v["milestones"] = ", ".join(f"{x['hours']}h" for x in r.get("unlocks", {}).get("milestones", []))
    # The wellbeing check (Swift app, Wellbeing.swift): its lines, for the Wellbeing chapter.
    for k, x in r.get("wellbeing", {}).items():
        if not k.startswith("_"):
            v[f"wb_{k}"] = f"{x:g}" if isinstance(x, float) else x
    return v


def _fmt(text: str, values: Dict[str, Any]) -> str:
    try:
        return text.format(**values)
    except (KeyError, IndexError, ValueError):
        return text


def _locale() -> Dict[str, Any]:
    with open(PROJECT_ROOT / "locales" / "en.json", "r", encoding="utf-8") as f:
        return json.load(f)


def get_codex_chapters() -> List[Dict[str, Any]]:
    """The chapters, with live numbers."""
    values = codex_values()
    chapters = []
    for ch in _locale()["codex"]["chapters"]:
        chapters.append({
            "id": ch["id"],
            "title": ch["title"],
            "one_line": _fmt(ch["one_line"], values),
            "how_it_works": [_fmt(x, values) for x in ch.get("how_it_works", [])],
            "numbers": [{"item": n["item"], "value": _fmt(n["value"], values)} for n in ch.get("numbers", [])],
            "example": _fmt(ch.get("example", ""), values),
            "related": ch.get("related", []),
        })
    return chapters


def get_changelog() -> List[Dict[str, Any]]:
    """Rule changes the user proposed, newest first (Codex chapter 11)."""
    from core.database import init_db
    conn = init_db()
    rows = [dict(r) for r in conn.execute("SELECT date, rule_name, reason FROM changelog ORDER BY created_at DESC")]
    conn.close()
    return rows


def write_codex_markdown() -> int:
    """Write each chapter as Markdown into data/codex/, so it opens in Obsidian too."""
    folder = paths.local_data_dir() / "codex"
    folder.mkdir(parents=True, exist_ok=True)
    chapters = get_codex_chapters()
    for i, ch in enumerate(chapters, start=1):
        lines = [f"# {ch['title']}", "", f"**In one line:** {ch['one_line']}", "", "## How it works", ""]
        lines += [f"{n}. {x}" for n, x in enumerate(ch["how_it_works"], start=1)]
        if ch["numbers"]:
            lines += ["", "## Numbers", "", "| Item | Value |", "| --- | --- |"]
            lines += [f"| {n['item']} | {n['value']} |" for n in ch["numbers"]]
        if ch["example"]:
            lines += ["", "## Example", "", ch["example"]]
        if ch["id"] == "changelog":
            entries = get_changelog()
            lines += ["", "## Entries", ""] + ([f"- {e['date']}: {e['rule_name']} — {e['reason']}" for e in entries]
                                              or ["- No changes yet."])
        (folder / f"{i:02d} {ch['title'].replace('/', '-')}.md").write_text("\n".join(lines) + "\n", encoding="utf-8")
    return len(chapters)
