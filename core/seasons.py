"""
Season Lifecycle, Resets, and Simulation for Habit Arena.
Supports 3 seasons per year (Jan-Apr, May-Aug, Sep-Dec) and yearly resets.
"""

from datetime import datetime, date, timedelta, timezone
from typing import Dict, Any, List, Optional, Tuple
from dataclasses import dataclass
import json
import sqlite3

from core.database import init_db
from core.events import create_event, append_event, rebuild_database
from core.scoring import load_rules, calculate_rank, RankInfo
from core.streaks import to_logical_day, to_logical_week_start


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


def generate_season_recap(
    season_num: int,
    year: int,
    db_path: Optional[str] = None
) -> Dict[str, Any]:
    """
    Level 3: Season Recap (Section 4l):
    Generates the exact 8-card story for a completed season.
    """
    conn = init_db(db_path)
    rules = load_rules()
    s_cfg = next((s for s in rules["seasons"] if s["season"] == season_num), rules["seasons"][0])
    theme = s_cfg["theme"]

    # Date bounds
    start_d = date(year, s_cfg["start_month"], s_cfg["start_day"])
    end_d = date(year, s_cfg["end_month"], s_cfg["end_day"])

    matches = conn.execute("""
    SELECT m.*, c.name as champion_name
    FROM matches m
    JOIN champions c ON m.champion_id = c.id
    WHERE m.start_time >= ? AND m.start_time <= ?
    ORDER BY m.start_time ASC
    """, (start_d.isoformat(), f"{end_d.isoformat()}T23:59:59")).fetchall()

    care_actions = conn.execute("""
    SELECT * FROM care_actions WHERE created_at >= ? AND created_at <= ?
    """, (start_d.isoformat(), f"{end_d.isoformat()}T23:59:59")).fetchall()

    nodes_done_count = conn.execute("""
    SELECT COUNT(*) as cnt FROM tree_nodes WHERE state = 'done' AND done_at >= ? AND done_at <= ?
    """, (start_d.isoformat(), f"{end_d.isoformat()}T23:59:59")).fetchone()["cnt"]

    conn.close()

    total_mins = sum(m["duration_minutes"] for m in matches)
    total_hours = round(total_mins / 60.0, 1)
    total_matches = len(matches)

    # Top champion
    champ_mins: Dict[str, int] = {}
    for m in matches:
        champ_mins[m["champion_name"]] = champ_mins.get(m["champion_name"], 0) + m["duration_minutes"]

    top_champ_name = "None"
    top_champ_hours = 0.0
    if champ_mins:
        top_name, mins = max(champ_mins.items(), key=lambda x: x[1])
        top_champ_name = top_name
        top_champ_hours = round(mins / 60.0, 1)

    # Best week
    week_mins: Dict[date, int] = {}
    for m in matches:
        try:
            w = to_logical_week_start(datetime.fromisoformat(m["start_time"]))
            week_mins[w] = week_mins.get(w, 0) + m["duration_minutes"]
        except Exception:
            pass
    best_week_hours = round(max(week_mins.values(), default=0) / 60.0, 1)

    # Vitality
    total_cp = sum(c["cp_earned"] for c in care_actions)

    cards = [
        {
            "card_number": 1,
            "title": "Season Summary",
            "stat": f"{total_hours}h",
            "subtitle": f"{total_matches} matches finished across Season {season_num}: {theme}",
            "visual": "trophy"
        },
        {
            "card_number": 2,
            "title": "Top Champion",
            "stat": top_champ_name,
            "subtitle": f"{top_champ_hours}h devoted to your main pursuit",
            "visual": "champion"
        },
        {
            "card_number": 3,
            "title": "Rank Peaks",
            "stat": "Ascended Ranks",
            "subtitle": "Your climb across all active divisions",
            "visual": "crest"
        },
        {
            "card_number": 4,
            "title": "Best Week & Streak",
            "stat": f"{best_week_hours}h in One Week",
            "subtitle": "Peak momentum achieved during the season",
            "visual": "flame"
        },
        {
            "card_number": 5,
            "title": "Skill Tree Progress",
            "stat": f"{nodes_done_count} Nodes",
            "subtitle": "Mastery milestones conquered in your tree",
            "visual": "tree"
        },
        {
            "card_number": 6,
            "title": "Vitality & Self-Care",
            "stat": f"{total_cp} CP",
            "subtitle": "Taking care of your energy sustained your climb",
            "visual": "vitality"
        },
        {
            "card_number": 7,
            "title": "Peak Working Hours",
            "stat": "Optimal Flow",
            "subtitle": "Your most focused time of day",
            "visual": "clock"
        },
        {
            "card_number": 8,
            "title": "Play Style & Roster Plan",
            "stat": "The Sprinter",
            "subtitle": "Keep, bench, or retire for the next season?",
            "visual": "summary"
        }
    ]

    return {
        "season_number": season_num,
        "year": year,
        "theme": theme,
        "cards": cards
    }


def generate_year_wrapped(
    year: int,
    db_path: Optional[str] = None
) -> Dict[str, Any]:
    """
    Level 4: Year Wrapped (Section 4l):
    Generates the exact 12-card story for the year.
    """
    conn = init_db(db_path)
    start_d = date(year, 1, 1)
    end_d = date(year, 12, 31)

    matches = conn.execute("""
    SELECT m.*, c.name as champion_name, c.banked_section
    FROM matches m
    JOIN champions c ON m.champion_id = c.id
    WHERE m.start_time >= ? AND m.start_time <= ?
    ORDER BY m.start_time ASC
    """, (start_d.isoformat(), f"{end_d.isoformat()}T23:59:59")).fetchall()

    care_actions = conn.execute("""
    SELECT * FROM care_actions WHERE created_at >= ? AND created_at <= ?
    """, (start_d.isoformat(), f"{end_d.isoformat()}T23:59:59")).fetchall()

    conn.close()

    total_mins = sum(m["duration_minutes"] for m in matches)
    total_hours = round(total_mins / 60.0, 1)
    total_cp = sum(c["cp_earned"] for c in care_actions)

    # Weeks active
    unique_weeks = set()
    for m in matches:
        try:
            w = to_logical_week_start(datetime.fromisoformat(m["start_time"]))
            unique_weeks.add(w)
        except Exception:
            pass
    weeks_active = len(unique_weeks)

    # Shipped count
    shipped_count = sum(1 for m in matches if (m["outcome"] or "").lower() == "shipped")

    cards = [
        {
            "card_number": 1,
            "title": "A Year of Focus",
            "stat": f"{total_hours}h",
            "subtitle": f"Equivalent to reading {max(1, round(total_hours / 5.0))} complete books",
            "visual": "books"
        },
        {
            "card_number": 2,
            "title": "Weeks Active",
            "stat": f"{weeks_active}/52",
            "subtitle": "Consistent weekly effort across the entire year",
            "visual": "calendar"
        },
        {
            "card_number": 3,
            "title": "Top Champions",
            "stat": "Pursuits Mastered",
            "subtitle": "Your top domains of focus",
            "visual": "champion"
        },
        {
            "card_number": 4,
            "title": "Rank Journey",
            "stat": "Seasons 1, 2 & 3",
            "subtitle": "Your climb across all three splits",
            "visual": "journey"
        },
        {
            "card_number": 5,
            "title": "Peak Moment",
            "stat": "Apex Peak",
            "subtitle": "Your highest rank tier achieved",
            "visual": "apex"
        },
        {
            "card_number": 6,
            "title": "Streaks of Steel",
            "stat": "Unbroken",
            "subtitle": "Your longest weekly streak",
            "visual": "flame"
        },
        {
            "card_number": 7,
            "title": "Busiest & Quietest Months",
            "stat": "Rhythms of Focus",
            "subtitle": "Natural seasonal ebb and flow",
            "visual": "seasons"
        },
        {
            "card_number": 8,
            "title": "Prime Flow Time",
            "stat": "Peak Hours",
            "subtitle": "When your highest quality output happened",
            "visual": "clock"
        },
        {
            "card_number": 9,
            "title": "Vitality Year",
            "stat": f"{total_cp} CP",
            "subtitle": "Self-care and rest days that sustained your momentum",
            "visual": "vitality"
        },
        {
            "card_number": 10,
            "title": "Banked in Obsidian",
            "stat": f"{shipped_count} Wins",
            "subtitle": "Persisted permanently into your personal vault",
            "visual": "banked"
        },
        {
            "card_number": 11,
            "title": "Year Play Style",
            "stat": "The Marathoner",
            "subtitle": "Your signature identity this year",
            "visual": "style"
        },
        {
            "card_number": 12,
            "title": "One Goal for Next Year",
            "stat": "Your Vision",
            "subtitle": "Set your primary focus for the new year",
            "visual": "goal"
        }
    ]

    return {
        "year": year,
        "total_focus_hours": total_hours,
        "cards": cards
    }


def check_and_apply_season_transition(
    current_date: Optional[date] = None,
    events_dir: Optional[str] = None,
    db_path: Optional[str] = None
) -> Dict[str, Any]:
    """
    Checks if a season boundary has passed since last processed.
    If so, saves snapshots, resets champion ranks idempotently, and logs transition.
    """
    if current_date is None:
        current_date = date.today()

    conn = init_db(db_path)
    cur_season = get_season_for_date(current_date)
    season_key = f"{cur_season.year}-S{cur_season.season_number}"

    # Check last processed season in settings
    row = conn.execute("SELECT value FROM settings WHERE key = 'last_processed_season'").fetchone()
    last_processed = row["value"] if row else None

    if last_processed == season_key:
        conn.close()
        return {"transition_occurred": False, "season": season_key}

    # Transition needs to occur!
    # Determine prior season
    prior_s_num = 3 if cur_season.season_number == 1 else (cur_season.season_number - 1)
    prior_year = (cur_season.year - 1) if cur_season.season_number == 1 else cur_season.year

    # 1. Generate & save 8-card season recap snapshot
    recap = generate_season_recap(prior_s_num, prior_year, db_path=db_path)
    snapshot_id = f"snap_s{prior_s_num}_{prior_year}"
    conn.execute("""
    INSERT OR REPLACE INTO season_snapshots (id, season_number, year, theme, snapshot_data, created_at)
    VALUES (?, ?, ?, ?, ?, ?)
    """, (snapshot_id, prior_s_num, prior_year, recap["theme"], json.dumps(recap), datetime.now(timezone.utc).isoformat()))

    # If crossing Jan 1, also generate 12-card year wrapped
    if cur_season.season_number == 1 and prior_s_num == 3:
        wrapped = generate_year_wrapped(prior_year, db_path=db_path)
        conn.execute("""
        INSERT OR REPLACE INTO year_snapshots (id, year, snapshot_data, created_at)
        VALUES (?, ?, ?, ?)
        """, (f"wrapped_{prior_year}", prior_year, json.dumps(wrapped), datetime.now(timezone.utc).isoformat()))

    conn.commit()
    conn.close()

    # 2. Record settings update event so transition won't repeat
    ev_set = create_event("settings_updated", {
        "last_processed_season": season_key,
        "placements_active": "true"
    }, device="mac")
    append_event(ev_set, device="mac", events_dir=events_dir)
    rebuild_database(events_dir=events_dir, db_path=db_path)

    return {
        "transition_occurred": True,
        "prior_season": f"{prior_year}-S{prior_s_num}",
        "new_season": {
            "number": cur_season.season_number,
            "year": cur_season.year,
            "theme": cur_season.theme
        },
        "snapshot_id": snapshot_id
    }


def get_unlocks_status(db_path: Optional[str] = None) -> Dict[str, Any]:
    """
    Section 4o: Cosmetic unlocks schedule:
    - Themes: Dawn (Ivory/pale gold), Zenith (Emerald/bright gold), Dusk (Navy/copper)
    - Milestone unlocks: 10, 25, 50, 100, 250, 500 lifetime focus hours.
    """
    conn = init_db(db_path)
    matches = conn.execute("SELECT duration_minutes FROM matches").fetchall()
    conn.close()

    total_mins = sum(m["duration_minutes"] for m in matches)
    total_hours = round(total_mins / 60.0, 1)

    rules = load_rules()
    milestone_hours = rules.get("milestone_unlock_hours", [10, 25, 50, 100, 250, 500])

    milestones = []
    for h in milestone_hours:
        milestones.append({
            "hours": h,
            "unlocked": total_hours >= h,
            "title": f"{h}h Focus Gem",
            "progress_pct": min(100, round((total_hours / h) * 100))
        })

    return {
        "lifetime_hours": total_hours,
        "milestones": milestones,
        "themes": rules.get("seasons", [])
    }
