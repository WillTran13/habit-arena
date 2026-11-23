"""
Unit and Integration Tests for Stage 10: iCloud Sync Engine (Section 4n).
Tests multi-device event logging (mac.jsonl and iphone.jsonl),
offline reconciliation, summary.json generation and export,
and conflict-free database rebuilds.
"""
import _sandbox  # noqa: F401  (temporary data folder and fixed time zone)

import unittest
import tempfile
import shutil
import json
from pathlib import Path
from datetime import datetime, timezone, timedelta

from core.clock import now_utc
from core.events import create_event, append_event, rebuild_database
from core.database import init_db
from core.sync import (
    push_own_log,
    generate_summary_json,
    export_summary_json,
    sync_device_events,
    get_sync_status,
)


class TestSyncEngine(unittest.TestCase):
    def setUp(self):
        self.test_dir = tempfile.mkdtemp()
        self.events_dir = str(Path(self.test_dir) / "events")
        self.db_path = str(Path(self.test_dir) / "test_arena.db")
        self.icloud_dir = str(Path(self.test_dir) / "iCloud_HabitArena")

        Path(self.events_dir).mkdir(parents=True, exist_ok=True)
        Path(self.icloud_dir).mkdir(parents=True, exist_ok=True)

        # Initialize base champion
        conn = init_db(self.db_path)
        conn.close()

        ev_champ = create_event("champion_created", {
            "id": "c_deep_learning",
            "name": "Deep Learning",
            "role": "Engineer",
            "mode": "ranked",
            "weekly_goal": 4,
            "default_duration": 25,
            "banked_section": "data",
            "color": "#4A90E2",
            "icon": "brain"
        }, device="mac")
        append_event(ev_champ, device="mac", events_dir=self.events_dir)
        rebuild_database(events_dir=self.events_dir, db_path=self.db_path)

    def tearDown(self):
        shutil.rmtree(self.test_dir, ignore_errors=True)

    def test_a_late_older_event_gives_the_same_numbers_as_a_fresh_replay(self):
        """
        November 23, 2026 (two-device simulation): the phone finishes a match the Mac started,
        and the Mac finishes it too before the phone's event comes in through iCloud. The Mac's
        numbers must not depend on when the phone's older event arrived: the late event means a
        replay in time order, so they match a fresh rebuild of the same files.
        """
        t0 = datetime(2026, 11, 23, 17, 0, tzinfo=timezone.utc)
        def at(minutes):
            return (t0 + timedelta(minutes=minutes)).isoformat()
        append_event(create_event("match_started", {"id": "m_both", "champion_id": "c_deep_learning",
                                                    "start_time": at(0), "planned_minutes": 25},
                                  device="mac", timestamp=at(0)), device="mac", events_dir=self.events_dir)
        append_event(create_event("match_finished", {"id": "m_both", "champion_id": "c_deep_learning",
                                                     "start_time": at(0), "end_time": at(25), "duration_minutes": 25,
                                                     "planned_minutes": 25, "outcome": "progress"},
                                  device="mac", timestamp=at(25)), device="mac", events_dir=self.events_dir)
        rebuild_database(events_dir=self.events_dir, db_path=self.db_path)
        # The phone's finish, 5 minutes earlier, arrives after.
        append_event(create_event("match_finished", {"id": "m_both", "champion_id": "c_deep_learning",
                                                     "start_time": at(0), "end_time": at(20), "duration_minutes": 20,
                                                     "planned_minutes": 25, "outcome": "shipped"},
                                  device="iphone", timestamp=at(20)), device="iphone", events_dir=self.events_dir)
        rebuild_database(events_dir=self.events_dir, db_path=self.db_path)
        fresh_db = str(Path(self.test_dir) / "fresh.db")
        conn = init_db(fresh_db)
        conn.close()
        rebuild_database(events_dir=self.events_dir, db_path=fresh_db)

        def numbers(path):
            c = init_db(path)
            try:
                m = c.execute("SELECT outcome, duration_minutes, lp_earned FROM matches WHERE id = 'm_both'").fetchone()
                lp = c.execute("SELECT COALESCE(SUM(points), 0) AS p FROM lp_ledger").fetchone()["p"]
                return (m["outcome"], m["duration_minutes"], m["lp_earned"], lp)
            finally:
                c.close()
        self.assertEqual(numbers(self.db_path), numbers(fresh_db))
        self.assertEqual(numbers(self.db_path)[0], "progress", "the finish logged last counts, as in a fresh rebuild")

    def test_any_arrival_order_gives_the_fresh_numbers(self):
        """
        November 23, 2026: two devices' events (quests, Vitality, matches, a match finished on
        both) arrive in a random order, with rebuilds in between. However they arrive, the numbers
        are those of a fresh rebuild of the same files.
        """
        import random
        t0 = datetime(2026, 11, 16, 17, 0, tzinfo=timezone.utc)
        for seed in range(6):
            rng = random.Random(seed)
            events = []
            for k in range(60):
                at = (t0 + timedelta(minutes=37 * k + rng.randint(0, 30))).isoformat()
                dev = rng.choice(["mac", "iphone"])
                kind = rng.choice(["task", "done", "care", "match", "match"])
                if kind == "task":
                    data = {"id": f"t{k}", "champion_id": "c_deep_learning", "title": f"Quest {k}", "size": "small"}
                    events.append((dev, create_event("task_created", data, device=dev, timestamp=at)))
                elif kind == "done" and k > 3:
                    tid = f"t{rng.randint(0, k - 1)}"
                    events.append((dev, create_event("task_completed", {"id": tid}, device=dev, timestamp=at)))
                elif kind == "care":
                    data = {"id": f"care{k}", "action_type": rng.choice(["workout_or_run", "sleep_in_window", "meal_outside_people"])}
                    events.append((dev, create_event("care_action_logged", data, device=dev, timestamp=at)))
                else:
                    mid = f"m{rng.randint(0, 20)}"   # the same match can be finished on both devices
                    minutes = rng.choice([12, 25, 50])
                    start = (t0 + timedelta(minutes=37 * k - minutes)).isoformat()
                    data = {"id": mid, "champion_id": "c_deep_learning", "start_time": start, "end_time": at,
                            "duration_minutes": minutes, "planned_minutes": 50,
                            "outcome": rng.choice(["shipped", "progress", "stuck"])}
                    events.append((dev, create_event("match_finished", data, device=dev, timestamp=at)))
            case = Path(self.test_dir) / f"order{seed}"
            ev_dir = case / "events"
            ev_dir.mkdir(parents=True)
            shutil.copy(Path(self.events_dir) / "mac.jsonl", ev_dir / "mac.jsonl")   # the Champion
            db = str(case / "inc.db")
            init_db(db).close()
            rng.shuffle(events)   # the order they arrive in
            for i, (dev, ev) in enumerate(events):
                append_event(ev, device=dev, events_dir=str(ev_dir))
                if rng.random() < 0.3 or i == len(events) - 1:
                    rebuild_database(events_dir=str(ev_dir), db_path=db)
            fresh = str(case / "fresh.db")
            init_db(fresh).close()
            rebuild_database(events_dir=str(ev_dir), db_path=fresh)

            def numbers(path):
                c = init_db(path)
                try:
                    return (
                        [tuple(r) for r in c.execute("SELECT id, outcome, duration_minutes, lp_earned, is_win FROM matches ORDER BY id")],
                        [tuple(r) for r in c.execute("SELECT id, is_done FROM tasks ORDER BY id")],
                        [tuple(r) for r in c.execute("SELECT id, cp_earned FROM care_actions ORDER BY id")],
                        c.execute("SELECT COALESCE(SUM(points), 0) FROM lp_ledger").fetchone()[0],
                        [tuple(r) for r in c.execute("SELECT champion_id, week_start, wins, goal_met FROM weeks ORDER BY champion_id, week_start")],
                    )
                finally:
                    c.close()
            self.assertEqual(numbers(db), numbers(fresh), f"seed {seed}")

    def test_the_macs_file_goes_to_icloud_when_it_changes(self):
        """
        November 23, 2026: the iPhone reads the Mac's file from iCloud, so a log on the Mac goes
        there at the next request, not only when the phone's own file changes.
        """
        cloud = Path(self.icloud_dir) / "events"
        cloud.mkdir(parents=True, exist_ok=True)
        self.assertTrue(push_own_log(cloud, self.events_dir), "the first time, the file is copied")
        self.assertFalse(push_own_log(cloud, self.events_dir), "nothing changed: nothing to send")
        import os, time
        append_event(create_event("care_action_logged", {"id": "c_mac_9", "action_type": "workout_or_run"}, device="mac"),
                     device="mac", events_dir=self.events_dir)
        later = time.time() + 5
        os.utime(Path(self.events_dir) / "mac.jsonl", (later, later))
        self.assertTrue(push_own_log(cloud, self.events_dir), "a new log on the Mac goes to iCloud")
        self.assertEqual((cloud / "mac.jsonl").read_bytes(), (Path(self.events_dir) / "mac.jsonl").read_bytes())

    def test_a_log_written_during_a_push_still_reaches_icloud(self):
        """
        November 23, 2026: a log written while the Mac's file was being copied to iCloud got the
        copy's time but not its line, so the iPhone missed it until the next log. Appends and pushes
        of that file now take turns.
        """
        import threading
        import core.sync as sync
        cloud = Path(self.icloud_dir) / "events"
        cloud.mkdir(parents=True, exist_ok=True)
        started, go_on = threading.Event(), threading.Event()
        real_copy = sync.shutil.copy2

        def slow_copy(src, dst, *a, **k):
            shutil.copyfile(src, dst)          # the bytes as they are now
            started.set()
            go_on.wait(2)                      # a log comes in now, if it can
            shutil.copystat(src, dst)          # then the file's time, as copy2 does
        sync.shutil.copy2 = slow_copy
        try:
            push = threading.Thread(target=push_own_log, args=(cloud, self.events_dir))
            push.start()
            self.assertTrue(started.wait(2))
            log = threading.Thread(target=lambda: append_event(
                create_event("care_action_logged", {"id": "c_mid_push", "action_type": "workout_or_run"}, device="mac"),
                device="mac", events_dir=self.events_dir))
            log.start()
            log.join(0.3)
            go_on.set()
            push.join(5)
            log.join(5)
        finally:
            sync.shutil.copy2 = real_copy
        push_own_log(cloud, self.events_dir)
        self.assertEqual((cloud / "mac.jsonl").read_bytes(), (Path(self.events_dir) / "mac.jsonl").read_bytes())

    def test_a_copy_that_fails_half_way_leaves_no_half_file(self):
        """
        November 23, 2026: shutil.copy2 wrote straight into the target. A copy that failed
        half-way (a full disk) left half of mac.jsonl in iCloud, newer than the Mac's file, so it
        was not sent again until the next log. The bytes now go to a temporary file beside the
        target first, which then takes its place (as Swift's atomic write).
        """
        import core.sync as sync
        cloud = Path(self.icloud_dir) / "events"
        cloud.mkdir(parents=True, exist_ok=True)
        real_copy = sync.shutil.copy2

        def half_copy(src, dst, *a, **k):
            Path(dst).write_bytes(Path(src).read_bytes()[:10])
            raise OSError("the disk is full")
        sync.shutil.copy2 = half_copy
        try:
            with self.assertRaises(OSError):
                push_own_log(cloud, self.events_dir)
        finally:
            sync.shutil.copy2 = real_copy
        self.assertFalse((cloud / "mac.jsonl").exists(), "no half file left behind")
        self.assertEqual([p.name for p in cloud.iterdir()], [], "no temporary file either")
        self.assertTrue(push_own_log(cloud, self.events_dir), "the next request sends it")
        self.assertEqual((cloud / "mac.jsonl").read_bytes(), (Path(self.events_dir) / "mac.jsonl").read_bytes())

    def test_a_failed_pull_is_tried_again(self):
        """
        November 23, 2026: pull_if_changed remembered the phone file's size and time before the
        pull, so one failed copy (a file iCloud was still writing) left the phone's logs out
        until the phone wrote again. Now only a pull that worked is remembered.
        """
        import os
        import core.sync as sync
        from core import paths
        old_home = os.environ.get("HABIT_ARENA_HOME")
        home = tempfile.mkdtemp(prefix="pull-")
        os.environ["HABIT_ARENA_HOME"] = home
        real_copy = sync.shutil.copy2
        try:
            sync._last_remote_signature = None
            cloud = paths.cloud_dir() / "events"
            cloud.mkdir(parents=True, exist_ok=True)
            phone = create_event("care_action_logged", {"id": "c_phone_1", "action_type": "workout_or_run"}, device="iphone")
            (cloud / "iphone.jsonl").write_text(json.dumps(phone) + "\n", encoding="utf-8")

            def copy_fails_for_the_phone(src, dst, *a, **k):
                if Path(src).name == "iphone.jsonl":
                    raise OSError("iCloud is still writing this file")
                return real_copy(src, dst, *a, **k)
            sync.shutil.copy2 = copy_fails_for_the_phone
            self.assertIsNone(sync.pull_if_changed(), "the first pull fails")
            sync.shutil.copy2 = real_copy
            self.assertIsNotNone(sync.pull_if_changed(), "the same file is pulled again")
            conn = init_db()
            try:
                self.assertIsNotNone(conn.execute("SELECT id FROM care_actions WHERE id = 'c_phone_1'").fetchone())
            finally:
                conn.close()
        finally:
            sync.shutil.copy2 = real_copy
            sync._last_remote_signature = None
            os.environ["HABIT_ARENA_HOME"] = old_home or ""
            shutil.rmtree(home, ignore_errors=True)

    def test_multi_device_offline_logging_and_merging(self):
        """
        Section 4n: Test events created on two devices while offline,
        then merged. No event must count twice, and state must be identical.
        """
        now = now_utc()
        m_start = (now - timedelta(minutes=25)).isoformat()
        m_end = now.isoformat()

        # 1. Mac logs match 1
        ev_mac = create_event("match_finished", {
            "id": "m_mac_001",
            "champion_id": "c_deep_learning",
            "start_time": m_start,
            "end_time": m_end,
            "duration_minutes": 25,
            "outcome": "shipped",
            "lp_earned": 35,
            "is_win": True,
            "note": "Mac focus match"
        }, device="mac")
        append_event(ev_mac, device="mac", events_dir=self.events_dir)

        # 2. iPhone logs match 2 and care action into iphone.jsonl
        ev_phone_match = create_event("match_finished", {
            "id": "m_phone_002",
            "champion_id": "c_deep_learning",
            "start_time": m_start,
            "end_time": m_end,
            "duration_minutes": 25,
            "outcome": "progress",
            "lp_earned": 20,
            "is_win": True,
            "note": "iPhone walking match"
        }, device="iphone")
        append_event(ev_phone_match, device="iphone", events_dir=self.events_dir)

        ev_phone_care = create_event("care_action_logged", {
            "id": "c_phone_001",
            "action_type": "sunlight",
            "cp_earned": 5
        }, device="iphone")
        append_event(ev_phone_care, device="iphone", events_dir=self.events_dir)

        # 3. Rebuild database from all event files
        new_count = rebuild_database(events_dir=self.events_dir, db_path=self.db_path)
        self.assertEqual(new_count, 3, "Should process exactly 3 new events from mac and iphone")

        # 4. Verify idempotent rebuild (re-running processes 0 new events)
        idempotent_count = rebuild_database(events_dir=self.events_dir, db_path=self.db_path)
        self.assertEqual(idempotent_count, 0, "No duplicate events should be processed")

    def test_summary_json_payload_structure(self):
        """
        Section 4n Phase B: Verify summary.json includes season, streak, balance,
        main quest, and champions list for iPhone read-only display.
        """
        # Add a main quest
        ev_task = create_event("task_created", {
            "id": "t_sync_001",
            "champion_id": "c_deep_learning",
            "title": "Build neural net attention layer",
            "size": 3,
            "priority": "high",
            "is_main_quest": True,
            "physical_action": "Open attention.py and write forward pass"
        }, device="mac")
        append_event(ev_task, device="mac", events_dir=self.events_dir)
        rebuild_database(events_dir=self.events_dir, db_path=self.db_path)

        summary = generate_summary_json(db_path=self.db_path)

        # Validate required Section 4n fields
        self.assertIn("app_version", summary)
        self.assertIn("generated_at", summary)
        self.assertIn("season", summary)
        self.assertIn("daily_streak", summary)
        self.assertIn("balance", summary)
        self.assertIn("main_quest", summary)
        self.assertIn("champions", summary)

        # Validate season
        self.assertIn("number", summary["season"])
        self.assertIn("theme", summary["season"])

        # Validate main quest details
        mq = summary["main_quest"]
        self.assertIsNotNone(mq)
        self.assertEqual(mq["title"], "Build neural net attention layer")
        self.assertEqual(mq["physical_action"], "Open attention.py and write forward pass")
        self.assertEqual(mq["champion_name"], "Deep Learning")

        # Validate champion details
        self.assertGreaterEqual(len(summary["champions"]), 1)
        dl = next(c for c in summary["champions"] if c["id"] == "c_deep_learning")
        self.assertEqual(dl["name"], "Deep Learning")
        self.assertIn("rank", dl)
        self.assertIn("tier", dl["rank"])
        self.assertIn("marks", dl["rank"])
        self.assertIn("weekly_streak", dl)

    def test_export_summary_json_to_file(self):
        """
        Verify that export_summary_json writes a valid JSON file to destination.
        """
        export_res = export_summary_json(
            db_path=self.db_path,
            target_dir=self.icloud_dir,
            local_fallback_dir=self.events_dir
        )
        self.assertTrue(export_res["success"])
        self.assertTrue(Path(export_res["icloud_path"]).exists())
        self.assertTrue(Path(export_res["local_path"]).exists())

        # Check content in iCloud file
        with open(export_res["icloud_path"], "r", encoding="utf-8") as f:
            data = json.load(f)
            self.assertIn("season", data)
            self.assertIn("champions", data)

    def test_sync_device_events_bidirectional(self):
        """
        Simulate remote iCloud directory having an iphone.jsonl file,
        sync_device_events should pull it, rebuild SQLite, and export summary.json.
        """
        # Create an iphone.jsonl in iCloud Drive
        phone_ev = create_event("care_action_logged", {
            "id": "c_remote_001",
            "action_type": "walk_break",
            "cp_earned": 10
        }, device="iphone")

        icloud_events_folder = Path(self.icloud_dir) / "events"
        icloud_events_folder.mkdir(parents=True, exist_ok=True)
        with open(icloud_events_folder / "iphone.jsonl", "w", encoding="utf-8") as f:
            f.write(json.dumps(phone_ev) + "\n")

        # Perform sync
        sync_res = sync_device_events(
            icloud_events_dir=str(icloud_events_folder),
            local_events_dir=self.events_dir,
            db_path=self.db_path,
            summary_target_dir=self.icloud_dir
        )

        self.assertTrue(sync_res["success"])
        self.assertGreaterEqual(sync_res["new_events_processed"], 1)

        # Verify summary.json is present in iCloud root
        self.assertTrue((Path(self.icloud_dir) / "summary.json").exists())


if __name__ == "__main__":
    unittest.main()
