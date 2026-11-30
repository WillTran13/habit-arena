"""
A Champion's horizon (November 30, 2026): an optional Target End Date on a Champion.

With an end date, the Champion's rank runs for its whole horizon (no season reset) on a
ladder scaled to the horizon's days: the season pace for Bronze to Diamond, a daily
focus density with an hour floor for Master, Grandmaster and Challenger, and a daily focus
limit for its rank LP that follows its preset. Without one, nothing changes.
"""
import _sandbox  # noqa: F401  (temporary data folder and fixed time zone)

import sys
import unittest
from datetime import date, timedelta
from pathlib import Path

sys.path.insert(0, str(Path(__file__).parent.parent))

import test_api_flow
from core.clock import now_utc
from core.streaks import to_logical_day


class TestEndDateOverHttp(test_api_flow.TestApiFlow):
    """The Target End Date through the HTTP commands (Swift has the same)."""

    test_full_click_path = None  # runs once, in test_api_flow

    def champ(self, **extra):
        body = {"name": "Course", "role": "School"}
        body.update(extra)
        return self.post("/api/champions", body)["champion"]["id"]

    def champ_state(self, cid):
        return next(c for c in self.get("/api/state")["champions"] if c["id"] == cid)

    def test_no_end_date_is_an_open_champion(self):
        c = self.champ_state(self.champ())
        self.assertIsNone(c["end_date"])
        self.assertIsNone(c["horizon"])

    def test_end_date_is_kept_and_shown_as_a_horizon(self):
        today = to_logical_day(now_utc())
        end = today + timedelta(days=29)
        cid = self.champ(end_date=end.isoformat())
        c = self.champ_state(cid)
        self.assertEqual(c["end_date"], end.isoformat())
        self.assertEqual(c["horizon"], {"start": today.isoformat(), "end": end.isoformat(), "days": 30,
                                         "days_left": 29, "over": False})

    def test_end_date_changes_and_clears(self):
        today = to_logical_day(now_utc())
        cid = self.champ(end_date=(today + timedelta(days=6)).isoformat())
        self.post("/api/champions/update", {"id": cid, "end_date": (today + timedelta(days=13)).isoformat()})
        self.assertEqual(self.champ_state(cid)["horizon"]["days"], 14)
        self.post("/api/champions/update", {"id": cid, "end_date": ""})
        c = self.champ_state(cid)
        self.assertIsNone(c["end_date"])
        self.assertIsNone(c["horizon"])

    def test_end_date_on_the_first_day_is_a_one_day_horizon(self):
        today = to_logical_day(now_utc())
        c = self.champ_state(self.champ(end_date=today.isoformat()))
        self.assertEqual((c["horizon"]["days"], c["horizon"]["days_left"]), (1, 0))

    def test_bad_or_early_end_dates_are_refused(self):
        today = to_logical_day(now_utc())
        res = self.post("/api/champions", {"name": "Bad", "end_date": "next friday"}, expect_ok=False)
        self.assertEqual(res["code"], "bad_end_date")
        res = self.post("/api/champions", {"name": "Early", "end_date": (today - timedelta(days=1)).isoformat()},
                        expect_ok=False)
        self.assertEqual(res["code"], "end_before_start")
        cid = self.champ()
        res = self.post("/api/champions/update", {"id": cid, "end_date": "2020-01-01"}, expect_ok=False)
        self.assertEqual(res["code"], "end_before_start")
        self.assertIsNone(self.champ_state(cid)["end_date"])

    def test_state_rank_uses_the_horizon_ladder(self):
        today = to_logical_day(now_utc())
        cid = self.champ(end_date=(today + timedelta(days=29)).isoformat())
        c = self.champ_state(cid)
        self.assertEqual(c["rank"]["preset"], "standard@30")
        self.assertEqual(c["horizon"]["days"], 30)
        self.assertEqual(self.champ_state(self.champ())["rank"]["preset"], "standard")




from core.scoring import TreeProof, calculate_rank, load_rules, preset_name, rank_progress, tier_table  # noqa: E402
from test_rank_revamp import LedgerHarness  # noqa: E402
from datetime import datetime, timezone  # noqa: E402

FULL = TreeProof(branches_total=3, branches_done=3, nodes_total=10, nodes_done=10, fresh_nodes=1)


def lines(preset):
    return [t["start_lp"] for t in tier_table(preset)]


class TestHorizonLadder(unittest.TestCase):
    def test_a_30_day_standard_horizon(self):
        # Bronze..Diamond: the season pace (hours a week / 7 x 30 days); Master..Challenger:
        # 3, 4 and 5 h a day x 30 days; each at its tier's LP per hour in the season ladder.
        self.assertEqual(lines("standard@30"), [0, 855, 1497, 2307, 3053, 3983, 5072, 8515, 11099, 13636])

    def test_the_hour_floor_holds_a_short_horizon(self):
        # One week: 40, 60 and 80 h (not 21, 28 and 35) for Master, Grandmaster and Challenger.
        self.assertEqual(lines("standard@7"), [0, 199, 349, 538, 712, 929, 1184, 3784, 5549, 7273])

    def test_a_season_long_horizon_keeps_the_season_pace_below_master(self):
        # 17 weeks: Bronze..Diamond land on the season ladder's own lines.
        for preset in ("light", "standard", "intense"):
            self.assertEqual(lines(f"{preset}@119")[:7], lines(preset)[:7], preset)
            self.assertGreater(lines(f"{preset}@119")[7], lines(preset)[7], preset)

    def test_the_top_needs_four_five_or_six_hours_a_day(self):
        rules = load_rules()
        rk = rules["rank"]
        for preset, per_day in (("light", 4), ("standard", 5), ("intense", 6)):
            cfg = rk["presets"][preset]
            rate = cfg["start_lp"][9] / (cfg["hours_per_week"][9] * rk["ladder_weeks"] * 60)
            self.assertEqual(lines(f"{preset}@100")[9], int(per_day * 100 * 60 * rate + 0.5), preset)

    def test_lines_always_rise(self):
        for preset in ("light", "standard", "intense"):
            for days in list(range(1, 60)) + [90, 120, 200, 365, 1000]:
                ls = lines(f"{preset}@{days}")
                self.assertEqual(ls, sorted(set(ls)), (preset, days))
                self.assertEqual(len(ls), 10)

    def test_preset_names(self):
        self.assertEqual(preset_name("standard@30"), "standard@30")
        self.assertEqual(preset_name(" Intense@12 "), "intense@12")
        for odd in ("huge@30", "standard@0", "standard@x", "standard@", "@30", "vitality@30"):
            self.assertEqual(preset_name(odd), "standard", odd)

    def test_the_streak_gate_follows_the_horizon(self):
        # Whole weeks minus 1, between 1 and the usual 6.
        for days, need in ((7, 1), (14, 1), (21, 2), (30, 3), (49, 6), (120, 6)):
            master = lines(f"standard@{days}")[7]
            ok = calculate_rank(master, current_weekly_streak=need, preset=f"standard@{days}", proof=FULL)
            short = calculate_rank(master, current_weekly_streak=need - 1, preset=f"standard@{days}", proof=FULL)
            self.assertEqual(ok.tier, "Master", days)
            self.assertEqual((short.tier, short.is_master_ready), ("Diamond", True), days)
        self.assertEqual(calculate_rank(lines("standard")[7], current_weekly_streak=5, preset="standard", proof=FULL).tier,
                         "Diamond")

    def test_rank_progress_names_the_horizon(self):
        self.assertEqual(rank_progress(900, 0, "standard@30")["preset"], "standard@30")
        self.assertEqual(rank_progress(900, 0, "standard@30")["tier"], "Bronze")


class TestHorizonInTheLedger(LedgerHarness):
    def horizon(self, cid, end, preset=None):
        self.champion(cid, goal=3, preset=preset)
        self.conn.execute("UPDATE champions SET end_date = ? WHERE id = ?", (end, cid))
        self.conn.execute("INSERT INTO champion_history (champion_id, key, value, effective_at) VALUES (?, 'end_date', ?, ?)",
                          (cid, end, self.created))

    @staticmethod
    def season_lp(res, cid, skey):
        return sum(r[3] for r in res.rows if r[1] == cid and r[5] == skey)

    def test_no_season_reset_for_a_horizon(self):
        self.horizon("h1", "2027-03-31")
        for i in range(12):
            d = date(2026, 11, 2) + timedelta(days=i)
            self.match(d, 9, minutes=60, cid="h1")
            self.match(d, 15, minutes=60, cid="c1")
        res = self.ledger(date(2027, 1, 10))
        before_h, before_c = self.season_lp(res, "h1", "2026-S3"), self.season_lp(res, "c1", "2026-S3")
        self.assertGreater(before_c, 0)
        self.assertEqual(self.season_lp(res, "h1", "2027-S1"), before_h)       # all of it carried
        self.assertLess(self.season_lp(res, "c1", "2027-S1"), before_c * 0.3)  # the yearly reset

    def test_the_daily_limit_for_rank_follows_the_preset(self):
        self.horizon("h1", "2027-03-31")                      # Standard: 5 h
        self.horizon("h2", "2027-03-31", preset="intense")    # Intense: 6 h
        days = {"c1": date(2026, 11, 10), "h1": date(2026, 11, 11), "h2": date(2026, 11, 12)}
        ids = {cid: [self.match(d, h, minutes=60, cid=cid) for h in range(6, 13)] for cid, d in days.items()}
        res = self.ledger(date(2026, 11, 15))
        counted = {cid: sum(1 for m in ms if self.lp(res, m)[0] > 0) for cid, ms in ids.items()}
        self.assertEqual(counted, {"c1": 4, "h1": 5, "h2": 6})
        # Embers keep today's rules (3 wins a day, the 4-hour limit).
        for cid, ms in ids.items():
            self.assertEqual([self.reward(res, m) for m in ms], [25, 20, 20, 0, 0, 0, 0], cid)

    def test_an_open_champion_is_unchanged_by_another_horizon(self):
        self.horizon("h1", "2026-12-15")
        d = date(2026, 11, 10)
        a = self.match(d, 6, minutes=200)
        b = self.match(d, 10, minutes=60)
        res = self.ledger(date(2026, 11, 15))
        self.assertEqual((self.lp(res, a)[0], self.lp(res, b)[0]), (145, 40))


class TestHorizonCodex(unittest.TestCase):
    """The Codex chapter on Target End Dates shows the live numbers from rules.json."""

    def test_every_number_is_filled_in(self):
        from core.codex import get_codex_chapters
        ch = next(c for c in get_codex_chapters() if c["id"] == "target-end-dates")
        texts = [ch["one_line"], ch["example"], *ch["how_it_works"], *(n["value"] for n in ch["numbers"])]
        self.assertFalse([t for t in texts if "{" in t])
        self.assertIn("Standard 3 / 4 / 5, Intense 4 / 5 / 6 hours a day", ch["how_it_works"][4])
        self.assertIn("40 / 60 / 80 hours", ch["how_it_works"][4])
        self.assertIn("Master, Grandmaster and Challenger", ch["how_it_works"][4])
        self.assertIn("needs 150 focused hours", ch["example"])
        self.assertIn("at least 80 hours", ch["example"])
        self.assertIn("give only 35 in a week", ch["example"])


class TestInsiderCodex(unittest.TestCase):
    """The Insider's Codex chapter (November 30, 2026) shows its sizes from rules.json."""

    def test_every_number_is_filled_in(self):
        from core.codex import get_codex_chapters
        ch = next(c for c in get_codex_chapters() if c["id"] == "all-being-insider")
        texts = [ch["one_line"], ch["example"], *ch["how_it_works"], *(n["value"] for n in ch["numbers"])]
        self.assertFalse([t for t in texts if "{" in t])
        self.assertIn("your last 4 weeks", ch["how_it_works"][1])
        self.assertIn("at most 12 facts", ch["how_it_works"][1])
        self.assertIn("Up to 3 golden lanterns", ch["how_it_works"][2])
        self.assertIn("Up to 3 storms", ch["how_it_works"][2])
        self.assertIn("3 to 5 first steps", ch["how_it_works"][7])
        self.assertIn("after 23:00", ch["example"])


if __name__ == "__main__":
    unittest.main()
