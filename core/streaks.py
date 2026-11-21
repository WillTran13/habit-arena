"""
Streak, Shield, and Calendar Logic for Habit Arena.

Day boundary: 04:00 local time. Week boundary: Monday 04:00 local time.
Timestamps are stored in UTC; core/clock.py turns them into local time first.
"""

from datetime import datetime, timedelta, date
import math
from typing import List, Set, Dict, Any, Optional, Iterable
from dataclasses import dataclass

from core.scoring import load_rules, rules_readonly
from core.clock import now_utc, to_local


def to_logical_day(dt: datetime, tz_offset_hours: int = 0) -> date:
    """
    The habit day a moment belongs to.
    00:00-03:59 local time still belongs to the previous calendar day.
    An aware datetime (for example UTC) is converted to local time first.
    """
    day_start_hour = rules_readonly().get("day_start_hour", 4)
    local_dt = to_local(dt) + timedelta(hours=tz_offset_hours)
    return (local_dt - timedelta(hours=day_start_hour)).date()


def to_logical_week_start(dt: datetime, tz_offset_hours: int = 0) -> date:
    """The Monday that starts the habit week of this moment (Monday 04:00 local)."""
    logical_d = to_logical_day(dt, tz_offset_hours)
    return logical_d - timedelta(days=logical_d.weekday())


def week_start_of(d: date) -> date:
    """Monday of the habit week that contains logical day d."""
    return d - timedelta(days=d.weekday())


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
    win_dates: Iterable[date],
    busy_dates: Optional[Set[date]] = None,
    today_logical: Optional[date] = None,
    bonus_shield_dates: Optional[Iterable[date]] = None,
) -> DailyStreakResult:
    """
    Daily streak with shields and Busy days (section 3 and 4q).

    Walks forward one day at a time, so shields are earned and spent in order:
    - Every 7th day with a win earns 1 shield (at most 3 in reserve).
    - A missed day uses 1 shield automatically and the streak continues.
    - A Busy day keeps the streak and never uses a shield.
    - Today without a win is still open, so it never breaks the streak.
    Covered days and Busy days count as streak days.
    """
    rules = load_rules()
    max_shields = rules["limits"]["max_shields"]
    wins_per_shield = rules["limits"]["wins_per_shield"]

    busy = set(busy_dates or set())
    wins = sorted(set(win_dates))
    bonus = sorted(set(bonus_shield_dates or []))
    total_wins = len(wins)

    if today_logical is None:
        today_logical = wins[-1] if wins else to_logical_day(now_utc())

    if total_wins == 0:
        free = min(len([d for d in bonus if d <= today_logical]), max_shields)
        return DailyStreakResult(0, 0, 0, free, 0, False, "Ready when you are")

    win_set = set(wins)
    bonus_set = set(bonus)
    streak = 0
    best = 0
    shields = 0
    used = 0
    win_count = 0

    day = min(wins[0], bonus[0]) if bonus else wins[0]
    while day <= today_logical:
        if day in bonus_set and shields < max_shields:
            shields += 1
        if day in win_set:
            win_count += 1
            streak += 1
            if win_count % wins_per_shield == 0 and shields < max_shields:
                shields += 1
        elif day in busy:
            if streak > 0:
                streak += 1
        elif day == today_logical:
            pass  # today is still open
        elif streak > 0 and shields > 0:
            shields -= 1
            used += 1
            streak += 1
        else:
            streak = 0
        best = max(best, streak)
        day += timedelta(days=1)

    has_win_today = today_logical in win_set
    if streak == 0:
        status_msg = "New streak starts today." + (f" Best: {best} {'day' if best == 1 else 'days'}." if best else "")
    else:
        status_msg = f"{streak}-day streak"

    return DailyStreakResult(
        current_streak=streak,
        best_streak=best,
        total_wins=total_wins,
        shields_available=shields,
        shields_used_total=used,
        is_streak_active_today=has_win_today,
        status_message=status_msg,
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
    Weekly goals shrink on Busy days: new goal = ceil(goal * free_days / 7), min 1.
    In a Recovery week after Clash, goals are 50% of normal (rules.json).
    """
    if base_goal <= 0:
        return 0
    if free_days <= 0:
        return 1

    scaled = math.ceil(base_goal * free_days / 7.0)
    if is_clash_recovery:
        factor = load_rules().get("deadlines", {}).get("recovery_goal_factor", 0.5)
        scaled = math.ceil(scaled * factor)

    return max(1, scaled)


@dataclass
class WeeklyStreakResult:
    current_streak: int
    best_streak: int
    status_message: str


def compute_weekly_streaks(
    weekly_records: List[Dict[str, Any]],
    current_week_start: Optional[date] = None,
) -> WeeklyStreakResult:
    """
    Weeks in a row where the weekly goal was met.

    weekly_records: [{"week_start": date, "goal_met": bool, "is_frozen": bool}, ...]
    sorted by week_start ascending.
    - Frozen weeks (Clash freeze, bench, Normal mode) are skipped: they keep the streak.
    - The current week is still open. If its goal is not met yet, it does not
      break the streak. Monday never shows a streak of 0.
    """
    if not weekly_records:
        return WeeklyStreakResult(0, 0, "Ready when you are")

    records = list(weekly_records)
    if current_week_start is not None and records:
        last = records[-1]
        if last.get("week_start") == current_week_start and not last.get("goal_met"):
            records = records[:-1]  # still open

    best = 0
    running = 0
    for rec in records:
        if rec.get("is_frozen", False):
            continue
        if rec.get("goal_met", False):
            running += 1
            best = max(best, running)
        else:
            running = 0

    current = 0
    for rec in reversed(records):
        if rec.get("is_frozen", False):
            continue
        if rec.get("goal_met", False):
            current += 1
        else:
            break

    if current == 0:
        status_msg = "New streak starts this week." + (f" Best: {best} {'week' if best == 1 else 'weeks'}." if best else "")
    else:
        status_msg = f"{current}-week streak"

    return WeeklyStreakResult(current_streak=current, best_streak=best, status_message=status_msg)
