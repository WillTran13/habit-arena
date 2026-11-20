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
        # A guest met during a season is named once that season is over.
        self.assertIn("ysmay", [x["id"] for x in campaign(date(2027, 9, 2))["world"]["legends"]])
        self.assertEqual(c["saga"]["saga"], 1)



class TestLoreReveal(unittest.TestCase):
    """The lore opens week by week and season by season, never early."""

    def test_whispers_follow_the_week_and_endings_wait(self):
        cur = campaign(date(2027, 2, 12))["current"]            # week 7
        self.assertEqual(len(cur["whispers"]), 7)
        self.assertEqual(cur["whisper"], cur["whispers"][-1])
        self.assertNotIn("epilogue", cur)
        self.assertNotIn("gift", cur)
        past = campaign(date(2027, 5, 3))["past"][0]
        self.assertEqual(len(past["whispers"]), 17)
        self.assertTrue(past["epilogue"]["lines"])
        self.assertTrue(past["gift"]["name"])

    def test_teaser_has_a_hook_but_no_story(self):
        tz = campaign(date(2026, 12, 20))["teaser"]
        self.assertTrue(tz["hook"])
        self.assertNotIn("invocation", tz)

    def test_legend_secrets_open_later(self):
        def legend(d, lid):
            return next(x for x in campaign(d)["world"]["legends"] if x["id"] == lid)
        k = legend(date(2027, 1, 10), "kassur")
        self.assertEqual((len(k["bio"]), k["verse"], k["ties"]), (1, None, []))
        self.assertEqual(len(legend(date(2027, 5, 3), "kassur")["bio"]), 1)    # his secret is told in the desert
        self.assertGreater(len(legend(date(2027, 9, 2), "kassur")["bio"]), 1)
        self.assertEqual(len(legend(date(2029, 1, 5), "hephra")["bio"]), 1)    # her secret waits for the Undercroft
        self.assertGreater(len(legend(date(2032, 9, 2), "hephra")["bio"]), 1)

    def test_history_and_tiers_open_with_the_climb(self):
        lore = campaign(date(2027, 1, 10))["world"]["lore"]
        self.assertEqual(len(lore["stair"]), 1)
        eras = [h["era"] for h in lore["history"]]
        self.assertNotIn("What Really Happened", eras)
        blob = json.dumps(campaign(date(2027, 1, 10)), ensure_ascii=False)
        self.assertNotIn("Sevrin", blob)
        self.assertEqual(len(campaign(date(2029, 1, 5))["world"]["lore"]["stair"]), 3)
        eras = [h["era"] for h in campaign(date(2032, 5, 3))["world"]["lore"]["history"]]
        self.assertIn("What Really Happened", eras)

    def test_every_season_is_fully_written(self):
        for e in manifest()["seasons"]:
            s = season(e["key"])
            self.assertEqual(len(s["chapters"]), 6, e["key"])
            self.assertTrue(all(len(c["text"].split()) >= 60 for c in s["chapters"]), e["key"])
            self.assertEqual(len(s["whispers"]), 17, e["key"])


class TestCampaignHub(unittest.TestCase):
    """The Season hub and Today read the campaign through these (Revision 4, chunk V2)."""

    def setUp(self):
        import os
        self._env = {k: os.environ.get(k) for k in ("HABIT_ARENA_DEV", "HABIT_ARENA_CAMPAIGN_DATE")}

    def tearDown(self):
        import os
        for k, v in self._env.items():
            if v is None:
                os.environ.pop(k, None)
            else:
                os.environ[k] = v

    def test_date_override_only_in_dev_mode(self):
        import os
        from core.content import campaign_today
        os.environ["HABIT_ARENA_CAMPAIGN_DATE"] = "2027-02-15"
        os.environ.pop("HABIT_ARENA_DEV", None)
        self.assertNotEqual(campaign_today(), date(2027, 2, 15))
        os.environ["HABIT_ARENA_DEV"] = "1"
        self.assertEqual(campaign_today(), date(2027, 2, 15))

    def test_campaign_names_its_day(self):
        self.assertEqual(campaign(date(2027, 2, 15))["today"], "2027-02-15")

    def test_brief_for_today_and_the_rail(self):
        import os
        from core.queries import _campaign_brief
        os.environ["HABIT_ARENA_DEV"] = "1"
        os.environ["HABIT_ARENA_CAMPAIGN_DATE"] = "2027-02-15"      # week 7 of the first season
        b = _campaign_brief(None)
        cur = b["current"]
        self.assertEqual((cur["key"], cur["week"]), ("2027-S1", 7))
        self.assertTrue(cur["whisper"])
        self.assertEqual([c["n"] for c in cur["chapters"]], [1, 2, 3])
        self.assertEqual(cur["chapters_locked"], 3)
        self.assertTrue(all("text" not in c for c in cur["chapters"]))   # chapter text stays in /api/campaign
        self.assertIsNone(b["ended"])
        os.environ["HABIT_ARENA_CAMPAIGN_DATE"] = "2027-05-10"      # the second season: the first has ended
        b = _campaign_brief(None)
        self.assertEqual((b["current"]["key"], b["ended"]["key"]), ("2027-S2", "2027-S1"))

    def test_teaser_brief_has_colors_and_hook_but_no_story(self):
        import os
        from core.queries import _campaign_brief
        os.environ["HABIT_ARENA_DEV"] = "1"
        os.environ["HABIT_ARENA_CAMPAIGN_DATE"] = "2026-12-20"
        b = _campaign_brief(None)
        self.assertIsNone(b["current"])
        tz = b["teaser"]
        self.assertEqual(tz["days_left"], 12)
        self.assertTrue(tz["hook"] and tz["theme"]["colors"]["primary"])
        self.assertEqual(set(tz), {"key", "name", "tagline", "hook", "kind", "days_left", "starts", "theme"})

    def test_nothing_before_the_teaser(self):
        import os
        from core.queries import _campaign_brief
        os.environ["HABIT_ARENA_DEV"] = "1"
        os.environ["HABIT_ARENA_CAMPAIGN_DATE"] = "2026-11-20"
        b = _campaign_brief(None)
        self.assertEqual((b["current"], b["teaser"], b["ended"]), (None, None, None))


if __name__ == "__main__":
    unittest.main()
