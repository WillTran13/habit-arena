"""
Unit and Integration Tests for Stage 10: Apple Shortcuts Recipes & Trello Importer (Section 4n Phase A & 4g).
"""
import _sandbox  # noqa: F401  (temporary data folder and fixed time zone)

import unittest
import tempfile
import shutil
import json
from pathlib import Path
from datetime import datetime, timezone

from core.events import create_event, append_event, rebuild_database
from core.database import init_db
from shortcuts.generate_shortcuts import (
    get_shortcut_recipes,
    simulate_shortcut_event,
)
from core.trello import (
    parse_trello_card_to_quest,
    import_trello_cards,
)


class TestShortcutsAndTrello(unittest.TestCase):
    def setUp(self):
        self.test_dir = tempfile.mkdtemp()
        self.events_dir = str(Path(self.test_dir) / "events")
        self.db_path = str(Path(self.test_dir) / "test_arena.db")

        Path(self.events_dir).mkdir(parents=True, exist_ok=True)
        conn = init_db(self.db_path)
        conn.close()

        # Create champion
        ev_champ = create_event("champion_created", {
            "id": "c_cs_project",
            "name": "CS 7643 Deep Learning",
            "role": "Engineer",
            "mode": "ranked",
            "weekly_goal": 5,
            "default_duration": 25,
            "banked_section": "school",
            "color": "#9B51E0",
            "icon": "code"
        }, device="mac")
        append_event(ev_champ, device="mac", events_dir=self.events_dir)
        rebuild_database(events_dir=self.events_dir, db_path=self.db_path)

    def tearDown(self):
        shutil.rmtree(self.test_dir, ignore_errors=True)

    def test_four_official_shortcut_recipes_exist(self):
        """
        Section 4n Phase A: Verify the 4 official Shortcuts exist:
        Start Match, Finish Match, Log Care, Quick Capture.
        """
        recipes = get_shortcut_recipes()
        self.assertEqual(len(recipes), 4)

        recipe_names = {r["name"] for r in recipes}
        self.assertIn("Start Match", recipe_names)
        self.assertIn("Finish Match", recipe_names)
        self.assertIn("Log Care", recipe_names)
        self.assertIn("Quick Capture", recipe_names)

        # Check fields
        for r in recipes:
            self.assertIn("id", r)
            self.assertIn("description", r)
            self.assertIn("voice_trigger", r)
            self.assertIn("event_type", r)
            self.assertIn("steps", r)

    def test_simulate_start_and_finish_match_from_shortcuts(self):
        """
        Simulate iPhone executing 'Start Match' and 'Finish Match' shortcuts.
        """
        # 1. Start Match Shortcut
        start_ev = simulate_shortcut_event(
            shortcut_id="start_match",
            params={"champion_id": "c_cs_project", "duration_minutes": 25},
            events_dir=self.events_dir
        )
        self.assertEqual(start_ev["device"], "iphone")
        self.assertEqual(start_ev["event_type"], "match_started")
        self.assertEqual(start_ev["data"]["champion_id"], "c_cs_project")

        # 2. Finish Match Shortcut (Shipped)
        finish_ev = simulate_shortcut_event(
            shortcut_id="finish_match",
            params={
                "champion_id": "c_cs_project",
                "outcome": "shipped",
                "duration_minutes": 25,
                "note": "Implemented transformer attention heads",
                "blocker_note": ""
            },
            events_dir=self.events_dir
        )
        self.assertEqual(finish_ev["device"], "iphone")
        self.assertEqual(finish_ev["event_type"], "match_finished")
        self.assertEqual(finish_ev["data"]["outcome"], "shipped")
        self.assertTrue(finish_ev["data"]["is_win"])

        # 3. Log Care Shortcut
        care_ev = simulate_shortcut_event(
            shortcut_id="log_care",
            params={"action_type": "water"},
            events_dir=self.events_dir
        )
        self.assertEqual(care_ev["event_type"], "care_action_logged")
        self.assertEqual(care_ev["data"]["action_type"], "water")
        self.assertEqual(care_ev["data"]["cp_earned"], 2)

        # 4. Quick Capture Shortcut
        task_ev = simulate_shortcut_event(
            shortcut_id="quick_capture",
            params={
                "champion_id": "c_cs_project",
                "title": "Write unit tests for attention",
                "physical_action": "Open test_attention.py",
                "due_date": "2026-11-25"
            },
            events_dir=self.events_dir
        )
        self.assertEqual(task_ev["event_type"], "task_created")
        self.assertEqual(task_ev["data"]["title"], "Write unit tests for attention")

        # Rebuild DB and verify all 4 iPhone events are recorded
        count = rebuild_database(events_dir=self.events_dir, db_path=self.db_path)
        self.assertEqual(count, 4)

    def test_parse_and_import_trello_cards(self):
        """
        Section 4g item 3: Test importing cards from Trello In Progress list
        into quests with due date and physical action.
        """
        raw_card = {
            "id": "trello_card_999",
            "name": "Assignment 3 PyTorch implementation",
            "desc": "-> Open model.py and implement forward pass",
            "due": "2026-12-05T23:59:00.000Z",
            "labels": [{"name": "school"}],
            "url": "https://trello.com/c/example999"
        }

        parsed = parse_trello_card_to_quest(raw_card, default_champion_id="c_cs_project")
        self.assertEqual(parsed["title"], "Assignment 3 PyTorch implementation")
        self.assertEqual(parsed["physical_action"], "Open model.py and implement forward pass")
        self.assertEqual(parsed["due_date"], "2026-12-05")
        self.assertEqual(parsed["trello_id"], "trello_card_999")

        # Import into Habit Arena
        res = import_trello_cards(
            cards=[raw_card],
            default_champion_id="c_cs_project",
            events_dir=self.events_dir,
            db_path=self.db_path
        )

        self.assertTrue(res["success"])
        self.assertEqual(res["imported_count"], 1)

        # Rebuild and verify task is in SQLite
        rebuild_database(events_dir=self.events_dir, db_path=self.db_path)
        import sqlite3
        conn = sqlite3.connect(self.db_path)
        task_row = conn.execute("SELECT * FROM tasks WHERE id = ?", (parsed["id"],)).fetchone()
        conn.close()
        self.assertIsNotNone(task_row)


if __name__ == "__main__":
    unittest.main()
