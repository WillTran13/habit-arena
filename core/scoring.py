"""
Scoring and Rank Engine for Habit Arena.
All constants, tier cutoffs, bonuses, and limits are loaded from config/rules.json.
"""

import copy
import json
import math
import re
from pathlib import Path
from typing import Dict, Any, Tuple, Optional
from dataclasses import dataclass

RULES_PATH = Path(__file__).parent.parent / "config" / "rules.json"


_RULES_CACHE: Dict[str, Any] = {"mtime": None, "rules": None}


def load_rules() -> Dict[str, Any]:
    """
    Read config/rules.json. The parsed file is cached until the file changes,
    because date helpers call this for every timestamp.
    Returns a fresh copy so callers can change it safely.
    """
    mtime = RULES_PATH.stat().st_mtime
    if _RULES_CACHE["rules"] is None or _RULES_CACHE["mtime"] != mtime:
        with open(RULES_PATH, "r", encoding="utf-8") as f:
            _RULES_CACHE["rules"] = json.load(f)
        _RULES_CACHE["mtime"] = mtime
    return copy.deepcopy(_RULES_CACHE["rules"])


def rules_readonly() -> Dict[str, Any]:
    """Cached rules without a copy, for hot paths. Callers must not change it."""
    load_rules_mtime = RULES_PATH.stat().st_mtime
    if _RULES_CACHE["rules"] is None or _RULES_CACHE["mtime"] != load_rules_mtime:
        load_rules()
    return _RULES_CACHE["rules"]


@dataclass
class RankInfo:
    tier: str
    division: Optional[str]
    marks: int
    marks_total: int
    lp_in_tier: int
    lp_in_division: int
    lp_above_tier: int
    is_apex: bool
    is_master_ready: bool
    display_name: str
    sub_label: str
    crest_tier: str
    gate_tier: Optional[str] = None   # the tier the skill tree still holds back
    gate_need: Optional[str] = None   # tree, branch, branch2, tree75, tree90, tree100, fresh_node
    banked_lp: int = 0                # LP above the held line, kept for when the proof lands


@dataclass
class TreeProof:
    """What a Champion's skill tree proves at one moment (rank revamp, section 5)."""
    branches_total: int = 0
    branches_done: int = 0
    nodes_total: int = 0
    nodes_done: int = 0
    fresh_nodes: int = 0   # nodes finished in the current season


VITALITY_PRESET = "vitality"
_TIER_CACHE: Dict[Any, Any] = {}


def rank_cfg(rules: Optional[Dict[str, Any]] = None) -> Dict[str, Any]:
    return (rules or rules_readonly())["rank"]


_DAYS = re.compile(r"^[0-9]+$")


def preset_name(preset: Optional[str], rules: Optional[Dict[str, Any]] = None) -> str:
    """
    A known preset name; anything else is the default (Standard). A Champion with a horizon
    (core/horizon.py) climbs "<preset>@<days>": its preset's ladder scaled to the horizon's days.
    """
    rk = rank_cfg(rules)
    p = str(preset or "").strip().lower()
    if "@" in p:
        base, _, days = p.partition("@")
        if base in rk["presets"] and _DAYS.match(days) and int(days) >= 1:
            return f"{base}@{int(days)}"
        return rk.get("default_preset", "standard")
    if p == VITALITY_PRESET or p in rk["presets"]:
        return p
    return rk.get("default_preset", "standard")


def horizon_parts(preset: Optional[str], rules: Optional[Dict[str, Any]] = None) -> Tuple[str, Optional[int]]:
    """("standard", 30) for "standard@30"; (the preset, None) for a Champion with no horizon."""
    p = preset_name(preset, rules)
    if "@" in p:
        base, _, days = p.partition("@")
        return base, int(days)
    return p, None


def apex_requirement(preset: Optional[str], rules: Optional[Dict[str, Any]] = None) -> int:
    """The weekly streak Master and up need: a horizon's whole weeks minus 1, from 1 to the usual 6."""
    rules = rules or rules_readonly()
    need = int(rules["apex_weekly_streak_requirement"])
    _, days = horizon_parts(preset, rules)
    return need if days is None else min(need, max(1, days // 7 - 1))


def horizon_focus_limit_minutes(preset: Optional[str], rules: Optional[Dict[str, Any]] = None) -> Optional[int]:
    """A horizon's daily focus limit for rank LP: its preset's Challenger hours a day (None: no horizon)."""
    rules = rules or rules_readonly()
    base, days = horizon_parts(preset, rules)
    if days is None:
        return None
    return int(rules["rank"]["horizon"]["top_hours_per_day"][base][-1] * 60)


def tier_table(preset: Optional[str] = "standard", rules: Optional[Dict[str, Any]] = None):
    """
    The tier lines for a preset. Vitality keeps today's table (CP did not change size).
    Other presets: start LP = hours a week x ladder weeks x 60 x ladder_scale, rounded.
    Divisions split each tier gap in 4 equal parts, as before.
    """
    rules = rules or rules_readonly()
    p = preset_name(preset, rules)
    if p == VITALITY_PRESET:
        return rules["tiers"]
    if "@" in p:
        return _horizon_table(p, rules)
    rk = rules["rank"]
    cfg = rk["presets"][p]
    hours = cfg["hours_per_week"]
    k = rk["ladder_weeks"] * 60 * rk["ladder_scale"]
    fixed = cfg.get("start_lp")
    key = (p, tuple(hours), k, tuple(fixed or ()), tuple((t["name"], t["has_divisions"]) for t in rules["tiers"]))
    cached = _TIER_CACHE.get(key)
    if cached is not None:
        return cached
    starts = [int(x) for x in fixed] if fixed else [int(h * k + 0.5) for h in hours]
    out = _table(starts, rules)
    _TIER_CACHE[key] = out
    return out


def _horizon_table(p: str, rules: Dict[str, Any]):
    """
    The ladder of a Champion with a horizon ("standard@30"). Bronze to Diamond keep the preset's
    season pace (hours a week / 7 x days); Master, Grandmaster and Challenger need their hours a
    day x days, and at least the floor. Each tier turns hours into LP at its own rate in the
    preset's season ladder, so LP stays the same currency.
    """
    rk = rules["rank"]
    hz = rk["horizon"]
    base, _, d = p.partition("@")
    days = int(d)
    cfg = rk["presets"][base]
    hours = cfg["hours_per_week"]
    k = rk["ladder_weeks"] * 60 * rk["ladder_scale"]
    fixed = cfg.get("start_lp")
    key = ("horizon", p, tuple(hours), k, tuple(fixed or ()), json.dumps(hz, sort_keys=True),
           tuple((t["name"], t["has_divisions"]) for t in rules["tiers"]))
    cached = _TIER_CACHE.get(key)
    if cached is not None:
        return cached
    season = [int(x) for x in fixed] if fixed else [int(h * k + 0.5) for h in hours]
    top, per_day, floors = hz["top_tiers"], hz["top_hours_per_day"][base], hz["floor_hours"]
    starts = []
    for i, tier in enumerate(rules["tiers"]):
        if i == 0 or hours[i] <= 0:
            starts.append(0 if i == 0 else starts[-1] + 1)
            continue
        rate = season[i] / (hours[i] * rk["ladder_weeks"] * 60)
        if tier["name"] in top:
            j = top.index(tier["name"])
            h = max(per_day[j] * days, floors[j])
        else:
            h = hours[i] / 7 * days
        line = int(h * 60 * rate + 0.5)
        starts.append(max(line, starts[-1] + 1))
    out = _table(starts, rules)
    _TIER_CACHE[key] = out
    return out


def _table(starts, rules: Dict[str, Any]):
    """Tier rows from their start lines: divisions split each tier gap in 4 equal parts."""
    out = []
    for i, base in enumerate(rules["tiers"]):
        gap = starts[i + 1] - starts[i] if i + 1 < len(starts) else 0
        out.append({"name": base["name"], "start_lp": starts[i], "gap": gap,
                    "division_size": gap / 4.0 if base["has_divisions"] else 0,
                    "has_divisions": base["has_divisions"]})
    return out


def counted_half_minutes(minutes: int, rules: Optional[Dict[str, Any]] = None) -> int:
    """Focused minutes after the knee, times 2: full value to 90, half value to 180, then none."""
    rk = rank_cfg(rules)
    full, half = int(rk["knee_full_minutes"]), int(rk["knee_half_minutes"])
    m = max(0, int(minutes))
    return 2 * min(m, full) + max(0, min(m, half) - full)


def session_lp(minutes: int, outcome: str, stretch: bool, rules: Optional[Dict[str, Any]] = None) -> int:
    """
    Rank LP for one match's counted minutes: knee x result x stretch, rounded half up.
    Integer math, so Python and Swift give the same number.
    """
    rk = rank_cfg(rules)
    pct = rk["result_pct"]
    res = int(pct.get(str(outcome or "").lower(), pct["progress"]))
    st = int(rk["stretch_pct"]) if stretch else 100
    return (counted_half_minutes(minutes, rules) * res * st + 10000) // 20000


def node_bonus(size: Optional[str], rules: Optional[Dict[str, Any]] = None) -> int:
    rk = rank_cfg(rules)
    table = rk["node_bonus_lp"]
    s = str(size or "").lower()
    return int(table.get(s, table[rk.get("default_node_size", "medium")]))


def _gate_failure(gate: Dict[str, Any], proof: TreeProof) -> Optional[str]:
    """Why a gate is not met yet, or None when it is."""
    if proof.nodes_total <= 0:
        return "tree"
    if "branches" in gate and proof.branches_done < int(gate["branches"]):
        return gate["need"]
    if "tree_pct" in gate and proof.nodes_done * 100 < int(gate["tree_pct"]) * proof.nodes_total:
        return gate["need"]
    if proof.fresh_nodes < int(gate.get("fresh_nodes", 0)):
        return "fresh_node"
    return None


def calculate_rank(season_lp: int, current_weekly_streak: int = 6, preset: Optional[str] = "standard",
                   proof: Optional[TreeProof] = None) -> RankInfo:
    """
    Calculates the rank, division, and marks for a given season LP.
    Implements Section 4 rank curve, marks, the skill-tree gates (rank revamp) and
    the apex weekly-streak gate. proof=None skips the tree gates (simulations).
    """
    rules = rules_readonly()
    p = preset_name(preset, rules)
    tiers = tier_table(p, rules)
    divisions = rules["divisions"]  # ["IV", "III", "II", "I"]
    marks_per_division = rules["marks_per_division"]
    apex_streak_req = apex_requirement(p, rules)

    # 1. Find the highest tier whose start_lp <= season_lp
    index = 0
    for i, tier in enumerate(tiers):
        if season_lp >= tier["start_lp"]:
            index = i
        else:
            break

    # 2. Skill-tree gates: the first unmet gate at or below this tier holds the rank
    #    at the top of the tier below it. The LP keeps banking.
    gate_tier = gate_need = None
    banked = 0
    if proof is not None and p != VITALITY_PRESET:
        names = [t["name"] for t in tiers]
        for gate in rules["rank"]["gates"]:
            gi = names.index(gate["tier"])
            if gi > index:
                break
            why = _gate_failure(gate, proof)
            if why is not None:
                gate_tier, gate_need = gate["tier"], why
                banked = int(season_lp - tiers[gi]["start_lp"])
                index = gi - 1
                break

    selected_tier = tiers[index]
    tier_name = selected_tier["name"]
    start_lp = selected_tier["start_lp"]
    gap = selected_tier["gap"]
    has_divisions = selected_tier["has_divisions"]
    shown_lp = season_lp if gate_tier is None else min(season_lp, start_lp + gap - 1)
    lp_in_tier = shown_lp - start_lp

    # Check apex tier gate (Master, Grandmaster, Challenger require weekly streak >= 6)
    is_apex_tier = tier_name in ["Master", "Grandmaster", "Challenger"]
    if is_apex_tier and current_weekly_streak < apex_streak_req:
        # User is held at Diamond I with "Master ready" label
        diamond_tier = next(t for t in tiers if t["name"] == "Diamond")
        div_size = diamond_tier["division_size"]
        return RankInfo(
            tier="Diamond",
            division="I",
            marks=marks_per_division - 1,  # 3/4 marks
            marks_total=marks_per_division,
            lp_in_tier=diamond_tier["gap"] - 1,
            lp_in_division=int(div_size - 1),
            lp_above_tier=0,
            is_apex=False,
            is_master_ready=True,
            display_name="Diamond I",
            sub_label="Master ready: keep your weekly streak",
            crest_tier="Diamond",
            gate_tier=gate_tier,
            gate_need=gate_need,
            banked_lp=banked,
        )

    if gate_tier is not None and has_divisions:
        # Held at division I, 3 of 4 marks, under the gated tier.
        div_size = selected_tier["division_size"]
        return RankInfo(
            tier=tier_name, division="I", marks=marks_per_division - 1, marks_total=marks_per_division,
            lp_in_tier=gap - 1, lp_in_division=int(div_size - 1), lp_above_tier=0, is_apex=False,
            is_master_ready=False, display_name=f"{tier_name} I", sub_label=f"{gate_tier} ready",
            crest_tier=tier_name, gate_tier=gate_tier, gate_need=gate_need, banked_lp=banked,
        )

    if not has_divisions:
        # Master, Grandmaster, Challenger
        return RankInfo(
            tier=tier_name,
            division=None,
            marks=0,
            marks_total=0,
            lp_in_tier=lp_in_tier,
            lp_in_division=0,
            lp_above_tier=lp_in_tier,
            is_apex=True,
            is_master_ready=False,
            display_name=f"{tier_name} {lp_in_tier} LP",
            sub_label=f"{gate_tier} ready" if gate_tier else f"{lp_in_tier} LP in {tier_name}",
            crest_tier=tier_name,
            gate_tier=gate_tier,
            gate_need=gate_need,
            banked_lp=banked,
        )

    # Division for Iron to Diamond:
    # 4 equal parts: IV (lowest), III, II, I (highest)
    division_size = selected_tier["division_size"]
    # Clamp to division index 0..3
    div_index = int(lp_in_tier // division_size)
    if div_index > 3:
        div_index = 3
    division_name = divisions[div_index]

    lp_in_division = int(lp_in_tier - (div_index * division_size))
    mark_size = division_size / marks_per_division
    marks = int(lp_in_division // mark_size)
    if marks > marks_per_division - 1:
        marks = marks_per_division - 1

    display_name = f"{tier_name} {division_name}"
    sub_label = f"{marks}/{marks_per_division} marks"

    return RankInfo(
        tier=tier_name,
        division=division_name,
        marks=marks,
        marks_total=marks_per_division,
        lp_in_tier=lp_in_tier,
        lp_in_division=lp_in_division,
        lp_above_tier=0,
        is_apex=False,
        is_master_ready=False,
        display_name=display_name,
        sub_label=sub_label,
        crest_tier=tier_name
    )


def calculate_mastery(total_minutes: int) -> int:
    """
    Calculates lifetime mastery level (1 to 15, rank revamp) from total minutes.
    Mastery never resets.
    """
    rules = rules_readonly()
    hours = total_minutes / 60.0
    current_level = 0
    for m in rules["mastery_levels"]:
        if hours >= m["hours"]:
            current_level = m["level"]
        else:
            break
    return current_level


@dataclass
class MatchScoringResult:
    is_win: bool
    base_lp: int
    shipped_bonus_lp: int
    first_win_bonus_lp: int
    placements_multiplier: float
    total_lp: int
    applied_daily_cap: bool
    applied_focus_limit: bool
    applied_sleep_limit: bool
    reason: str


def match_minutes(default_minutes: int, energy: Optional[str], rules: Optional[Dict[str, Any]] = None) -> int:
    """
    How long a match runs for an energy level (SPEC 4e, changed November 21, 2026).
    Medium: the Champion's own length. High: a long match (2x), rounded to 5 minutes,
    capped by long_match_max_minutes. Low (and no energy): the Champion's own length;
    the warm-up is a separate choice.
    """
    m = (rules or rules_readonly())["match"]
    base = int(default_minutes or m["default_duration_minutes"])
    factor = (m.get("energy_length") or {}).get(energy or "", 1)
    if factor == 1:
        return base
    longer = int(round(base * factor / 5.0) * 5)
    return max(base, min(longer, int(m.get("long_match_max_minutes", longer))))


def score_match(
    duration_minutes: int,
    outcome: str,  # "shipped", "progress", "stuck"
    is_first_win_of_day: bool = False,
    is_placement: bool = False,
    champion_today_wins_so_far: int = 0,
    daily_focus_minutes_so_far: int = 0,
    is_within_sleep_window: bool = False,
    is_clash_active: bool = False,
) -> MatchScoringResult:
    """
    Reward points for one match (today's values, sections 4, 4b, 4m, and 4i):
    abandoned matches (<10 min), outcome points, bonuses, the daily cap
    (3 wins/champion), the daily focus limit (4h / 5h during clash), and the
    bedtime cutoff. Rank LP since the rank revamp: session_lp() and the ledger.
    """
    rules = load_rules()
    scoring = rules["scoring"]
    limits = rules["limits"]

    # 1. Under 10 minutes = abandoned: no win, no penalty
    if duration_minutes < rules["match"]["min_win_minutes"]:
        return MatchScoringResult(
            is_win=False,
            base_lp=0,
            shipped_bonus_lp=0,
            first_win_bonus_lp=0,
            placements_multiplier=1.0,
            total_lp=0,
            applied_daily_cap=False,
            applied_focus_limit=False,
            applied_sleep_limit=False,
            reason="abandoned"
        )

    # 2. Base outcome LP
    outcome_lower = outcome.lower()
    base_lp = scoring["outcome_lp"].get(outcome_lower, scoring["outcome_lp"]["progress"])
    shipped_bonus = scoring["shipped_bonus_lp"] if outcome_lower == "shipped" else 0
    first_win_bonus = scoring["first_win_of_day_bonus_lp"] if is_first_win_of_day else 0
    multiplier = scoring["placements_multiplier"] if is_placement else 1.0

    # 3. Check guards
    # Daily cap: only first 3 wins per Champion per day earn LP
    applied_daily_cap = champion_today_wins_so_far >= limits["max_daily_lp_wins_per_champion"]

    # Daily focus limit: 4 hours (5 hours during clash)
    limit_hours = limits["daily_focus_hours_limit_clash"] if is_clash_active else limits["daily_focus_hours_limit"]
    limit_minutes = int(limit_hours * 60)
    applied_focus_limit = daily_focus_minutes_so_far >= limit_minutes

    # Sleep window guard: starting <1h before planned bedtime earns 0 LP
    applied_sleep_limit = is_within_sleep_window

    if applied_daily_cap or applied_focus_limit or applied_sleep_limit:
        total_lp = 0
        reason = "cap_or_guard_reached"
    else:
        # Base LP for outcome already includes shipped bonus (shipped=35, progress=20, stuck=10)
        total_before_mult = base_lp + first_win_bonus
        total_lp = int(total_before_mult * multiplier)
        reason = "success"

    return MatchScoringResult(
        is_win=True,
        base_lp=base_lp,
        shipped_bonus_lp=shipped_bonus,
        first_win_bonus_lp=first_win_bonus,
        placements_multiplier=multiplier,
        total_lp=total_lp,
        applied_daily_cap=applied_daily_cap,
        applied_focus_limit=applied_focus_limit,
        applied_sleep_limit=applied_sleep_limit,
        reason=reason
    )


def rank_progress(season_lp: int, current_weekly_streak: int = 0, preset: Optional[str] = "standard",
                  proof: Optional[TreeProof] = None) -> Dict[str, Any]:
    """
    Everything the UI needs to draw a rank: crest tier, division, marks,
    and how much LP is left to the next mark and the next division.
    Rank revamp: the preset's ladder, and the skill-tree gate when one holds the rank.
    """
    rules = rules_readonly()
    p = preset_name(preset, rules)
    tiers = tier_table(p, rules)
    marks_per_division = rules["marks_per_division"]
    lp = max(0, int(season_lp))
    info = calculate_rank(lp, current_weekly_streak=current_weekly_streak, preset=p, proof=proof)

    tier_index = next((i for i, t in enumerate(tiers) if t["name"] == info.tier), 0)
    tier = tiers[tier_index]
    out: Dict[str, Any] = {
        "lp": lp,
        "tier": info.tier,
        "tier_index": tier_index,
        "division": info.division,
        "marks": info.marks,
        "marks_total": info.marks_total,
        "display_name": info.display_name,
        "sub_label": info.sub_label,
        "is_apex": info.is_apex,
        "is_master_ready": info.is_master_ready,
        "lp_above_tier": info.lp_above_tier,
        "crest_tier": info.crest_tier,
        "preset": p,
        "gate": ({"tier": info.gate_tier, "need": info.gate_need, "banked_lp": info.banked_lp}
                 if info.gate_tier else None),
    }

    if info.gate_tier and not info.is_master_ready:
        # Held under a skill-tree gate: the bar is full, the proof is what is left.
        out.update({"mark_size": 0, "lp_in_mark": 0, "lp_to_next_mark": 0, "mark_progress": 1.0,
                    "next_name": info.gate_tier, "lp_to_next": 0})
        return out

    if info.is_master_ready:
        # Held at Diamond I by the apex gate: show the streak, not LP.
        out.update({"mark_size": 0, "lp_in_mark": 0, "lp_to_next_mark": 0, "mark_progress": 1.0,
                    "next_name": "Master", "lp_to_next": 0})
        return out

    if tier["has_divisions"]:
        div_size = tier["division_size"]
        mark_size = div_size / marks_per_division
        lp_in_tier = lp - tier["start_lp"]
        div_index = min(int(lp_in_tier // div_size), 3)
        lp_in_div = lp_in_tier - div_index * div_size
        lp_in_mark = lp_in_div - info.marks * mark_size
        to_next_mark = max(1, math.ceil(mark_size - lp_in_mark))
        to_next_div = max(1, math.ceil(div_size - lp_in_div))
        if div_index < 3:
            next_name = f"{info.tier} {rules['divisions'][div_index + 1]}"
        else:
            next_name = tiers[tier_index + 1]["name"] if tier_index + 1 < len(tiers) else info.tier
        out.update({
            "mark_size": int(round(mark_size)),
            "lp_in_mark": int(lp_in_mark),
            "lp_to_next_mark": to_next_mark,
            "mark_progress": round(min(1.0, lp_in_mark / mark_size), 3) if mark_size else 0.0,
            "next_name": next_name,
            "lp_to_next": to_next_div,
        })
    else:
        if tier_index + 1 < len(tiers):
            nxt = tiers[tier_index + 1]
            to_next = nxt["start_lp"] - lp
            progress = (lp - tier["start_lp"]) / max(1, nxt["start_lp"] - tier["start_lp"])
            out.update({"mark_size": 0, "lp_in_mark": 0, "lp_to_next_mark": 0,
                        "mark_progress": round(min(1.0, progress), 3),
                        "next_name": nxt["name"], "lp_to_next": max(1, to_next)})
        else:
            out.update({"mark_size": 0, "lp_in_mark": 0, "lp_to_next_mark": 0, "mark_progress": 1.0,
                        "next_name": None, "lp_to_next": 0})
    return out
