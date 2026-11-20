"""
Season content of Vael (campaign chunk C1).

The content lives in content/ as sealed files. These tests check that every
file is valid and that the app never shows a season before its time.
"""
import _sandbox  # noqa: F401

import json
import sys
import unittest
from datetime import date
from pathlib import Path

sys.path.insert(0, str(Path(__file__).parent.parent))

from core.content import (CONTENT_DIR, campaign, check_all, manifest, seal_text, season, stage, unseal_text)


class TestContentFiles(unittest.TestCase):
    def test_every_file_is_valid(self):
        # Schema, dates, Legends, contrast, real-world names, one rite/voyage/bloom per year, bloom mix.
        self.assertEqual(check_all(), [])

    def test_ten_years_three_seasons_each(self):
        keys = [e["key"] for e in manifest()["seasons"]]
        self.assertEqual(len(keys), 30)
        self.assertEqual((keys[0], keys[-1]), ("2027-S1", "2036-S3"))

    def test_sealed_files_show_no_text(self):
        first = season("2027-S1")
        raw = (CONTENT_DIR / "sealed" / "2027-S1.seal").read_text()
        self.assertTrue(raw.startswith("HABIT-ARENA SEALED v1"))
        self.assertNotIn(first["name"], raw)
        self.assertEqual(unseal_text(seal_text(first, "x")), first)


class TestReveal(unittest.TestCase):
    def test_nothing_shows_before_the_teaser(self):
        c = campaign(date(2026, 12, 1))
        self.assertIsNone(c["current"])
        self.assertIsNone(c["teaser"])
        self.assertEqual(c["world"]["legends"], [])
        self.assertTrue(all(set(x) == {"key", "saga", "starts"} for x in c["locked"]))

    def test_teaser_two_weeks_before(self):
        self.assertEqual(stage("2027-S1", date(2026, 12, 17)), "sealed")
        self.assertEqual(stage("2027-S1", date(2026, 12, 18)), "teaser")
        c = campaign(date(2026, 12, 20))
        self.assertEqual(c["teaser"]["key"], "2027-S1")
        self.assertEqual(c["teaser"]["days_left"], 12)
        self.assertNotIn("premise", c["teaser"])
        self.assertNotIn("chapters", c["teaser"])

    def test_current_season_shows_chapters_week_by_week(self):
        c = campaign(date(2027, 1, 1))
        cur = c["current"]
        self.assertEqual((cur["key"], cur["week"], len(cur["chapters"]), cur["chapters_locked"]), ("2027-S1", 1, 1, 5))
        self.assertNotIn("sound", cur)
        c = campaign(date(2027, 2, 12))                        # week 7
        self.assertEqual(len(c["current"]["chapters"]), 3)

    def test_future_seasons_never_leak(self):
        c = campaign(date(2027, 1, 10))
        blob = json.dumps(c, ensure_ascii=False)
        for key in ("2027-S2", "2027-S3", "2028-S1", "2036-S3"):
            s = season(key)
            self.assertNotIn(s["name"], blob)
            self.assertNotIn(s["premise"][:40], blob)
        # Only Legends you have met are in the world view.
        self.assertEqual([x["id"] for x in c["world"]["legends"]], ["kassur"])
        self.assertEqual([x["id"] for x in c["world"]["regions"]], ["ossuar"])

    def test_past_seasons_open_fully(self):
        c = campaign(date(2027, 5, 3))
        self.assertEqual(c["current"]["key"], "2027-S2")
        self.assertEqual(c["past"][0]["key"], "2027-S1")
        self.assertEqual(len(c["past"][0]["chapters"]), 6)
        self.assertEqual(sorted(x["id"] for x in c["world"]["legends"]), ["imra", "kassur"])
        self.assertEqual(c["saga"]["saga"], 1)


if __name__ == "__main__":
    unittest.main()
