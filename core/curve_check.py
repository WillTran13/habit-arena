"""
Curve check (section 4m, rule 7), rank revamp version (docs/RANK_REVAMP.md).

Each preset's ladder is a table of hours a week (rules "rank" > presets). For every
tier, a full 17-week season runs through the real LP ledger at that pace, with
30% Shipped, 60% Progress, 10% Stuck; matches of up to 45 minutes; first-win,
weekly goal, Balanced Week (50% of weeks), a Medium node per 6 focused hours, placements after
a reset, and one Clash Victory per season. The season LP at that pace is the
tier's line, so a typical season at those hours ends in that tier.

Run:  python3 -m core.curve_check          (report)
      python3 -m core.curve_check --apply  (write the lines to rules.json as start_lp)
"""

import json
import math
import os
import shutil
import sys
import tempfile
from collections import OrderedDict, defaultdict
from datetime import date, datetime, timedelta, timezone
from pathlib import Path
from typing import Any, Dict, List, Optional, Tuple

ROOT = Path(__file__).resolve().parent.parent
if str(ROOT) not in sys.path:
    sys.path.insert(0, str(ROOT))

from core.scoring import RULES_PATH, RankInfo, calculate_rank, load_rules, tier_table  # noqa: E402

OUTCOME_CYCLE = ["shipped", "progress", "progress", "shipped", "progress", "progress", "shipped",
                 "progress", "progress", "stuck"]  # 30% / 60% / 10%
SESSION_MINUTES = 45
NODE_EVERY_MINUTES = 6 * 60   # one Medium node per 6 focused hours (a node is a few matches of work)
PRESETS = ("light", "standard", "intense")


def _ts(d: date, hh: int, mm: int) -> str:
    return (datetime(d.year, d.month, d.day, hh, 0, tzinfo=timezone.utc) + timedelta(minutes=mm)).isoformat()


def _sessions(minutes_per_week: int) -> List[int]:
    """Matches of about 45 minutes that add up to the week's minutes."""
    total = max(0, int(minutes_per_week))
    if total == 0:
        return []
    n = max(1, int(round(total / float(SESSION_MINUTES))))
    base, extra = divmod(total, n)
    return [base + (1 if i < extra else 0) for i in range(n)]


def simulate_ledger_season(minutes_per_week: int, weeks: int = 17) -> int:
    """Season LP for one Champion after `weeks` weeks at a steady pace (UTC clock)."""
    from core.database import init_db
    from core.ledger import compute_ledger

    old_tz = os.environ.get("HABIT_ARENA_TZ")
    os.environ["HABIT_ARENA_TZ"] = "UTC"
    tmp = tempfile.mkdtemp(prefix="curve-")
    try:
        conn = init_db(str(Path(tmp) / "sim.db"))
        rules = load_rules()
        lengths = _sessions(minutes_per_week)
        goal = max(1, len(lengths))
        season_start = date(2027, 1, 1)          # Season 1 (17 weeks + 1 day)
        first_monday = season_start + timedelta(days=(7 - season_start.weekday()) % 7)
        created = "2026-12-01T09:00:00+00:00"    # existed last season: reset + placements apply
        conn.execute("""INSERT INTO champions (id, name, role, weekly_goal, created_at) VALUES ('c', 'Sim', 'School', ?, ?)""",
                     (goal, created))
        conn.execute("""INSERT INTO champions (id, name, role, weekly_goal, created_at, is_vitality)
                        VALUES ('vitality', 'Vitality', 'Health', 1, ?, 1)""", (created,))
        for key, val in (("weekly_goal", goal), ("mode", "ranked"), ("is_benched", 0), ("is_retired", 0)):
            conn.execute("INSERT INTO champion_history (champion_id, key, value, effective_at) VALUES ('c', ?, ?, ?)",
                         (key, str(val), created))
        per_day = defaultdict(int)
        for i in range(len(lengths)):
            per_day[i % 7] += 1
        reward_wins = sum(min(v, rules["limits"]["max_daily_lp_wins_per_champion"]) for v in per_day.values())
        est_week_reward = reward_wins * 26 + 30
        n = 0
        for w in range(weeks):
            monday = first_monday + timedelta(days=7 * w)
            for i, minutes in enumerate(lengths):
                day = monday + timedelta(days=i % 7)
                slot = i // 7
                outcome = OUTCOME_CYCLE[n % len(OUTCOME_CYCLE)]
                n += 1
                conn.execute("""INSERT INTO matches (id, champion_id, start_time, end_time, duration_minutes, outcome,
                                created_at) VALUES (?, 'c', ?, ?, ?, ?, ?)""",
                             (f"m{n}", _ts(day, 8 + slot, 0), _ts(day, 8 + slot, minutes), minutes, outcome,
                              _ts(day, 8 + slot, minutes)))
            if w % 2 == 0 and lengths:  # Balanced Week in half of the weeks
                runs = math.ceil(est_week_reward / 3 / rules["care_points"]["workout_or_run"]) + 1
                for r in range(runs):
                    day = monday + timedelta(days=r % 7)
                    conn.execute("INSERT INTO care_actions (id, action_type, created_at) VALUES (?, 'workout_or_run', ?)",
                                 (f"care{w}_{r}", _ts(day, 18, r // 7)))
            due = int((w + 1) * sum(lengths) // NODE_EVERY_MINUTES) - int(w * sum(lengths) // NODE_EVERY_MINUTES)
            for k in range(due):  # finished nodes keep pace with the hours (Medium)
                conn.execute("""INSERT INTO tree_nodes (id, champion_id, branch_name, title, state, created_at, done_at)
                                VALUES (?, 'c', 'B', 'Node', 'done', ?, ?)""",
                             (f"node{w}_{k}", created, _ts(monday + timedelta(days=2 + k % 5), 20, k)))
        if len(lengths) >= 2:  # one Clash Victory per season
            clash_day = first_monday + timedelta(days=7 * 9 + 4)
            conn.execute("""INSERT INTO deadlines (id, champion_id, title, due_date, created_at)
                            VALUES ('d', 'c', 'Deadline', ?, ?)""", (clash_day.isoformat(), created))
            conn.execute("""INSERT INTO clashes (id, champion_id, deadline_id, start_date, end_date, is_active,
                            is_victorious, finished_at, created_at) VALUES ('k', 'c', 'd', ?, ?, 0, 1, ?, ?)""",
                         ((clash_day - timedelta(days=6)).isoformat(), clash_day.isoformat(),
                          _ts(clash_day, 20, 0), created))
        conn.commit()
        last_day = first_monday + timedelta(days=7 * weeks - 1)
        res = compute_ledger(conn, today=last_day, now=datetime(last_day.year, last_day.month, last_day.day, 23, 0))
        conn.close()
        return sum(r[3] for r in res.rows if r[1] == "c" and r[5] == "2027-S1")
    finally:
        if old_tz is None:
            os.environ.pop("HABIT_ARENA_TZ", None)
        else:
            os.environ["HABIT_ARENA_TZ"] = old_tz
        shutil.rmtree(tmp, ignore_errors=True)


def simulate_full_season_curve(hours_per_week: float, weeks: int = 17, preset: str = "standard") -> Tuple[int, RankInfo]:
    lp = simulate_ledger_season(int(round(hours_per_week * 60)), weeks)
    return lp, calculate_rank(lp, current_weekly_streak=weeks, preset=preset)


def ladder_lines(preset: str, rules: Optional[Dict[str, Any]] = None) -> List[int]:
    """Iron 0, then each tier's season LP at its pace, rounded to 10 LP and always rising."""
    rules = rules or load_rules()
    hours = rules["rank"]["presets"][preset]["hours_per_week"]
    lines = [0]
    for h in hours[1:]:
        lp = simulate_ledger_season(int(round(h * 60))) // 10 * 10   # never above the pace, so it ends in the tier
        lines.append(max(lp, lines[-1] + 10))
    return lines


def run_all_paces(presets=("standard",)) -> List[Dict[str, Any]]:
    """Every tier's pace for the given presets, with the rank it ends in under the current lines."""
    rules = load_rules()
    results = []
    for preset in presets:
        hours = rules["rank"]["presets"][preset]["hours_per_week"]
        names = [t["name"] for t in tier_table(preset, rules)]
        for name, h in list(zip(names, hours))[1:]:
            lp, rank = simulate_full_season_curve(h, preset=preset)
            results.append({"preset": preset, "hours_per_week": h, "total_lp": lp, "rank": rank.display_name,
                            "tier": rank.tier, "expected_tier": name,
                            "description": f"{name} ({h} h/week, {preset})"})
    return results


def main(apply: bool = False):
    rules = load_rules()
    raw = json.loads(RULES_PATH.read_text(encoding="utf-8"), object_pairs_hook=OrderedDict)
    for preset in PRESETS:
        lines = ladder_lines(preset, rules)
        hours = rules["rank"]["presets"][preset]["hours_per_week"]
        print(f"\n{preset.title()}: tier, hours a week, season LP at that pace (the line), LP per focused hour")
        for t, h, lp in zip(tier_table(preset, rules), hours, lines):
            per_h = round(lp / (h * 17), 1) if h else 0
            print(f"  {t['name']:<12} {h:>6}  {lp:>7}  {per_h:>6}")
        raw["rank"]["presets"][preset]["start_lp"] = lines
    if apply:
        text = json.dumps(raw, indent=2, ensure_ascii=False) + "\n"
        text = text.replace('"free_break_minutes": [\n      5,\n      10,\n      15,\n      20\n    ],',
                            '"free_break_minutes": [5, 10, 15, 20],')
        for preset in PRESETS:
            lines = raw["rank"]["presets"][preset]["start_lp"]
            block = json.dumps(lines, indent=2).replace("\n", "\n        ")
            text = text.replace(block, json.dumps(lines), 1)
            hours = raw["rank"]["presets"][preset]["hours_per_week"]
            block = json.dumps(hours, indent=2).replace("\n", "\n        ")
            text = text.replace(block, json.dumps(hours), 1)
        RULES_PATH.write_text(text, encoding="utf-8")
        print("\nWrote the ladder lines to config/rules.json (rank > presets > start_lp)")


if __name__ == "__main__":
    main(apply="--apply" in sys.argv)
