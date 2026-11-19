import unittest
import tempfile
import shutil
from pathlib import Path
import sys

sys.path.insert(0, str(Path(__file__).parent.parent))

from core.banked import export_match_to_banked
from core.promotions import check_promotion


class TestStage4E2E(unittest.TestCase):
    def setUp(self):
        self.test_dir = tempfile.mkdtemp()
        self.banked_file = Path(self.test_dir) / "Banked.md"

    def tearDown(self):
        shutil.rmtree(self.test_dir)

    def test_stage4_full_flow(self):
        # 1. Shipped match exports to Banked.md under school
        exported = export_match_to_banked(
            file_path=str(self.banked_file),
            champion_name="Deep Learning",
            banked_section="school",
            outcome="shipped",
            note="Completed backpropagation derivation",
            lp_earned=35
        )
        self.assertTrue(exported)
        content = self.banked_file.read_text(encoding="utf-8")
        self.assertIn("## school", content)
        self.assertIn("Deep Learning: Completed backpropagation derivation (+35 LP)", content)

        # 2. Division promotion Bronze IV -> Bronze III
        promo = check_promotion(prev_lp=260, new_lp=280, weekly_streak=6)
        self.assertTrue(promo.is_promoted)
        self.assertEqual(promo.animation_type, "division_promo")
        self.assertEqual(promo.new_rank.division, "III")

        # 3. Apex ascension Diamond I -> Master
        promo_apex = check_promotion(prev_lp=3840, new_lp=3865, weekly_streak=6)
        self.assertTrue(promo_apex.is_promoted)
        self.assertEqual(promo_apex.animation_type, "apex_promo")
        self.assertEqual(promo_apex.new_rank.tier, "Master")


if __name__ == "__main__":
    unittest.main()
