"""
Rank revamp (docs/RANK_REVAMP.md, November 24, 2026).

Session LP from focused minutes (90-minute knee, result and stretch factors), a
preset ladder per Champion, skill-tree gates, decay with a rested pool at Diamond
and up, Mastery to M15, and reward points that keep today's values (Embers,
account level and the Balance meter must not move).
"""
import _sandbox  # noqa: F401  (temporary data folder and fixed time zone)

import copy
import json
import shutil
import sys
import tempfile
import unittest
from datetime import date, datetime, timedelta, timezone
from pathlib import Path
from unittest import mock

sys.path.insert(0, str(Path(__file__).parent.parent))

from core.clock import now_utc
from core.database import SCHEMA_VERSION, init_db
from core.events import append_event, create_event
from core.ledger import compute_ledger
from core.scoring import (TreeProof, calculate_mastery, calculate_rank, load_rules, node_bonus,
                          rank_progress, session_lp, tier_table)
from core.seasons_calc import calculate_season_reset

FULL = TreeProof(branches_total=3, branches_done=3, nodes_total=10, nodes_done=10, fresh_nodes=1)
NONE = TreeProof(branches_total=0, branches_done=0, nodes_total=0, nodes_done=0, fresh_nodes=0)


def start(preset, name):
    return next(t for t in tier_table(preset) if t["name"] == name)["start_lp"]


class TestSessionLP(unittest.TestCase):
    def test_table(self):
        cases = [
            (25, "progress", False, 25), (50, "progress", False, 50), (90, "progress", True, 113),
            (90, "shipped", False, 158), (120, "progress", False, 105), (180, "progress", False, 135),
            (240, "progress", False, 135), (25, "stuck", False, 13), (91, "progress", False, 91),
            (10, "progress", False, 10), (90, "shipped", True, 197), (60, "stuck", True, 38),
        ]
        for minutes, outcome, stretch, want in cases:
            with self.subTest(minutes=minutes, outcome=outcome, stretch=stretch):
                self.assertEqual(session_lp(minutes, outcome, stretch), want)

    def test_never_falls_and_stops_after_180(self):
        prev = 0
        for m in range(0, 400):
            lp = session_lp(m, "progress", False)
            self.assertGreaterEqual(lp, prev)
            prev = lp
        self.assertEqual(session_lp(181, "progress", False), session_lp(500, "progress", False))

    def test_unknown_outcome_counts_as_progress(self):
        self.assertEqual(session_lp(40, "odd", False), 40)


class TestLadder(unittest.TestCase):
    def test_presets_rise_and_start_at_zero(self):
        for preset in ("light", "standard", "intense"):
            t = tier_table(preset)
            self.assertEqual([x["name"] for x in t][0], "Iron")
            self.assertEqual(t[0]["start_lp"], 0)
            starts = [x["start_lp"] for x in t]
            self.assertEqual(starts, sorted(set(starts)), preset)
            self.assertEqual(len(t), 10)

    def test_lines_follow_the_hours_table(self):
        rules = copy.deepcopy(load_rules())
        rk = rules["rank"]
        for preset in ("light", "standard", "intense"):
            self.assertEqual([t["start_lp"] for t in tier_table(preset, rules)], rk["presets"][preset]["start_lp"])
        # Without curve-check lines, a line is hours x weeks x 60 x scale.
        del rk["presets"]["standard"]["start_lp"]
        hours = rk["presets"]["standard"]["hours_per_week"]
        k = rk["ladder_weeks"] * 60 * rk["ladder_scale"]
        for tier, h in zip(tier_table("standard", rules), hours):
            self.assertEqual(tier["start_lp"], int(h * k + 0.5))
        self.assertLess(start("light", "Gold"), start("standard", "Gold"))
        self.assertLess(start("standard", "Gold"), start("intense", "Gold"))

    def test_vitality_keeps_todays_table(self):
        self.assertEqual(tier_table("vitality"), load_rules()["tiers"])

    def test_unknown_preset_is_standard(self):
        self.assertEqual(tier_table("odd"), tier_table("standard"))

    def test_divisions_and_partial_mark(self):
        t = next(x for x in tier_table("standard") if x["name"] == "Gold")
        mark = t["division_size"] / 4
        r = rank_progress(t["start_lp"] + int(mark * 1.5), 6, "standard", FULL)
        self.assertEqual(r["tier"], "Gold")
        self.assertEqual(r["division"], "IV")
        self.assertEqual(r["marks"], 1)
        self.assertGreater(r["mark_progress"], 0.3)
        self.assertLess(r["mark_progress"], 0.7)


class TestTierEdges(unittest.TestCase):
    """Every tier line on every scale: the line itself is the new tier, one LP less is the old one."""

    def test_every_line_on_every_scale(self):
        for preset in ("light", "standard", "intense", "vitality"):
            table = tier_table(preset)
            for i, t in enumerate(table[1:], start=1):
                with self.subTest(preset=preset, tier=t["name"]):
                    at = calculate_rank(t["start_lp"], 6, preset, FULL)
                    below = calculate_rank(t["start_lp"] - 1, 6, preset, FULL)
                    self.assertEqual(at.tier, t["name"])
                    self.assertEqual(below.tier, table[i - 1]["name"])
                    if table[i - 1]["has_divisions"]:
                        self.assertEqual((below.division, below.marks), ("I", 3))
                    if t["has_divisions"]:
                        self.assertEqual((at.division, at.marks), ("IV", 0))

    def test_gate_and_streak_together(self):
        master = start("standard", "Master")
        half = TreeProof(branches_total=3, branches_done=2, nodes_total=10, nodes_done=5, fresh_nodes=1)
        r = calculate_rank(master + 100, 3, "standard", FULL)          # tree ready, streak short
        self.assertTrue(r.is_master_ready)
        self.assertEqual(r.display_name, "Diamond I")
        r = calculate_rank(master + 100, 6, "standard", half)          # streak fine, tree at 50%
        self.assertEqual((r.tier, r.gate_tier, r.gate_need), ("Diamond", "Master", "tree75"))
        self.assertEqual(r.banked_lp, 100)
        r = calculate_rank(master + 100, 3, "standard", half)          # both short: the tree holds it
        self.assertEqual((r.tier, r.gate_need), ("Diamond", "tree75"))


class TestGates(unittest.TestCase):
    def test_platinum_needs_a_branch_and_a_new_node(self):
        lp = start("standard", "Platinum")
        held = calculate_rank(lp, 6, "standard", NONE)
        self.assertEqual((held.tier, held.division, held.marks), ("Gold", "I", 3))
        self.assertEqual(held.gate_tier, "Platinum")
        self.assertEqual(held.gate_need, "tree")
        one = TreeProof(branches_total=3, branches_done=1, nodes_total=9, nodes_done=3, fresh_nodes=1)
        self.assertEqual(calculate_rank(lp, 6, "standard", one).display_name, "Platinum IV")
        stale = TreeProof(branches_total=3, branches_done=1, nodes_total=9, nodes_done=3, fresh_nodes=0)
        r = calculate_rank(lp, 6, "standard", stale)
        self.assertEqual((r.tier, r.gate_need), ("Gold", "fresh_node"))
        some = TreeProof(branches_total=3, branches_done=0, nodes_total=9, nodes_done=2, fresh_nodes=1)
        self.assertEqual(calculate_rank(lp, 6, "standard", some).gate_need, "branch")

    def test_banked_lp_keeps_counting(self):
        lp = start("standard", "Platinum") + 777
        r = calculate_rank(lp, 6, "standard", NONE)
        self.assertEqual(r.banked_lp, 777)
        p = rank_progress(lp, 6, "standard", NONE)
        self.assertEqual(p["gate"]["tier"], "Platinum")
        self.assertEqual(p["gate"]["banked_lp"], 777)

    def test_diamond_needs_two_branches(self):
        lp = start("standard", "Diamond")
        one = TreeProof(branches_total=3, branches_done=1, nodes_total=9, nodes_done=3, fresh_nodes=1)
        r = calculate_rank(lp, 6, "standard", one)
        self.assertEqual((r.tier, r.division, r.gate_need), ("Emerald", "I", "branch2"))
        two = TreeProof(branches_total=3, branches_done=2, nodes_total=9, nodes_done=6, fresh_nodes=1)
        self.assertEqual(calculate_rank(lp, 6, "standard", two).display_name, "Diamond IV")

    def test_apex_tiers_need_most_of_the_tree(self):
        lp = start("standard", "Master")
        seven = TreeProof(branches_total=3, branches_done=2, nodes_total=10, nodes_done=7, fresh_nodes=1)
        r = calculate_rank(lp, 6, "standard", seven)
        self.assertEqual((r.tier, r.division, r.gate_need), ("Diamond", "I", "tree75"))
        eight = TreeProof(branches_total=3, branches_done=2, nodes_total=10, nodes_done=8, fresh_nodes=1)
        self.assertEqual(calculate_rank(lp, 6, "standard", eight).tier, "Master")
        gm = start("standard", "Grandmaster") + 50
        r = calculate_rank(gm, 6, "standard", eight)
        self.assertEqual((r.tier, r.gate_tier, r.gate_need, r.banked_lp), ("Master", "Grandmaster", "tree90", 50))
        self.assertEqual(r.lp_above_tier, start("standard", "Grandmaster") - 1 - start("standard", "Master"))
        nine = TreeProof(branches_total=3, branches_done=2, nodes_total=10, nodes_done=9, fresh_nodes=1)
        self.assertEqual(calculate_rank(gm, 6, "standard", nine).tier, "Grandmaster")
        ch = start("standard", "Challenger")
        self.assertEqual(calculate_rank(ch, 6, "standard", nine).gate_need, "tree100")
        self.assertEqual(calculate_rank(ch, 6, "standard", FULL).tier, "Challenger")

    def test_weekly_streak_gate_stays(self):
        lp = start("standard", "Master") + 10
        r = calculate_rank(lp, 5, "standard", FULL)
        self.assertEqual((r.tier, r.division), ("Diamond", "I"))
        self.assertTrue(r.is_master_ready)

    def test_no_proof_means_no_gate_check(self):
        lp = start("standard", "Challenger")
        self.assertEqual(calculate_rank(lp, 6, "standard", None).tier, "Challenger")

    def test_vitality_has_no_tree_gates(self):
        lp = start("vitality", "Platinum")
        self.assertEqual(calculate_rank(lp, 6, "vitality", NONE).tier, "Platinum")


class TestMasteryAndBonuses(unittest.TestCase):
    def test_mastery_goes_to_15(self):
        self.assertEqual(calculate_mastery(0), 0)
        self.assertEqual(calculate_mastery(200 * 60), 7)
        self.assertEqual(calculate_mastery(350 * 60 - 1), 7)
        self.assertEqual(calculate_mastery(350 * 60), 8)
        self.assertEqual(calculate_mastery(600 * 60), 9)
        self.assertEqual(calculate_mastery(9999 * 60), 14)
        self.assertEqual(calculate_mastery(10000 * 60), 15)
        self.assertEqual(calculate_mastery(50000 * 60), 15)

    def test_node_bonus_by_size(self):
        self.assertEqual([node_bonus(s) for s in ("small", "medium", "large")], [30, 90, 240])
        self.assertEqual(node_bonus(None), 90)
        self.assertEqual(node_bonus("odd"), 90)


class TestSeasonResetPerPreset(unittest.TestCase):
    def test_caps_follow_the_preset(self):
        for preset in ("light", "standard", "intense", "vitality"):
            final = start(preset, "Challenger") * 4
            r = calculate_season_reset(final, 8, preset=preset)
            self.assertEqual(r.new_season_lp, start(preset, "Emerald"), preset)
            y = calculate_season_reset(final, 8, is_yearly_reset=True, preset=preset)
            self.assertEqual(y.new_season_lp, start(preset, "Gold"), preset)

    def test_vitality_caps_match_todays_numbers(self):
        r = calculate_season_reset(100000, 8, preset="vitality")
        self.assertEqual(r.new_season_lp, 2840)
        y = calculate_season_reset(100000, 8, is_yearly_reset=True, preset="vitality")
        self.assertEqual(y.new_season_lp, 1320)


class LedgerHarness(unittest.TestCase):
    """Facts written straight into a small database, then run through the ledger."""

    def setUp(self):
        self.dir = tempfile.mkdtemp()
        self.conn = init_db(str(Path(self.dir) / "ledger.db"))
        self.created = "2026-09-02T16:00:00+00:00"
        self.n = 0
        self.champion("c1", goal=3)
        self.conn.execute("""INSERT INTO champions (id, name, role, weekly_goal, created_at, is_vitality)
                             VALUES ('vitality', 'Vitality', 'Health', 1, ?, 1)""", (self.created,))

    def tearDown(self):
        self.conn.close()
        shutil.rmtree(self.dir, ignore_errors=True)

    def champion(self, cid, goal=3, preset=None):
        self.conn.execute("INSERT INTO champions (id, name, role, weekly_goal, created_at) VALUES (?, ?, 'School', ?, ?)",
                          (cid, cid.upper(), goal, self.created))
        keys = [("weekly_goal", goal), ("mode", "ranked"), ("is_benched", 0), ("is_retired", 0)]
        if preset:
            keys.append(("rank_preset", preset))
            self.conn.execute("UPDATE champions SET rank_preset = ? WHERE id = ?", (preset, cid))
        for key, val in keys:
            self.conn.execute("INSERT INTO champion_history (champion_id, key, value, effective_at) VALUES (?, ?, ?, ?)",
                              (cid, key, str(val), self.created))

    def match(self, day, hour, outcome="progress", minutes=25, cid="c1", stretch=False, result=None):
        self.n += 1
        st = datetime(day.year, day.month, day.day, hour, 0, tzinfo=timezone.utc)
        self.conn.execute("""INSERT INTO matches (id, champion_id, start_time, end_time, duration_minutes, outcome,
                             created_at, stretch, stretch_goal, stretch_result) VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?)""",
                          (f"m{self.n:03d}", cid, st.isoformat(), (st + timedelta(minutes=minutes)).isoformat(),
                           minutes, outcome, st.isoformat(), 1 if stretch else 0,
                           "a goal" if stretch else None, result))
        return f"m{self.n:03d}"

    def node(self, day, size="medium", branch="A", cid="c1", order=0, done=True):
        """size=None: a node from before the revamp (the column default, Medium)."""
        self.n += 1
        at = datetime(day.year, day.month, day.day, 12, 0, tzinfo=timezone.utc).isoformat()
        cols, vals = "", ()
        if size is not None:
            cols, vals = ", size", (size,)
        self.conn.execute(f"""INSERT INTO tree_nodes (id, champion_id, branch_name, title, state, order_index,
                              created_at, done_at{cols}) VALUES (?, ?, ?, ?, ?, ?, ?, ?{", ?" if cols else ""})""",
                          (f"n{self.n:03d}", cid, branch, f"Node {self.n}", "done" if done else "ready", order,
                           self.created, at if done else None) + vals)
        return f"n{self.n:03d}"

    def ledger(self, today, rules=None):
        now = datetime(today.year, today.month, today.day, 23, 0)
        if rules is None:
            return compute_ledger(self.conn, today=today, now=now)
        with mock.patch("core.ledger.load_rules", return_value=rules):
            return compute_ledger(self.conn, today=today, now=now)

    @staticmethod
    def lp(res, mid):
        return next(u for u in res.match_updates if u[4] == mid)

    @staticmethod
    def rows(res, source, cid="c1"):
        return [r for r in res.rows if r[2] == source and r[1] == cid]

    @staticmethod
    def reward(res, ref):
        return sum(r[8] for r in res.rows if r[6] == ref and r[2] == "match")


class TestLedgerRevamp(LedgerHarness):
    def test_no_three_win_cap_for_rank_but_rewards_keep_it(self):
        mon = date(2026, 11, 9)
        ids = [self.match(mon, h) for h in (8, 9, 10, 11)]
        res = self.ledger(mon + timedelta(days=6))
        self.assertEqual([self.lp(res, i)[0] for i in ids], [35, 25, 25, 25])
        self.assertIsNone(self.lp(res, ids[3])[3])
        self.assertEqual([self.reward(res, i) for i in ids], [25, 20, 20, 0])

    def test_daily_cap_counts_minutes_up_to_four_hours(self):
        day = date(2026, 11, 10)
        a = self.match(day, 6, minutes=200)
        b = self.match(day, 10, minutes=60)
        c = self.match(day, 12, minutes=30)
        res = self.ledger(date(2026, 11, 15))
        self.assertEqual(self.lp(res, a)[0], 135 + 10)
        self.assertEqual(self.lp(res, b)[0], 40)
        self.assertEqual(self.lp(res, c)[0], 0)
        self.assertEqual(self.lp(res, c)[3], "focus_limit")

    def test_results_and_stretch(self):
        d = date(2026, 11, 11)
        s = self.match(d, 8, outcome="shipped", minutes=60)
        k = self.match(d, 10, outcome="stuck", minutes=60)
        hit = self.match(d, 12, minutes=40, stretch=True, result="hit")
        miss = self.match(d, 14, minutes=40, stretch=True, result="missed")
        res = self.ledger(date(2026, 11, 15))
        self.assertEqual(self.lp(res, s)[0], 105 + 10)
        self.assertEqual(self.lp(res, k)[0], 30)
        self.assertEqual(self.lp(res, hit)[0], 50)
        self.assertEqual(self.lp(res, miss)[0], 50)
        self.assertEqual(self.reward(res, s), 40)
        self.assertEqual(self.reward(res, k), 10)

    def test_bonuses_double_but_rewards_stay(self):
        mon = date(2026, 11, 9)
        for h in (8, 9, 10):
            self.match(mon, h)
        self.node(mon, "small", branch="A")
        self.node(mon, "large", branch="B")
        self.node(mon, None, branch="C")
        res = self.ledger(mon + timedelta(days=6))
        goal = self.rows(res, "weekly_goal")
        self.assertEqual([(r[3], r[8]) for r in goal], [(60, 30)])
        nodes = sorted((r[3], r[8]) for r in self.rows(res, "node"))
        self.assertEqual(nodes, [(30, 40), (90, 40), (240, 40)])

    def test_care_points_unchanged(self):
        self.conn.execute("INSERT INTO care_actions (id, action_type, created_at) VALUES ('k1', 'workout_or_run', ?)",
                          ("2026-11-10T09:00:00+00:00",))
        res = self.ledger(date(2026, 11, 15))
        care = [r for r in res.rows if r[2] == "care"]
        self.assertEqual([(r[3], r[8]) for r in care], [(20, 20)])


class TestDecayAndRested(LedgerHarness):
    def small_ladder(self):
        rules = copy.deepcopy(load_rules())
        for cfg in rules["rank"]["presets"].values():
            cfg.pop("start_lp", None)
        rules["rank"]["ladder_scale"] = 0.02   # Standard Diamond line = 12 * 17 * 60 * 0.02 = 245 LP
        return rules

    def test_idle_days_past_the_grace_decay_into_the_rested_pool(self):
        rules = self.small_ladder()
        floor = next(t for t in tier_table("standard", rules) if t["name"] == "Diamond")["start_lp"]
        d0 = date(2026, 10, 5)
        for i in range(3):
            self.match(d0, 6 + i, minutes=120)          # 105 + 10, 105, 105 = 325 LP
        res = self.ledger(d0 + timedelta(days=14), rules)  # 14 idle days: no decay yet
        self.assertEqual(self.rows(res, "decay"), [])
        res = self.ledger(d0 + timedelta(days=18), rules)  # idle days 15, 16, 17 -> 3 x 60, but floor
        decay = self.rows(res, "decay")
        before = sum(r[3] for r in res.rows if r[1] == "c1" and r[2] != "decay")
        self.assertGreater(before, floor)
        self.assertEqual(sum(r[3] for r in decay), -min(3 * 60, before - floor))
        self.assertEqual([r[4] for r in decay][0], (d0 + timedelta(days=15)).isoformat())
        self.assertTrue(all(r[8] == 0 for r in decay))
        lost = -sum(r[3] for r in decay)
        back = self.match(d0 + timedelta(days=18), 9, minutes=40)
        res = self.ledger(d0 + timedelta(days=19), rules)
        rested = self.rows(res, "rested")
        self.assertEqual([r[3] for r in rested], [min(lost, 50)])
        self.assertEqual([r[6] for r in rested], [back])
        self.assertTrue(all(r[8] == 0 for r in rested))

    def test_never_below_the_diamond_line(self):
        rules = self.small_ladder()
        floor = next(t for t in tier_table("standard", rules) if t["name"] == "Diamond")["start_lp"]
        d0 = date(2026, 10, 5)
        for i in range(3):
            self.match(d0, 6 + i, minutes=120)
        res = self.ledger(d0 + timedelta(days=60), rules)
        self.assertEqual(sum(r[3] for r in res.rows if r[1] == "c1" and r[5] == "2026-S3"), floor)

    def test_busy_days_do_not_count_as_idle(self):
        rules = self.small_ladder()
        d0 = date(2026, 10, 5)
        for i in range(3):
            self.match(d0, 6 + i, minutes=120)
        for i in range(1, 11):
            self.conn.execute("INSERT INTO busy_days (date, created_at) VALUES (?, ?)",
                              ((d0 + timedelta(days=i)).isoformat(), self.created))
        res = self.ledger(d0 + timedelta(days=18), rules)  # 17 days, 10 busy: only 7 idle
        self.assertEqual(self.rows(res, "decay"), [])

    def test_below_diamond_never_decays(self):
        d0 = date(2026, 10, 5)
        self.match(d0, 8, minutes=60)
        res = self.ledger(d0 + timedelta(days=50))
        self.assertEqual(self.rows(res, "decay"), [])


class TestPresetInTheLedger(LedgerHarness):
    def test_light_preset_reset_cap(self):
        self.champion("c2", preset="light")
        rules = copy.deepcopy(load_rules())
        for cfg in rules["rank"]["presets"].values():
            cfg.pop("start_lp", None)
        rules["rank"]["ladder_scale"] = 0.02
        for i in range(8):
            wk = date(2026, 11, 2) + timedelta(days=7 * i)
            for h in (6, 8, 10):
                self.match(wk, h, minutes=90, cid="c2")
        res = self.ledger(date(2027, 1, 3), rules)
        carry = [r for r in res.rows if r[1] == "c2" and r[2] == "season_carry"]
        emerald = next(t for t in tier_table("light", rules) if t["name"] == "Emerald")["start_lp"]
        gold = next(t for t in tier_table("light", rules) if t["name"] == "Gold")["start_lp"]
        self.assertEqual(len(carry), 1)
        self.assertLessEqual(carry[0][3], min(emerald, gold))


class TestSchemaUpgradeKeepsRecaps(unittest.TestCase):
    """A schema version change rebuilds the cache, but the frozen recaps are not in the log."""

    def test_old_version_keeps_snapshots_and_meta(self):
        tmp = tempfile.mkdtemp()
        try:
            db = str(Path(tmp) / "arena.db")
            conn = init_db(db)
            conn.execute("UPDATE meta SET value='5' WHERE key='schema_version'")
            conn.execute("INSERT INTO meta (key, value) VALUES ('ledger_day', '2026-11-01')")
            conn.execute("INSERT INTO meta (key, value) VALUES ('kept_key', 'x')")
            conn.execute("INSERT INTO season_snapshots VALUES ('s1', 1, 2026, 'Ember', '{}', '2026-09-01T00:00:00Z')")
            conn.execute("INSERT INTO year_snapshots VALUES ('y1', 2025, '{}', '2026-01-01T00:00:00Z')")
            conn.execute("INSERT INTO champions (id, name, role, created_at) VALUES ('c1', 'A', 'Work', '2026-01-01T00:00:00Z')")
            conn.commit()
            conn.close()
            conn = init_db(db)
            meta = dict(conn.execute("SELECT key, value FROM meta").fetchall())
            self.assertEqual(meta["schema_version"], SCHEMA_VERSION)
            self.assertEqual(meta.get("kept_key"), "x")
            self.assertNotIn("ledger_day", meta)
            self.assertEqual(conn.execute("SELECT COUNT(*) FROM season_snapshots").fetchone()[0], 1)
            self.assertEqual(conn.execute("SELECT COUNT(*) FROM year_snapshots").fetchone()[0], 1)
            self.assertEqual(conn.execute("SELECT COUNT(*) FROM champions").fetchone()[0], 0)
            cols = [r[1] for r in conn.execute("PRAGMA table_info(lp_ledger)")]
            self.assertIn("reward_points", cols)
            conn.close()
            # Same version again: nothing is dropped.
            conn = init_db(db)
            self.assertEqual(conn.execute("SELECT COUNT(*) FROM season_snapshots").fetchone()[0], 1)
            conn.close()
        finally:
            shutil.rmtree(tmp, ignore_errors=True)

    def test_a_pre_revamp_cache_leaves_a_one_time_note(self):
        from core.database import rank_recalibration
        tmp = tempfile.mkdtemp()
        try:
            db = str(Path(tmp) / "arena.db")
            conn = init_db(db)
            conn.execute("UPDATE meta SET value='5' WHERE key='schema_version'")
            for cid, name, vit in (("c1", "Deep Learning", 0), ("c2", "Piano", 0), ("cv", "Vitality", 1)):
                conn.execute("INSERT INTO champions (id, name, role, created_at, is_vitality) VALUES (?, ?, 'Work', ?, ?)",
                             (cid, name, f"2026-01-0{len(cid)}T00:00:00Z", vit))
            rows = [("l1", "c1", 1400, "2026-S3"), ("l2", "c1", 100, "2026-S2"), ("l3", "c2", 300, "2026-S3")]
            for lid, cid, pts, skey in rows:
                conn.execute("INSERT INTO lp_ledger (id, champion_id, source, points, local_day, season_key) "
                             "VALUES (?, ?, 'match', ?, '2026-10-01', ?)", (lid, cid, pts, skey))
            conn.commit()
            conn.close()
            conn = init_db(db)
            note = rank_recalibration(conn)
            conn.close()
            self.assertEqual(note["season_key"], "2026-S3")
            got = {c["id"]: (c["lp"], c["rank"]) for c in note["champions"]}
            old = {t["name"]: t["start_lp"] for t in load_rules()["tiers"]}
            self.assertEqual(got["c1"][0], 1400)
            self.assertTrue(got["c1"][1].startswith("Gold"), got)   # 1320 <= 1400 < 1980 on the old table
            self.assertLess(old["Gold"], 1400)
            self.assertTrue(got["c2"][1].startswith("Bronze"), got)
            self.assertNotIn("cv", got)
            # A database made after the revamp has no note.
            conn = init_db(db)
            self.assertIsNotNone(rank_recalibration(conn))
            conn.execute("DELETE FROM meta WHERE key='rank_recalibration'")
            conn.commit()
            self.assertIsNone(rank_recalibration(conn))
            conn.close()
        finally:
            shutil.rmtree(tmp, ignore_errors=True)



import test_api_flow  # noqa: E402  (a real server on a free port, in the sandbox)


class TestDemoCase(unittest.TestCase):
    """The demo log keeps the app's own rules: one node In Progress across Champions, and one per
    branch for a Champion with several branches at once (Reading)."""

    def test_one_node_in_progress_at_most(self):
        from core.queries import get_current_app_state
        case = Path(__file__).parent.parent / "contract" / "cases" / "demo-three-months"
        tmp = tempfile.mkdtemp()
        try:
            shutil.copytree(case / "events", Path(tmp) / "events")
            st = get_current_app_state(events_dir=str(Path(tmp) / "events"), db_path=str(Path(tmp) / "a.db"))
        finally:
            shutil.rmtree(tmp, ignore_errors=True)
        busy = [(c["name"], n["title"]) for c in st["champions"] if not c["parallel_branches"]
                for n in c["tree_nodes"] if n["state"] == "in_progress"]
        self.assertLessEqual(len(busy), 1, busy)
        for c in st["champions"]:
            if c["parallel_branches"]:     # one per branch
                branches = [n["branch_name"] for n in c["tree_nodes"] if n["state"] == "in_progress"]
                self.assertEqual(len(branches), len(set(branches)), (c["name"], branches))
        reading = next(c for c in st["champions"] if c["id"] == "c_read")
        self.assertTrue(reading["parallel_branches"])
        self.assertEqual(sum(n["state"] == "in_progress" for n in reading["tree_nodes"]), 2)


class TestRankCommandsOverHttp(test_api_flow.TestApiFlow):
    """Presets, node sizes and the stretch goal through the HTTP commands (Swift has the same)."""

    test_full_click_path = None  # runs once, in test_api_flow

    def champ(self, preset=None):
        body = {"name": "Revamp", "role": "School"}
        if preset is not None:
            body["rank_preset"] = preset
        return self.post("/api/champions", body)["champion"]["id"]

    def champ_state(self, cid):
        return next(c for c in self.get("/api/state")["champions"] if c["id"] == cid)

    def test_presets_are_kept_and_cleaned(self):
        a = self.champ("intense")
        self.assertEqual(self.champ_state(a)["rank_preset"], "intense")
        self.post("/api/champions/update", {"id": a, "rank_preset": " Light "})
        self.assertEqual(self.champ_state(a)["rank_preset"], "light")
        self.post("/api/champions/update", {"id": a, "rank_preset": "huge"})
        self.assertEqual(self.champ_state(a)["rank_preset"], "standard")
        self.assertEqual(self.champ_state(self.champ())["rank_preset"], "standard")
        self.assertEqual(self.champ_state(a)["rested_lp"], 0)

    def test_node_size_sets_the_bonus(self):
        cid = self.champ()
        big = self.post("/api/nodes/create", {"champion_id": cid, "branch_name": "Core", "title": "Big one",
                                              "size": "LARGE"})["node_id"]
        small = self.post("/api/nodes/create", {"champion_id": cid, "branch_name": "Side", "title": "Small one"})["node_id"]
        self.post("/api/nodes/edit", {"id": small, "size": "small"})
        nodes = {x["id"]: x for x in self.champ_state(cid)["tree_nodes"]}
        self.assertEqual(nodes[big]["size"], "large")
        self.assertEqual(nodes[small]["size"], "small")
        self.assertEqual(self.post("/api/nodes/update", {"id": big, "state": "done"})["lp_awarded"], 240)
        self.assertEqual(self.post("/api/nodes/update", {"id": small, "state": "done"})["lp_awarded"], 30)

    def test_several_branches_at_once(self):
        """A Champion with parallel_branches: one node In Progress per branch, outside the global limit."""
        books = self.post("/api/champions", {"name": "Books", "parallel_branches": True})["champion"]["id"]
        work = self.post("/api/champions", {"name": "Work"})["champion"]["id"]
        self.assertTrue(self.champ_state(books)["parallel_branches"])
        self.assertFalse(self.champ_state(work)["parallel_branches"])
        node = lambda cid, branch, title: self.post("/api/nodes/create", {"champion_id": cid, "branch_name": branch,
                                                                         "title": title})["node_id"]
        a1, a2, b1 = node(books, "AI", "Book A1"), node(books, "AI", "Book A2"), node(books, "Product", "Book B1")
        w1, w2 = node(work, "Ops", "Task W1"), node(work, "People", "Task W2")
        start = lambda nid, ok=True: self.post("/api/nodes/update", {"id": nid, "state": "in_progress"}, expect_ok=ok)
        start(a1)
        start(b1)                                       # another branch of the same Champion: fine
        start(w1)                                       # Books never blocks the other Champions
        self.assertEqual(start(w2, ok=False)["code"], "wip_limit")
        self.post("/api/nodes/update", {"id": a1, "state": "done"})   # A2 unlocks
        start(a2)
        self.post("/api/nodes/update", {"id": a2, "state": "ready"})
        # Turn the option off: Books' node now counts, and only one node may be In Progress.
        self.post("/api/champions/update", {"id": books, "parallel_branches": False})
        self.post("/api/nodes/update", {"id": w1, "state": "ready"})
        self.assertEqual(start(w2, ok=False)["code"], "wip_limit")    # B1 (Books) blocks now
        # A retired Champion's node never blocks.
        self.post("/api/champions/update", {"id": books, "is_retired": True})
        start(w2)

    def test_same_branch_waits(self):
        books = self.post("/api/champions", {"name": "Books", "parallel_branches": "yes"})["champion"]["id"]
        n1 = self.post("/api/nodes/create", {"champion_id": books, "branch_name": "AI", "title": "One"})["node_id"]
        self.post("/api/nodes/create", {"champion_id": books, "branch_name": "AI", "title": "Two"})
        conn = init_db()
        n2 = conn.execute("SELECT id FROM tree_nodes WHERE title = 'Two'").fetchone()["id"]
        conn.close()
        self.post("/api/nodes/update", {"id": n1, "state": "in_progress"})
        # Two is locked in the app; force it ready to test the branch rule itself.
        append_event(create_event("tree_node_updated", {"id": n2, "champion_id": books, "state": "ready"}))
        res = self.post("/api/nodes/update", {"id": n2, "state": "in_progress"}, expect_ok=False)
        self.assertEqual(res["code"], "wip_branch")

    def test_stretch_goal_is_needed_and_counts(self):
        cid = self.champ()
        bad = self.post("/api/matches/start", {"champion_id": cid, "stretch": True, "stretch_goal": "  "}, expect_ok=False)
        self.assertEqual(bad.get("code"), "stretch_goal_required")
        self.assertIsNone(self.get("/api/state")["active_match"])
        self.post("/api/matches/start", {"champion_id": cid, "stretch": True, "stretch_goal": "Derive  the GRU"})
        active = self.get("/api/state")["active_match"]
        self.assertTrue(active["stretch"])
        self.assertEqual(active["stretch_goal"], "Derive the GRU")
        self.post("/api/matches/cancel")
        # A stretch match that started 30 minutes ago (25 planned): 25 min x 1.25 = 31 LP base.
        start = (now_utc() - timedelta(minutes=30)).isoformat()
        append_event(create_event("match_started", {"id": "m_stretch", "champion_id": cid, "start_time": start,
                                                     "planned_duration_minutes": 25, "stretch": True,
                                                     "stretch_goal": "Derive the GRU"}))
        res = self.post("/api/matches/finish", {"outcome": "progress", "stretch_result": "hit"})
        self.assertTrue(res["victory"]["is_win"])
        conn = init_db()
        row = conn.execute("SELECT stretch, stretch_goal, stretch_result, lp_breakdown FROM matches WHERE id = 'm_stretch'").fetchone()
        conn.close()
        self.assertEqual((row["stretch"], row["stretch_goal"], row["stretch_result"]), (1, "Derive the GRU", "hit"))
        breakdown = json.loads(row["lp_breakdown"])
        self.assertEqual(breakdown["base"], 31)
        self.assertEqual(breakdown["stretch"], "hit")


if __name__ == "__main__":
    unittest.main()
