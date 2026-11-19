"""
Codex (Rulebook) Engine for Habit Arena.
Generates all 11 Codex chapters with live values loaded directly from config/rules.json.
"""

from typing import Dict, Any, List
from core.scoring import load_rules


def get_codex_chapters() -> List[Dict[str, Any]]:
    rules = load_rules()
    scoring = rules["scoring"]
    limits = rules["limits"]
    match = rules["match"]
    tiers = rules["tiers"]
    reset = rules["season_reset"]
    care = rules["care_points"]

    chapters = [
        {
            "id": "quick-start",
            "title": "Quick Start",
            "one_line": "Turn skills and projects into a game where progress is visible after every session.",
            "how_it_works": [
                "Pick or create a Champion representing a project or skill you care about.",
                "Click 'Start match' on your Champion card or Today's quest (default 25 minutes).",
                "Work with deep focus until the timer completes.",
                "Select your outcome in one tap: Shipped, Progress, or Stuck.",
                "Watch your LP count up, marks fill, and weekly streak grow."
            ],
            "numbers": [
                {"item": "Default match length", "value": f"{match['default_duration_minutes']} minutes"},
                {"item": "Minimum win threshold", "value": f"{match['min_win_minutes']} minutes"},
                {"item": "Recall break length", "value": f"{match['recall_break_minutes']} minutes"}
            ],
            "example": "Start a 25-minute match on Deep Learning. Finish Assignment 1. Tap 'Shipped' -> +35 LP and mark fills.",
            "related": ["matches-breaks", "lp-scoring", "ranks-marks"]
        },
        {
            "id": "matches-breaks",
            "title": "Matches, Breaks, and Outcomes",
            "one_line": "Every match ends with honest feedback, predictable points, and built-in rest.",
            "how_it_works": [
                "A match under 10 minutes is abandoned: 0 LP and no penalty.",
                "A match 10 minutes or longer is a win.",
                "Outcome 'Shipped' awards 35 LP (+15 bonus) and logs to Banked.md.",
                "Outcome 'Progress' awards base 20 LP.",
                "Outcome 'Stuck' awards 10 LP and asks 'What blocked you?' Stuck still counts as a win for streaks.",
                "After each match, a 5-minute Recall break offers +2 Care points."
            ],
            "numbers": [
                {"item": "Shipped Outcome", "value": f"+{scoring['outcome_lp']['shipped']} LP"},
                {"item": "Progress Outcome", "value": f"+{scoring['outcome_lp']['progress']} LP"},
                {"item": "Stuck Outcome", "value": f"+{scoring['outcome_lp']['stuck']} LP"},
                {"item": "Recall break finished", "value": f"+{care['recall_break_finished']} CP"}
            ],
            "example": "Hit a blocker on theory reading. Tap 'Stuck'. You receive 10 LP, log the blocker, and keep your streak.",
            "related": ["lp-scoring", "vitality-balance"]
        },
        {
            "id": "lp-scoring",
            "title": "LP and Scoring",
            "one_line": "LP measures your progress and never goes down during a season.",
            "how_it_works": [
                "Base LP is determined by your match outcome (Progress: 20, Shipped: 35, Stuck: 10).",
                "Your first win of the day on each Champion earns a +5 LP bonus.",
                "Meeting your weekly goal awards a +30 LP bonus.",
                "Achieving a Balanced Week gives +20 LP to every Champion that met its goal.",
                "Completing a skill tree node awards +40 LP.",
                "Daily cap: only the first 3 wins per Champion per day earn LP.",
                "Daily focus limit: after 4 hours of matches in one day, matches earn 0 LP (5h during Clash)."
            ],
            "numbers": [
                {"item": "First win of day bonus", "value": f"+{scoring['first_win_of_day_bonus_lp']} LP"},
                {"item": "Weekly goal met bonus", "value": f"+{scoring['weekly_goal_met_bonus_lp']} LP"},
                {"item": "Balanced Week bonus", "value": f"+{scoring['balanced_week_bonus_lp']} LP"},
                {"item": "Skill tree node bonus", "value": f"+{scoring['node_completed_bonus_lp']} LP"},
                {"item": "Daily LP win cap", "value": f"{limits['max_daily_lp_wins_per_champion']} wins/champion"},
                {"item": "Daily focus hours limit", "value": f"{limits['daily_focus_hours_limit']} hours"}
            ],
            "example": "Win 4 matches this week, meeting your goal -> 4 × 20 LP + first-win bonuses + 30 LP goal bonus = 130+ LP.",
            "related": ["ranks-marks", "streaks-shields"]
        },
        {
            "id": "ranks-marks",
            "title": "Ranks and Marks",
            "one_line": "Climb through 10 tiers from Iron to Challenger using 4 marks per division.",
            "how_it_works": [
                "Iron to Diamond each contain 4 divisions (IV, III, II, I).",
                "Each division has 4 diamond marks (pips). Each mark fills as LP rises.",
                "When the 4th mark fills, you advance to the next division.",
                "Marks never disappear; there are no rank demotions during a season.",
                "Master, Grandmaster, and Challenger show LP above the tier start.",
                "Apex gate: Master and above require at least 6 weeks of weekly streak in the current season."
            ],
            "numbers": [
                {"item": "Iron start", "value": f"{tiers[0]['start_lp']} LP"},
                {"item": "Bronze start", "value": f"{tiers[1]['start_lp']} LP"},
                {"item": "Silver start", "value": f"{tiers[2]['start_lp']} LP"},
                {"item": "Gold start", "value": f"{tiers[3]['start_lp']} LP"},
                {"item": "Platinum start", "value": f"{tiers[4]['start_lp']} LP"},
                {"item": "Emerald start", "value": f"{tiers[5]['start_lp']} LP"},
                {"item": "Diamond start", "value": f"{tiers[6]['start_lp']} LP"},
                {"item": "Master start", "value": f"{tiers[7]['start_lp']} LP"},
                {"item": "Grandmaster start", "value": f"{tiers[8]['start_lp']} LP"},
                {"item": "Challenger start", "value": f"{tiers[9]['start_lp']} LP"}
            ],
            "example": "Reaching 1000 LP promotes your Champion into Gold IV with 0/4 marks glowing.",
            "related": ["lp-scoring", "seasons-resets"]
        },
        {
            "id": "streaks-shields",
            "title": "Streaks and Shields",
            "one_line": "Weekly streaks protect long-term motivation, while shields forgive missed days.",
            "how_it_works": [
                "Weekly streak is the primary metric: weeks in a row your weekly goal was met.",
                "Daily streak tracks consecutive days with at least 1 win.",
                "You earn 1 shield for every 7 daily wins, up to 3 shields total.",
                "A shield automatically covers an unworked day without breaking your streak.",
                "Busy days never break your streak and do not consume a shield.",
                "When a streak ends, your best streak is always displayed alongside."
            ],
            "numbers": [
                {"item": "Wins per shield", "value": f"{limits['wins_per_shield']} daily wins"},
                {"item": "Max shield reserve", "value": f"{limits['max_shields']} shields"},
                {"item": "Day boundary", "value": f"{rules['day_start_hour']}:00 local time"},
                {"item": "Week boundary", "value": f"Monday {rules['day_start_hour']}:00 local time"}
            ],
            "example": "You have 1 shield and miss Tuesday. The shield protects your streak. Next win continues it.",
            "related": ["deadlines-busy-clash", "quick-start"]
        },
        {
            "id": "seasons-resets",
            "title": "Seasons, Resets, Recaps, and Unlocks",
            "one_line": "Three 4-month seasons keep progress fresh without erasing lifetime mastery.",
            "how_it_works": [
                "Season 1 runs Jan 1 - Apr 30 (Dawn), Season 2 runs May 1 - Aug 31 (Zenith), Season 3 runs Sep 1 - Dec 31 (Dusk).",
                "At season boundary (04:00), active Champions retain 60% of LP (max Emerald IV).",
                "Light activity Champions retain 30% of LP; inactive reset to Iron IV.",
                "After any reset, your first 5 wins award double LP for a fast climb.",
                "Mastery, best rank ever, and history never reset.",
                "Yearly reset on Jan 1 caps carryover at 25% of final LP or 1000 LP (Gold IV)."
            ],
            "numbers": [
                {"item": "Active reset rate", "value": f"{int(reset['active_lp_multiplier']*100)}% (max {reset['active_max_lp']} LP)"},
                {"item": "Light reset rate", "value": f"{int(reset['light_lp_multiplier']*100)}%"},
                {"item": "Placements double LP wins", "value": f"{scoring['placements_win_count']} wins"},
                {"item": "Yearly reset cap", "value": f"{reset['yearly_reset_max_lp']} LP"}
            ],
            "example": "Finish Season 2 as Diamond II (3400 LP) with 6 active weeks -> start Season 3 at Platinum I (2040 LP).",
            "related": ["ranks-marks", "weekly-checkup"]
        },
        {
            "id": "champions-trees-quests",
            "title": "Champions, Skill Trees, and Quests",
            "one_line": "Organize your life into up to 5 active Champions, structured by branches and quests.",
            "how_it_works": [
                "Group Champions into roles: School, Work, Health, Personal.",
                "You can have up to 5 active Champions (excluding Vitality). Additional Champions rest on the Bench.",
                "Benched Champions retain their stats and never decay during their first season break.",
                "Champions have Ranked mode (weekly goal risk) or Normal mode (no streak risk).",
                "Today view displays your Main Quest first, plus up to 3 prioritized quests."
            ],
            "numbers": [
                {"item": "Active Champion limit", "value": f"{limits['max_active_champions']} Champions"},
                {"item": "WIP quest limit", "value": "1 quest in progress"}
            ],
            "example": "Keep Deep Learning, Work Projects, and Reading active; Bench Spanish during exam weeks.",
            "related": ["quick-start", "deadlines-busy-clash"]
        },
        {
            "id": "vitality-balance",
            "title": "Vitality and Balance",
            "one_line": "The 70/30 rule ensures self-care moves your account level forward alongside deep work.",
            "how_it_works": [
                "Vitality is a permanent Champion earning Care Points (CP) instead of LP.",
                "Care actions: Recall break (+2), Sleep window (+15), Workout (+20), Rest day (+10), Meal/outside (+10), Shutdown note (+5).",
                "Daily CP cap is 60 CP. Weekly Checkup awards +10 CP outside the daily cap.",
                "The Balance meter targets at least 30% CP share of your weekly points.",
                "A Balanced Week (>=25% CP) gives a +20 LP bonus to all Champions meeting their goal.",
                "If CP share stays below 15% for 2 weeks, you receive an Overload alert with a free shield."
            ],
            "numbers": [
                {"item": "Target CP share", "value": f"{rules['balance']['target_cp_percent']}%"},
                {"item": "Balanced Week threshold", "value": f">={rules['balance']['balanced_week_min_cp_percent']}% CP"},
                {"item": "Daily CP cap", "value": f"{limits['max_daily_cp']} CP"},
                {"item": "Workout / run", "value": f"+{care['workout_or_run']} CP"}
            ],
            "example": "Work 10 matches (200 LP) and take 4 recall breaks + 2 workouts (48 CP) -> 19.3% CP. Take a planned rest day -> 23.3%.",
            "related": ["matches-breaks", "lp-scoring"]
        },
        {
            "id": "deadlines-busy-clash",
            "title": "Deadlines, Busy Days, and Clash",
            "one_line": "Outside pressures get pace lines and crunch sprints that protect your habit ranks.",
            "how_it_works": [
                "Deadlines have a pace bar: Ahead, On pace, or Behind.",
                "Marking Busy days automatically scales down your weekly goal: goal × free_days ÷ 7.",
                "A Busy day never breaks your daily streak and does not use a shield.",
                "Clash mode activates for urgent deadlines (<=14 days away and Behind).",
                "During Clash: other Champions freeze (streaks protected), daily focus limit increases to 5 hours.",
                "Delivering on time earns a Clash Victory badge and +50 LP.",
                "Clash is always followed by a Recovery week: CP is doubled and goals are halved."
            ],
            "numbers": [
                {"item": "Clash max duration", "value": f"{rules['deadlines']['clash_max_duration_days']} days"},
                {"item": "Clash victory bonus", "value": f"+{scoring['clash_victory_bonus_lp']} LP"},
                {"item": "Recovery CP multiplier", "value": f"{rules['deadlines']['recovery_cp_multiplier']}x"},
                {"item": "Recovery goal factor", "value": f"{int(rules['deadlines']['recovery_goal_factor']*100)}%"}
            ],
            "example": "Assignment due in 10 days while behind pace -> start Clash. Your other goals freeze safely while you sprint.",
            "related": ["streaks-shields", "seasons-resets"]
        },
        {
            "id": "weekly-checkup",
            "title": "Weekly Checkup",
            "one_line": "A 5-minute review from Sunday 16:00 to Monday 23:59 turns stats into next week's plan.",
            "how_it_works": [
                "Step 1: Look at weekly stats (focus hours, ship rate, balance, top blocker).",
                "Step 2: Reflect on what worked, what blocked you, and pick one single change.",
                "Step 3: Plan weekly goals, modes, and select your Main Quest for the week.",
                "Step 4: Commit. The summary card stays pinned to Home all week.",
                "Finishing the Checkup awards +10 CP (outside the daily cap).",
                "Skipping never breaks a streak."
            ],
            "numbers": [
                {"item": "Checkup window", "value": "Sunday 16:00 - Monday 23:59"},
                {"item": "Checkup reward", "value": f"+{care['weekly_checkup']} CP"},
                {"item": "Main Quest limit", "value": "1 quest per week"}
            ],
            "example": "Review your week on Sunday evening, notice morning matches had higher ship rates, commit to morning focus.",
            "related": ["quick-start", "vitality-balance"]
        },
        {
            "id": "changelog",
            "title": "Changelog",
            "one_line": "All rules, adjustments, and additions recorded with date and rationale.",
            "how_it_works": [
                "Every scoring change, cap adjustment, or new mechanic is logged here.",
                "Numbers in rules.json automatically propagate to every Codex chapter.",
                "Proposed changes must align with healthy habit research."
            ],
            "numbers": [
                {"item": "Initial build version", "value": "Stage 1 & 2 Core"},
                {"item": "Config file", "value": "config/rules.json"}
            ],
            "example": "Version 1.0 launched with 10 tiers, 4-month seasons, and 70/30 Vitality balance.",
            "related": ["quick-start"]
        }
    ]

    return chapters
