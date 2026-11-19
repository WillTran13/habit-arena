"""
Season Lifecycle, Resets, and Simulation for Habit Arena.
Supports 3 seasons per year (Jan-Apr, May-Aug, Sep-Dec) and yearly resets.
"""

from datetime import datetime, date
from typing import Dict, Any, List, Optional, Tuple
from dataclasses import dataclass
from core.scoring import load_rules, calculate_rank, RankInfo


@dataclass
class SeasonInfo:
    season_number: int  # 1, 2, or 3
    year: int
    theme: str
    accent: str
    start_date: date
    end_date: date


def get_season_for_date(d: date) -> SeasonInfo:
    """
    Returns the season info for any given calendar date.
    Season 1: Jan 1 - Apr 30
    Season 2: May 1 - Aug 31
    Season 3: Sep 1 - Dec 31
    """
    rules = load_rules()
    seasons_cfg = rules["seasons"]
    m = d.month
    y = d.year

    if 1 <= m <= 4:
        s_cfg = seasons_cfg[0]
        start_d = date(y, 1, 1)
        end_d = date(y, 4, 30)
    elif 5 <= m <= 8:
        s_cfg = seasons_cfg[1]
        start_d = date(y, 5, 1)
        end_d = date(y, 8, 31)
    else:
        s_cfg = seasons_cfg[2]
        start_d = date(y, 9, 1)
        end_d = date(y, 12, 31)

    return SeasonInfo(
        season_number=s_cfg["season"],
        year=y,
        theme=s_cfg["theme"],
        accent=s_cfg["accent"],
        start_date=start_d,
        end_date=end_d
    )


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
) -> SeasonResetResult:
    """
    Computes new season LP based on activity in the last 8 weeks.
    Section 4f:
    - Active (4 to 8 weeks): 60% of final LP, max 2150 (Emerald IV)
    - Light (1 to 3 weeks): 30% of final LP
    - Inactive (0 weeks): 0 LP (Iron IV)
    - Normal mode: counts as Light if >= 1 win in last 8 weeks.
    - Yearly reset (Jan 1): regular reset first, then capped at min(25% of final LP, 1000 [Gold IV]).
    """
    rules = load_rules()
    cfg = rules["season_reset"]

    # Activity level
    if is_normal_mode:
        activity = "light" if had_win_in_last_8_weeks else "inactive"
    else:
        if weeks_met_in_last_8 >= cfg["active_min_weeks"]:
            activity = "active"
        elif weeks_met_in_last_8 >= cfg["light_min_weeks"]:
            activity = "light"
        else:
            activity = "inactive"

    # Base season reset
    if activity == "active":
        new_lp = int(final_lp * cfg["active_lp_multiplier"])
        if new_lp > cfg["active_max_lp"]:
            new_lp = cfg["active_max_lp"]
    elif activity == "light":
        new_lp = int(final_lp * cfg["light_lp_multiplier"])
    else:
        new_lp = cfg["inactive_lp"]

    # Yearly reset on Jan 1
    if is_yearly_reset:
        yearly_cap = min(int(final_lp * cfg["yearly_reset_multiplier"]), cfg["yearly_reset_max_lp"])
        new_lp = min(new_lp, yearly_cap)

    # After reset, first 5 wins are placement matches
    placements = rules["scoring"]["placements_win_count"]
    new_rank = calculate_rank(new_lp, current_weekly_streak=0)

    return SeasonResetResult(
        new_season_lp=new_lp,
        placements_remaining=placements,
        activity_level=activity,
        new_rank=new_rank
    )


def simulate_season(
    wins_per_week: int,
    weeks_in_season: int = 17,
    avg_lp_per_win: float = 20.0,
    weekly_goal_bonus: int = 30,
    first_win_bonus: int = 5,
) -> Tuple[int, RankInfo]:
    """
    Simulates a 17-week season at a given pace.
    Includes weekly goal bonuses and first-win daily bonuses.
    """
    total_lp = 0
    weekly_streak = 0

    for w in range(weeks_in_season):
        # Weekly wins
        total_lp += int(wins_per_week * avg_lp_per_win)
        # Daily first-win bonuses: min(wins_per_week, 7) days had at least 1 win
        days_won = min(wins_per_week, 7)
        total_lp += days_won * first_win_bonus

        # Weekly goal met bonus if wins_per_week >= 2
        if wins_per_week >= 2:
            total_lp += weekly_goal_bonus
            weekly_streak += 1
        else:
            weekly_streak = 0

    final_rank = calculate_rank(total_lp, current_weekly_streak=weekly_streak)
    return total_lp, final_rank
