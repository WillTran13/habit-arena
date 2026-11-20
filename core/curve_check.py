"""
Curve check (section 4m, rule 7).

Runs a full 17-week season through the real LP ledger with:
30% Shipped, 60% Progress, 10% Stuck; first-win, weekly goal, Balanced Week
(50% of weeks), a node every 2 weeks, placements after a reset, and one
Clash Victory per season. If a pace ends more than one division away from
the spec targets, all tier thresholds rise by the same percentage.

Run:  python3 -m core.curve_check          (report)
      python3 -m core.curve_check --apply  (write the scaled tiers to rules.json)
"""

import json
import math
import os
import sys
import tempfile
from collections import OrderedDict
from datetime import date, datetime, timedelta, timezone
from pathlib import Path
from typing import Any, Dict, List, Optional, Tuple

ROOT = Path(__file__).resolve().parent.parent
if str(ROOT) not in sys.path:
    sys.path.insert(0, str(ROOT))

from core.scoring import RULES_PATH, RankInfo, calculate_rank, load_rules  # noqa: E402

# Spec section 4: "Simulated 17-week season: 2 wins/week -> Gold II; 4 -> Emerald IV;
# 7 -> Diamond II; 10 -> Grandmaster; 14 -> Challenger."
SPEC_TARGETS: List[Tuple[int, str]] = [(2, "Gold II"), (4, "Emerald IV"), (7, "Diamond II"),
                                       (10, "Grandmaster"), (14, "Challenger")]
PACES = [(1, "Bronze"), (2, "Gold"), (3, "Platinum"), (4, "Emerald"), (6, "Diamond"), (7, "Diamond"),
         (10, "Grandmaster"), (14, "Challenger")]

OUTCOME_CYCLE = ["shipped", "progress", "progress", "shipped", "progress", "progress", "shipped",
                 "progress", "progress", "stuck"]  # 30% / 60% / 10%


def _ts(d: date, hh: int, mm: int) -> str:
    return datetime(d.year, d.month, d.day, hh, mm, tzinfo=timezone.utc).isoformat()


def simulate_ledger_season(wins_per_week: int, weeks: int = 17) -> int:
    """Season LP for one Champion after `weeks` weeks at a steady pace (UTC clock)."""
    from core.database import init_db
    from core.ledger import compute_ledger

    old_tz = os.environ.get("HABIT_ARENA_TZ")
    os.environ["HABIT_ARENA_TZ"] = "UTC"
    tmp = tempfile.mkdtemp(prefix="curve-")
    try:
        conn = init_db(str(Path(tmp) / "sim.db"))
        rules = load_rules()
        season_start = date(2027, 1, 1)          # Season 1 (17 weeks + 1 day)
        first_monday = season_start + timedelta(days=(7 - season_start.weekday()) % 7)
        created = "2026-12-01T09:00:00+00:00"    # existed last season: reset + placements apply
        conn.execute("""INSERT INTO champions (id, name, role, weekly_goal, created_at) VALUES ('c', 'Sim', 'School', ?, ?)""",
                     (max(1, wins_per_week), created))
        conn.execute("""INSERT INTO champions (id, name, role, weekly_goal, created_at, is_vitality)
                        VALUES ('vitality', 'Vitality', 'Health', 1, ?, 1)""", (created,))
        for key, val in (("weekly_goal", max(1, wins_per_week)), ("mode", "ranked"), ("is_benched", 0), ("is_retired", 0)):
            conn.execute("INSERT INTO champion_history (champion_id, key, value, effective_at) VALUES ('c', ?, ?, ?)",
                         (key, str(val), created))
        n = 0
        est_week_lp = wins_per_week * 26 + 30
        for w in range(weeks):
            monday = first_monday + timedelta(days=7 * w)
            for i in range(wins_per_week):
                day = monday + timedelta(days=i % 7)
                slot = i // 7
                start = _ts(day, 9 + slot, 0)
                end = _ts(day, 9 + slot, 25)
                outcome = OUTCOME_CYCLE[n % len(OUTCOME_CYCLE)]
                n += 1
                conn.execute("""INSERT INTO matches (id, champion_id, start_time, end_time, duration_minutes, outcome,
                                created_at) VALUES (?, 'c', ?, ?, 25, ?, ?)""",
                             (f"m{n}", start, end, outcome, end))
            if w % 2 == 0:  # Balanced Week in half of the weeks
                runs = math.ceil(est_week_lp / 3 / rules["care_points"]["workout_or_run"]) + 1
                for r in range(runs):
                    day = monday + timedelta(days=r % 7)
                    conn.execute("INSERT INTO care_actions (id, action_type, created_at) VALUES (?, 'workout_or_run', ?)",
                                 (f"care{w}_{r}", _ts(day, 18, r // 7)))
            if w % 2 == 1:  # one skill tree node every 2 weeks
                conn.execute("""INSERT INTO tree_nodes (id, champion_id, branch_name, title, state, created_at, done_at)
                                VALUES (?, 'c', 'B', 'Node', 'done', ?, ?)""",
                             (f"node{w}", created, _ts(monday + timedelta(days=2), 20, 0)))
        if wins_per_week >= 2:  # one Clash Victory per season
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
        import shutil
        shutil.rmtree(tmp, ignore_errors=True)


def simulate_full_season_curve(wins_per_week: int, weeks: int = 17,
                               rules_dict: Optional[Dict[str, Any]] = None) -> Tuple[int, RankInfo]:
    lp = simulate_ledger_season(wins_per_week, weeks)
    return lp, calculate_rank(lp, current_weekly_streak=weeks)


def run_all_paces() -> List[Dict[str, Any]]:
    results = []
    for wins, expected in PACES:
        lp, rank = simulate_full_season_curve(wins)
        results.append({"wins_per_week": wins, "total_lp": lp, "rank": rank.display_name, "tier": rank.tier,
                        "expected_tier": expected, "description": f"{expected} ({wins} wins/wk)"})
    return results


# ------------------------------------------------------------ threshold scaling

def _division_index(lp: int, tiers: List[Dict[str, Any]]) -> int:
    """Iron IV = 0 ... Diamond I = 27, Master = 28, Grandmaster = 29, Challenger = 30."""
    idx = 0
    for i, t in enumerate(tiers):
        if lp >= t["start_lp"]:
            idx = i
    t = tiers[idx]
    if t["has_divisions"]:
        div = min(3, int((lp - t["start_lp"]) // t["division_size"]))
        return idx * 4 + div
    return 28 + (idx - 7)


def _target_index(name: str) -> int:
    names = ["Iron", "Bronze", "Silver", "Gold", "Platinum", "Emerald", "Diamond"]
    parts = name.split()
    if parts[0] in names:
        return names.index(parts[0]) * 4 + ["IV", "III", "II", "I"].index(parts[1])
    return {"Master": 28, "Grandmaster": 29, "Challenger": 30}[parts[0]]


def scaled_tiers(base_tiers: List[Dict[str, Any]], scale: float) -> List[Dict[str, Any]]:
    """Every start LP and gap times `scale`, rounded to 5 LP. Divisions stay 4 equal parts."""
    starts = [int(round(t["start_lp"] * scale / 5.0) * 5) for t in base_tiers]
    out = []
    for i, t in enumerate(base_tiers):
        gap = (starts[i + 1] - starts[i]) if i + 1 < len(base_tiers) else 0
        out.append(OrderedDict([("name", t["name"]), ("start_lp", starts[i]), ("gap", gap),
                                ("division_size", round(gap / 4.0, 2) if t["has_divisions"] else 0),
                                ("has_divisions", t["has_divisions"])]))
    return out


def find_scale(lps: Dict[int, int], base_tiers: List[Dict[str, Any]]) -> Tuple[float, Dict[int, int]]:
    """
    The smallest scale (1.00, 1.01, ... 3.00) where every spec pace lands
    within one division. When no single percentage can do that (flat weekly
    bonuses lift light paces more than heavy ones), pick the smallest scale
    with the smallest worst offset, then the smallest total offset.
    """
    best = None
    for i in range(100, 301):
        s = i / 100.0
        tiers = scaled_tiers(base_tiers, s)
        dist = {w: _division_index(lps[w], tiers) - _target_index(name) for w, name in SPEC_TARGETS}
        worst = max(abs(d) for d in dist.values())
        key = (worst, sum(abs(d) for d in dist.values()))
        if worst <= 1:
            return s, dist
        if best is None or key < best[0]:
            best = (key, s, dist)
    return best[1], best[2]


def main(apply: bool = False):
    rules = load_rules()
    base = rules.get("tier_base", rules["tiers"])
    lps = {w: simulate_ledger_season(w) for w, _ in SPEC_TARGETS}
    print("Pace (wins/week)  Season LP  Rank now        Spec target")
    for w, name in SPEC_TARGETS:
        print(f"{w:>16}  {lps[w]:>9}  {calculate_rank(lps[w], 17).display_name:<14}  {name}")
    scale, dist = find_scale(lps, base)
    worst = max(abs(d) for d in dist.values()) if dist else 0
    note = "every pace within one division" if worst <= 1 else f"closest possible: worst pace {worst} divisions off"
    print(f"\nScale x{scale} ({note}). Division offsets by pace: {dist}")
    tiers = scaled_tiers(base, scale)
    print("Pace (wins/week)  Rank at this scale")
    for w, name in SPEC_TARGETS:
        idx = _division_index(lps[w], tiers)
        print(f"{w:>16}  index {idx} (target {_target_index(name)})")
    if apply:
        raw = json.loads(RULES_PATH.read_text(encoding="utf-8"), object_pairs_hook=OrderedDict)
        raw.setdefault("tier_base", base)
        raw["tiers"] = scaled_tiers(base, scale)
        raw["tier_scale"] = scale
        starts = {t["name"]: t["start_lp"] for t in raw["tiers"]}
        raw["season_reset"]["active_max_lp"] = starts["Emerald"]      # "max 2150 (Emerald IV)" at x1.0
        raw["season_reset"]["yearly_reset_max_lp"] = starts["Gold"]   # "1000 (Gold IV)" at x1.0
        RULES_PATH.write_text(json.dumps(raw, indent=2) + "\n", encoding="utf-8")
        print("Wrote scaled tiers to config/rules.json")


if __name__ == "__main__":
    main(apply="--apply" in sys.argv)
