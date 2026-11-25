"""
Promotion and Mark Progression Logic for Habit Arena.
Determines whether an LP gain triggers mark fills, division promotions, or tier ascensions.
"""

from typing import Optional
from dataclasses import dataclass
from core.scoring import calculate_rank, RankInfo


@dataclass
class PromotionInfo:
    is_promoted: bool
    is_tier_promotion: bool
    is_apex_promotion: bool
    prev_rank: RankInfo
    new_rank: RankInfo
    marks_before: int
    marks_after: int
    marks_gained: int
    animation_type: str  # "mark_fill", "division_promo", "tier_promo", "apex_promo", "none"


def check_promotion(prev_lp: int, new_lp: int, weekly_streak: int = 6, preset: Optional[str] = "standard",
                    proof=None) -> PromotionInfo:
    """
    Compares rank and marks before and after an LP gain.
    Section 4:
    - Mark fills with short gold pulse.
    - 4th mark sends light up into crest, division number changes.
    - Tier ascension breaks old crest and forms new crest.
    """
    prev_rank = calculate_rank(prev_lp, current_weekly_streak=weekly_streak, preset=preset, proof=proof)
    new_rank = calculate_rank(new_lp, current_weekly_streak=weekly_streak, preset=preset, proof=proof)

    is_tier_promo = (new_rank.tier != prev_rank.tier)
    is_div_promo = (new_rank.division != prev_rank.division) and not is_tier_promo
    is_apex_promo = (new_rank.is_apex and not prev_rank.is_apex)
    is_promoted = is_tier_promo or is_div_promo or is_apex_promo

    marks_before = prev_rank.marks
    marks_after = new_rank.marks

    if is_apex_promo:
        anim = "apex_promo"
    elif is_tier_promo:
        anim = "tier_promo"
    elif is_div_promo:
        anim = "division_promo"
    elif marks_after > marks_before:
        anim = "mark_fill"
    else:
        anim = "none"

    marks_gained = max(0, marks_after - marks_before)
    if is_promoted and new_rank.marks_total > 0:
        marks_gained = 1  # 4th mark filled and rolled over

    return PromotionInfo(
        is_promoted=is_promoted,
        is_tier_promotion=is_tier_promo,
        is_apex_promotion=is_apex_promo,
        prev_rank=prev_rank,
        new_rank=new_rank,
        marks_before=marks_before,
        marks_after=marks_after,
        marks_gained=marks_gained,
        animation_type=anim
    )
