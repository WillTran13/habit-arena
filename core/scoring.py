"""
Scoring and Rank Engine for Habit Arena.
All constants, tier cutoffs, bonuses, and limits are loaded from config/rules.json.
"""

import copy
import json
import math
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


def calculate_rank(season_lp: int, current_weekly_streak: int = 6) -> RankInfo:
    """
    Calculates the rank, division, and marks for a given season LP.
    Implements Section 4 rank curve, marks, and apex tier gate.
    """
    rules = load_rules()
    tiers = rules["tiers"]
    divisions = rules["divisions"]  # ["IV", "III", "II", "I"]
    marks_per_division = rules["marks_per_division"]
    apex_streak_req = rules["apex_weekly_streak_requirement"]

    # 1. Find the highest tier whose start_lp <= season_lp
    selected_tier = tiers[0]
    for tier in tiers:
        if season_lp >= tier["start_lp"]:
            selected_tier = tier
        else:
            break

    tier_name = selected_tier["name"]
    start_lp = selected_tier["start_lp"]
    gap = selected_tier["gap"]
    has_divisions = selected_tier["has_divisions"]
    lp_in_tier = season_lp - start_lp

    # Check apex tier gate (Master, Grandmaster, Challenger require weekly streak >= 6)
    is_apex_tier = tier_name in ["Master", "Grandmaster", "Challenger"]
    if is_apex_tier and current_weekly_streak < apex_streak_req:
        # User is held at Diamond I with "Master ready" label
        diamond_tier = next(t for t in tiers if t["name"] == "Diamond")
        div_size = diamond_tier["division_size"]
        mark_size = div_size / marks_per_division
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
            crest_tier="Diamond"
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
            sub_label=f"{lp_in_tier} LP in {tier_name}",
            crest_tier=tier_name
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
    Calculates lifetime mastery level (1 to 7) from total minutes.
    Mastery never resets.
    """
    rules = load_rules()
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
    Calculates LP awarded for a match according to sections 4, 4b, 4m, and 4i.
    Handles abandoned matches (<10 min), outcome multipliers, bonuses,
    daily cap (3 LP wins/champion), daily focus limit (4h / 5h during clash),
    and bedtime cutoff.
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


def rank_progress(season_lp: int, current_weekly_streak: int = 0) -> Dict[str, Any]:
    """
    Everything the UI needs to draw a rank: crest tier, division, marks,
    and how much LP is left to the next mark and the next division.
    """
    rules = rules_readonly()
    tiers = rules["tiers"]
    marks_per_division = rules["marks_per_division"]
    lp = max(0, int(season_lp))
    info = calculate_rank(lp, current_weekly_streak=current_weekly_streak)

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
    }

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
