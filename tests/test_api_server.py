import unittest
import io
import json
from pathlib import Path
import sys

sys.path.insert(0, str(Path(__file__).parent.parent))

from server import HabitArenaHandler
from core.queries import get_current_app_state
from core.codex import get_codex_chapters
from core.scoring import load_rules


class MockSocket:
    def __init__(self, request_bytes):
        self.rfile = io.BytesIO(request_bytes)
        self.wfile = io.BytesIO()

    def makefile(self, mode, *args, **kwargs):
        if 'r' in mode:
            return self.rfile
        return self.wfile


class TestApiServerDirect(unittest.TestCase):
    def test_state_query(self):
        state = get_current_app_state()
        self.assertIn("season", state)
        self.assertIn("balance", state)
        self.assertIn("champions", state)
        self.assertIn("daily_streak", state)

        # Ensure Vitality is present
        vitality = next((c for c in state["champions"] if c["is_vitality"]), None)
        self.assertIsNotNone(vitality)
        self.assertEqual(vitality["name"], "Vitality")

    def test_codex_loading(self):
        chapters = get_codex_chapters()
        self.assertEqual(len(chapters), 11)
        self.assertEqual(chapters[0]["id"], "quick-start")
        self.assertEqual(chapters[2]["id"], "lp-scoring")
        self.assertEqual(chapters[3]["id"], "ranks-marks")

    def test_rules_loading(self):
        rules = load_rules()
        self.assertIn("scoring", rules)
        self.assertIn("tiers", rules)
        self.assertEqual(len(rules["tiers"]), 10)


if __name__ == "__main__":
    unittest.main()
