"""
Rewards (Revision 5, chunk E1): Embers and the Wishlist.

Embers come from every LP and CP point you earn (season carry-over does not
count again). LP itself is never spent. Embers bank forever. You claim a
wish when you buy the real thing; claiming spends its price.
"""
import _sandbox  # noqa: F401

import shutil
import sys
import tempfile
import unittest
from pathlib import Path

sys.path.insert(0, str(Path(__file__).parent.parent))

from core.database import init_db
from core.scoring import load_rules
from core.shop import ShopError, clean_wish, embers, wishlist


def _db():
    tmp = tempfile.mkdtemp(prefix="ha-shop-")
    conn = init_db(str(Path(tmp) / "t.db"))
    return tmp, conn


def _ledger(conn, rows):
    for i, (source, pts) in enumerate(rows):
        conn.execute("INSERT INTO lp_ledger (id, champion_id, source, points, local_day, season_key) "
                     "VALUES (?, 'c1', ?, ?, '2026-11-20', '2026-S3')", (f"L{i}", source, pts))


def _wish(conn, wid, name, price, claimed=False, removed=False):
    conn.execute("INSERT INTO wishes (id, name, price, note, created_at, claimed_at, claimed_price, removed) "
                 "VALUES (?, ?, ?, '', '2026-11-20T00:00:00Z', ?, ?, ?)",
                 (wid, name, price, "2026-11-21T00:00:00Z" if claimed else None, price if claimed else None,
                  1 if removed else 0))


class TestEmbers(unittest.TestCase):
    def setUp(self):
        self.tmp, self.conn = _db()

    def tearDown(self):
        self.conn.close()
        shutil.rmtree(self.tmp, ignore_errors=True)

    def test_earned_from_every_point_but_not_carry_over(self):
        _ledger(self.conn, [("match", 30), ("weekly_goal", 20), ("care", 10), ("season_carry", 400), ("node", 15)])
        e = embers(self.conn)
        self.assertEqual((e["earned"], e["spent"], e["balance"]), (75, 0, 75))

    def test_claims_spend_and_bank_the_rest(self):
        _ledger(self.conn, [("match", 100)])
        _wish(self.conn, "w1", "Coffee", 30, claimed=True)
        _wish(self.conn, "w2", "Skis", 500)
        e = embers(self.conn)
        self.assertEqual((e["earned"], e["spent"], e["balance"]), (100, 30, 70))

    def test_removed_claimed_wish_still_counts_as_spent(self):
        _ledger(self.conn, [("match", 100)])
        _wish(self.conn, "w1", "Coffee", 30, claimed=True, removed=True)
        self.assertEqual(embers(self.conn)["balance"], 70)

    def test_embers_per_hour_from_match_time(self):
        _ledger(self.conn, [("match", 120)])
        self.conn.execute("INSERT INTO matches (id, champion_id, start_time, end_time, duration_minutes, outcome, device, created_at) "
                          "VALUES ('m1', 'c1', 'a', 'b', 120, 'progress', 'mac', 'x')")
        self.assertEqual(embers(self.conn)["per_hour"], 60)


class TestWishlist(unittest.TestCase):
    def setUp(self):
        self.tmp, self.conn = _db()
        _ledger(self.conn, [("match", 100)])
        self.conn.execute("INSERT INTO matches (id, champion_id, start_time, end_time, duration_minutes, outcome, device, created_at) "
                          "VALUES ('m1', 'c1', 'a', 'b', 100, 'progress', 'mac', 'x')")

    def tearDown(self):
        self.conn.close()
        shutil.rmtree(self.tmp, ignore_errors=True)

    def test_open_and_claimed_lists(self):
        _wish(self.conn, "w1", "Coffee", 30)
        _wish(self.conn, "w2", "Skis", 500)
        _wish(self.conn, "w3", "Book", 20, claimed=True)
        _wish(self.conn, "w4", "Old idea", 10, removed=True)
        w = wishlist(self.conn)
        self.assertEqual([x["id"] for x in w["wishes"]], ["w1", "w2"])      # cheapest first
        self.assertEqual([x["id"] for x in w["claimed"]], ["w3"])
        self.assertEqual(w["claimed"][0]["claimed_day"], "2026-11-20")   # 00:00 UTC is still the day before (04:00 rule)
        coffee, skis = w["wishes"]
        self.assertTrue(coffee["can_claim"])
        self.assertEqual(coffee["progress_pct"], 100)
        self.assertFalse(skis["can_claim"])
        self.assertEqual(skis["progress_pct"], 16)          # 80 of 500
        self.assertEqual(skis["missing"], 420)
        self.assertEqual(skis["hours"], 8.3)                # 100 Embers in 100 minutes: 60 an hour
        self.assertEqual(w["embers"]["balance"], 80)


class TestCleanWish(unittest.TestCase):
    def test_clean_input(self):
        w = clean_wish({"name": "  New running shoes  ", "price": "180", "note": "x" * 999})
        self.assertEqual(w["name"], "New running shoes")
        self.assertEqual(w["price"], 180)
        self.assertEqual(len(w["note"]), load_rules()["shop"]["note_max"])

    def test_bad_input_says_what_to_fix(self):
        with self.assertRaises(ShopError) as e:
            clean_wish({"name": "", "price": 10})
        self.assertEqual(e.exception.code, "wish_name")
        for bad in (0, -5, "abc", load_rules()["shop"]["price_max"] + 1):
            with self.assertRaises(ShopError) as e:
                clean_wish({"name": "Thing", "price": bad})
            self.assertEqual(e.exception.code, "wish_price")


if __name__ == "__main__":
    unittest.main()
