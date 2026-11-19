"""
Streak, Shields, and Calendar Logic for Habit Arena.
Handles the 04:00 day boundary and Monday 04:00 week boundary.
All timestamps are stored in UTC and mapped to local logical dates.
"""

from datetime import datetime, timedelta, timezone, date
import math
from typing import List, Set, Dict, Any, Tuple, Optional
from dataclasses import dataclass
from core.scoring import load_rules


def to_logical_day(dt: datetime, tz_offset_hours: int = 0) -> date:
    """
    Computes the logical habit day.
    The day boundary is 04:00 local time.
    Hours 00:00 - 03:59 belong to the previous calendar day.
    """
    rules = load_rules()
    day_start_hour = rules.get("day_start_hour", 4)

    # Convert to local time by offset
    local_dt = dt + timedelta(hours=tz_offset_hours)
    # Subtract day_start_hour
    shifted = local_dt - timedelta(hours=day_start_hour)
    return shifted.date()


def to_logical_week_start(dt: datetime, tz_offset_hours: int = 0) -> date:
    """
    Computes the Monday that starts the logical week.
    The week boundary is Monday 04:00 local time.
    """
    logical_d = to_logical_day(dt, tz_offset_hours)
    # Monday is weekday 0 in Python
    monday_start = logical_d - timedelta(days=logical_d.weekday())
    return monday_start


@dataclass
class DailyStreakResult:
    current_streak: int
    best_streak: int
    total_wins: int
    shields_available: int
    shields_used_total: int
    is_streak_active_today: bool
    status_message: str


def compute_daily_streaks(
    win_dates: List[date],
    busy_dates: Optional[Set[date]] = None,
    today_logical: Optional[date] = None,
) -> DailyStreakResult:
    """
    Calculates the daily streak, accounting for shields and busy days.
    - 1 shield earned every 7 daily wins (max 3 shields in reserve).
    - Shields cover missed days automatically.
    - Busy days never break streak and do not consume a shield.
    - Copy never shames; shows best streak when broken.
    """
    rules = load_rules()
    limits = rules["limits"]
    max_shields = limits["max_shields"]
    wins_per_shield = limits["wins_per_shield"]

    if busy_dates is None:
        busy_dates = set()

    unique_win_dates = sorted(set(win_dates))
    total_wins = len(unique_win_dates)

    if total_wins == 0:
        return DailyStreakResult(
            current_streak=0,
            best_streak=0,
            total_wins=0,
            shields_available=0,
            shields_used_total=0,
            is_streak_active_today=False,
            status_message="Ready when you are"
        )

    if today_logical is None:
        today_logical = unique_win_dates[-1]

    # Calculate shields inventory:
    # 1 shield earned for every 7 unique daily wins, capped at 3
    shields_earned = total_wins // wins_per_shield
    shields_available = min(shields_earned, max_shields)

    # Traverse calendar backwards from today_logical or yesterday
    win_set = set(unique_win_dates)
    has_win_today = today_logical in win_set

    # Start checking streak from today if won, or yesterday
    check_day = today_logical if has_win_today else today_logical - timedelta(days=1)
    
    current_streak = 0
    shields_remaining = shields_available
    shields_used = 0

    earliest_win_date = unique_win_dates[0]

    while check_day >= earliest_win_date:
        if check_day in win_set:
            current_streak += 1
            check_day -= timedelta(days=1)
        elif check_day in busy_dates:
            # Busy day bridges the streak without breaking it
            current_streak += 1
            check_day -= timedelta(days=1)
        elif shields_remaining > 0:
            # Shield covers missed day between wins
            shields_remaining -= 1
            shields_used += 1
            current_streak += 1
            check_day -= timedelta(days=1)
        else:
            # Missed day with no shield available: streak broke
            break

    # Also compute all-time best streak
    # (Walk chronologically from first win date to last win date)
    best_streak = 0
    cur_walk_streak = 0
    walk_day = unique_win_dates[0]
    walk_end = unique_win_dates[-1]
    walk_shields = 0
    walk_wins_count = 0

    while walk_day <= walk_end:
        if walk_day in win_set:
            walk_wins_count += 1
            cur_walk_streak += 1
            if walk_wins_count % wins_per_shield == 0 and walk_shields < max_shields:
                walk_shields += 1
        elif walk_day in busy_dates:
            pass  # keep streak going
        elif walk_shields > 0:
            walk_shields -= 1
        else:
            cur_walk_streak = 0

        if cur_walk_streak > best_streak:
            best_streak = cur_walk_streak

        walk_day += timedelta(days=1)

    best_streak = max(best_streak, current_streak)

    if current_streak == 0:
        status_msg = f"New streak starts today. Best: {best_streak} days."
    else:
        status_msg = f"{current_streak} day streak"

    return DailyStreakResult(
        current_streak=current_streak,
        best_streak=best_streak,
        total_wins=total_wins,
        shields_available=shields_remaining,
        shields_used_total=shields_used,
        is_streak_active_today=has_win_today,
        status_message=status_msg
    )


@dataclass
class WeeklyGoalResult:
    goal: int
    effective_goal: int
    free_days: int
    wins_this_week: int
    is_goal_met: bool
    is_frozen: bool


def calculate_effective_weekly_goal(base_goal: int, free_days: int = 7, is_clash_recovery: bool = False) -> int:
    """
    Weekly goal scales down automatically on busy days:
    new goal = ceil(goal * free_days / 7), min 1.
    During Clash Recovery week: goals are 50% of normal.
    """
    if free_days <= 0:
        return 1

    scaled = math.ceil(base_goal * free_days / 7.0)
    if is_clash_recovery:
        scaled = math.ceil(scaled * 0.5)

    return max(1, scaled)


@dataclass
class WeeklyStreakResult:
    current_streak: int
    best_streak: int
    status_message: str


def compute_weekly_streaks(
    weekly_records: List[Dict[str, Any]]
) -> WeeklyStreakResult:
    """
    Calculates consecutive weeks where weekly goal was met.
    weekly_records is a list of dicts:
    [{ "week_start": date, "goal_met": bool, "is_frozen": bool }, ...]
    Sorted by week_start ascending.
    """
    if not weekly_records:
        return WeeklyStreakResult(current_streak=0, best_streak=0, status_message="Ready when you are")

    current_streak = 0
    best_streak = 0

    # Walk forward to find best streak
    running_streak = 0
    for rec in weekly_records:
        if rec.get("is_frozen", False):
            continue  # Frozen weeks are skipped, preserving streak
        if rec.get("goal_met", False):
            running_streak += 1
            if running_streak > best_streak:
                best_streak = running_streak
        else:
            running_streak = 0

    # Walk backward from last record to find current streak
    for rec in reversed(weekly_records):
        if rec.get("is_frozen", False):
            continue
        if rec.get("goal_met", False):
            current_streak += 1
        else:
            break

    if current_streak == 0:
        status_msg = f"New streak starts today. Best: {best_streak} weeks."
    else:
        status_msg = f"{current_streak} week streak"

    return WeeklyStreakResult(
        current_streak=current_streak,
        best_streak=best_streak,
        status_message=status_msg
    )
