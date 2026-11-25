import _sandbox  # noqa: F401  (temporary data folder and fixed time zone)
import unittest
import tempfile
import shutil
from pathlib import Path
import sys

sys.path.insert(0, str(Path(__file__).parent.parent))

from core.scoring import calculate_rank, score_match
from core.banked import append_to_banked_md, export_match_to_banked
from core.promotions import check_promotion, PromotionInfo


from core.scoring import load_rules


def _tier(name):
    from core.scoring import tier_table
    return next(t for t in tier_table("standard") if t["name"] == name)


class TestVictoryAndBanked(unittest.TestCase):
    def setUp(self):
        self.test_dir = tempfile.mkdtemp()
        self.banked_file = Path(self.test_dir) / "Banked.md"

    def tearDown(self):
        shutil.rmtree(self.test_dir)

    def test_promotion_detection(self):
        """
        Detects division promotion, tier promotion, and mark progression.
        """
        # Division promotion: Bronze IV -> Bronze III
        # Bronze start: 200 LP, division size: 75 LP.
        # Bronze IV: 200..274 LP. Bronze III: 275..349 LP.
        p_div = check_promotion(prev_lp=int(_tier('Bronze')['start_lp'] + _tier('Bronze')['division_size'] - 10), new_lp=int(_tier('Bronze')['start_lp'] + _tier('Bronze')['division_size'] + 10), weekly_streak=6)
        self.assertTrue(p_div.is_promoted)
        self.assertFalse(p_div.is_tier_promotion)
        self.assertEqual(p_div.prev_rank.display_name, "Bronze IV")
        self.assertEqual(p_div.new_rank.display_name, "Bronze III")

        # Tier promotion: Silver I (490 LP) -> Gold IV (510 LP -> Gold starts at 1000, wait, Silver is 500..999)
        # Silver starts at 500, ends at 999. Gold starts at 1000.
        # 980 LP -> 1015 LP is Silver I -> Gold IV!
        p_tier = check_promotion(prev_lp=_tier('Gold')['start_lp'] - 20, new_lp=_tier('Gold')['start_lp'] + 15, weekly_streak=6)
        self.assertTrue(p_tier.is_promoted)
        self.assertTrue(p_tier.is_tier_promotion)
        self.assertEqual(p_tier.prev_rank.tier, "Silver")
        self.assertEqual(p_tier.new_rank.tier, "Gold")
        self.assertEqual(p_tier.new_rank.division, "IV")

        # Mark progression without promotion (e.g. Iron IV 0 marks -> Iron IV 1 mark)
        mark = _tier('Iron')['division_size'] / 4
        p_mark = check_promotion(prev_lp=0, new_lp=int(mark) + 1, weekly_streak=6)
        self.assertFalse(p_mark.is_promoted)
        self.assertEqual(p_mark.new_rank.marks, 1)

    def test_banked_md_export_on_shipped(self):
        """
        Section 4g & 4m: Shipped match adds a line to Banked.md under data, school, social, or life.
        """
        # Append line under school
        append_to_banked_md(
            file_path=str(self.banked_file),
            section="school",
            line="Deep Learning: Shipped Backprop Assignment Q1 (+35 LP)",
            timestamp_str="2026-11-19 14:00"
        )

        content = self.banked_file.read_text(encoding="utf-8")
        self.assertIn("## school", content)
        self.assertIn("- 2026-11-19 14:00 Deep Learning: Shipped Backprop Assignment Q1 (+35 LP)", content)

        # Append another under data
        append_to_banked_md(
            file_path=str(self.banked_file),
            section="data",
            line="Spatial Validator: Cleaned dataset schema (+35 LP)",
            timestamp_str="2026-11-19 16:30"
        )

        content2 = self.banked_file.read_text(encoding="utf-8")
        self.assertIn("## data", content2)
        self.assertIn("## school", content2)

    def test_export_match_helper(self):
        # Shipped outcome should export
        exported = export_match_to_banked(
            file_path=str(self.banked_file),
            champion_name="Deep Learning",
            banked_section="school",
            outcome="shipped",
            note="Completed theory questions",
            lp_earned=35
        )
        self.assertTrue(exported)

        # Progress outcome should NOT export to Banked.md
        exported_prog = export_match_to_banked(
            file_path=str(self.banked_file),
            champion_name="Deep Learning",
            banked_section="school",
            outcome="progress",
            note="Reading paper",
            lp_earned=20
        )
        self.assertFalse(exported_prog)


if __name__ == "__main__":
    unittest.main()
