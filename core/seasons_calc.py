"""
Pure season math (section 4f). No database access, so the ledger and the
season screens can both use it without import loops.
"""

from dataclasses import dataclass
from datetime import date, timedelta
from typing import Any, Dict, Optional, Tuple

from core.scoring import calculate_rank, load_rules, rules_readonly, RankInfo, tier_table


def _season_cfg(d: date, rules: Dict[str, Any]) -> Dict[str, Any]:
    for cfg in rules["seasons"]:
        start = date(d.year, cfg["start_month"], cfg["start_day"])
        end = date(d.year, cfg["end_month"], cfg["end_day"])
        if start <= d <= end:
            return cfg
    return rules["seasons"][-1]


def season_bounds(d: date, rules: Optional[Dict[str, Any]] = None) -> Tuple[date, date]:
    """First and last logical day of the season that contains d."""
    rules = rules or rules_readonly()
    cfg = _season_cfg(d, rules)
    return (date(d.year, cfg["start_month"], cfg["start_day"]),
            date(d.year, cfg["end_month"], cfg["end_day"]))


def season_number(d: date, rules: Optional[Dict[str, Any]] = None) -> int:
    rules = rules or rules_readonly()
    return int(_season_cfg(d, rules)["season"])


def season_key(d: date, rules: Optional[Dict[str, Any]] = None) -> str:
    """For example "2026-S3"."""
    return f"{d.year}-S{season_number(d, rules)}"


def parse_season_key(key: str) -> Tuple[int, int]:
    year, s = key.split("-S")
    return int(year), int(s)


def season_start_for_key(key: str, rules: Optional[Dict[str, Any]] = None) -> date:
    rules = rules or rules_readonly()
    year, num = parse_season_key(key)
    cfg = next(c for c in rules["seasons"] if int(c["season"]) == num)
    return date(year, cfg["start_month"], cfg["start_day"])


def previous_season_key(key: str, rules: Optional[Dict[str, Any]] = None) -> str:
    start = season_start_for_key(key, rules)
    return season_key(start - timedelta(days=1), rules)


def season_week_number(d: date, rules: Optional[Dict[str, Any]] = None) -> int:
    """1 for the first 7 days of the season, 2 for the next 7, and so on."""
    start, _ = season_bounds(d, rules)
    return (d - start).days // 7 + 1


@dataclass
class SeasonResetResult:
    new_season_lp: int
    placements_remaining: int
    activity_level: str  # "active", "light", "inactive"
    new_rank: RankInfo


def calculate_season_reset(
    final_lp: int,
    weeks_met_in_last_8: int,
    is_normal_mode: bool = False,
    had_win_in_last_8_weeks: bool = False,
    is_yearly_reset: bool = False,
    rules: Optional[Dict[str, Any]] = None,
    preset: Optional[str] = "standard",
) -> SeasonResetResult:
    """
    New season LP from activity in the last 8 weeks (section 4f):
    - Active (4 to 8 weeks met): 60% of final LP, max 2150 (Emerald IV)
    - Light (1 to 3 weeks): 30% of final LP
    - Inactive (0 weeks): 0 LP (Iron IV)
    - Normal mode: Light if it had at least 1 win in the last 8 weeks.
    - Yearly reset (January 1): the normal reset first, then a cap at
      the lower of 25% of final LP and 1000 (Gold IV).
    Rank revamp: the caps are the preset's own Emerald IV and Gold IV lines.
    """
    rules = rules or load_rules()
    cfg = rules["season_reset"]
    lines = {t["name"]: t["start_lp"] for t in tier_table(preset, rules)}
    active_max = lines[cfg["active_max_tier"]]
    yearly_max = lines[cfg["yearly_reset_max_tier"]]

    if is_normal_mode:
        activity = "light" if had_win_in_last_8_weeks else "inactive"
    elif weeks_met_in_last_8 >= cfg["active_min_weeks"]:
        activity = "active"
    elif weeks_met_in_last_8 >= cfg["light_min_weeks"]:
        activity = "light"
    else:
        activity = "inactive"

    if activity == "active":
        new_lp = min(int(final_lp * cfg["active_lp_multiplier"]), active_max)
    elif activity == "light":
        new_lp = int(final_lp * cfg["light_lp_multiplier"])
    else:
        new_lp = cfg["inactive_lp"]

    if is_yearly_reset:
        yearly_cap = min(int(final_lp * cfg["yearly_reset_multiplier"]), yearly_max)
        new_lp = min(new_lp, yearly_cap)

    return SeasonResetResult(
        new_season_lp=new_lp,
        placements_remaining=rules["scoring"]["placements_win_count"],
        activity_level=activity,
        new_rank=calculate_rank(new_lp, current_weekly_streak=0, preset=preset),
    )
