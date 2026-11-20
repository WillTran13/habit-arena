"""
Section 4m Item 7: 17-Week Season Curve Check Simulation.
Simulates a full season with a realistic mix of:
- 30% Shipped (35 LP), 60% Progress (20 LP), 10% Stuck (10 LP)
- Placements: 2x LP for first 5 wins
- First win of the day bonus (+5 LP)
- Weekly goal met (+30 LP)
- Balanced Week (+20 LP, 50% of weeks)
- Skill tree node done (+40 LP, 1 node every 2 weeks)
- Clash Victory (+50 LP, 1 per season)
"""

from typing import Dict, Any, Tuple
from core.scoring import calculate_rank, load_rules, RankInfo


def simulate_full_season_curve(
    wins_per_week: int,
    weeks: int = 17,
    rules_dict: Dict[str, Any] = None
) -> Tuple[int, RankInfo]:
    if rules_dict is None:
        rules_dict = load_rules()

    scoring_cfg = rules_dict["scoring"]
    shipped_lp = scoring_cfg.get("base_win_lp", 20) + scoring_cfg.get("shipped_bonus_lp", 15)
    progress_lp = scoring_cfg.get("base_win_lp", 20)
    stuck_lp = scoring_cfg.get("stuck_lp", 10)

    # 30% Shipped, 60% Progress, 10% Stuck
    avg_base_lp = (0.30 * shipped_lp) + (0.60 * progress_lp) + (0.10 * stuck_lp)

    total_wins = wins_per_week * weeks
    base_match_lp = total_wins * avg_base_lp

    # Placements: first 5 wins get 2x LP (multiplier 2.0 -> +1.0x extra)
    placement_wins = min(rules_dict["scoring"]["placements_win_count"], total_wins)
    placements_extra_lp = placement_wins * avg_base_lp

    # First win of the day bonus
    days_won_per_week = min(wins_per_week, 7)
    first_win_lp = days_won_per_week * rules_dict["scoring"]["first_win_of_day_bonus_lp"] * weeks

    # Weekly goal bonus (assuming user sets achievable goal and hits it)
    weekly_goal_lp = rules_dict["scoring"]["weekly_goal_met_bonus_lp"] * weeks if wins_per_week >= 1 else 0

    # Balanced week: 50% of weeks (8.5 weeks)
    balanced_weeks_count = weeks * 0.5
    balanced_week_lp = balanced_weeks_count * rules_dict["scoring"]["balanced_week_bonus_lp"]

    # Skill tree node done: 1 node every 2 weeks
    nodes_done = weeks // 2
    nodes_lp = nodes_done * rules_dict["scoring"]["node_completed_bonus_lp"]

    # Clash Victory: 1 per season for active champions
    clash_lp = rules_dict["scoring"]["clash_victory_bonus_lp"] if wins_per_week >= 2 else 0

    total_lp = int(
        base_match_lp +
        placements_extra_lp +
        first_win_lp +
        weekly_goal_lp +
        balanced_week_lp +
        nodes_lp +
        clash_lp
    )

    # For apex gates, assume weekly streak is maintained
    rank = calculate_rank(total_lp, current_weekly_streak=weeks)
    return total_lp, rank


def run_all_paces():
    paces = [
        (1, "Bronze", "Bronze (1 win/wk)"),
        (2, "Gold", "Gold (2 wins/wk)"),
        (3, "Platinum", "Platinum (3 wins/wk)"),
        (4, "Emerald", "Emerald (4 wins/wk)"),
        (6, "Diamond", "Diamond (6 wins/wk)"),
        (7, "Diamond", "Diamond (7 wins/wk)"),
        (10, "Grandmaster", "Grandmaster (10 wins/wk)"),
        (14, "Challenger", "Challenger (14 wins/wk)")
    ]

    results = []
    for wins, expected_tier, desc in paces:
        lp, rank = simulate_full_season_curve(wins)
        results.append({
            "wins_per_week": wins,
            "total_lp": lp,
            "rank": rank.display_name,
            "tier": rank.tier,
            "expected_tier": expected_tier,
            "description": desc
        })
    return results


if __name__ == "__main__":
    results = run_all_paces()
    print(f"{'Wins/Wk':<10} {'Total LP':<12} {'Rank Reached':<20} {'Spec Target':<25}")
    print("-" * 70)
    for r in results:
        print(f"{r['wins_per_week']:<10} {r['total_lp']:<12} {r['rank']:<20} {r['description']:<25}")
