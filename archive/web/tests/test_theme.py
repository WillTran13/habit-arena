"""
Season themes stay readable after the app derives its colors (static/js/theme.js).
Runs only where Node.js is installed; otherwise skipped.
"""
import _sandbox  # noqa: F401

import json
import shutil
import subprocess
import sys
import tempfile
import unittest
from pathlib import Path

ROOT = Path(__file__).parent.parent
sys.path.insert(0, str(ROOT))

from core.content import manifest, season


@unittest.skipUnless(shutil.which("node"), "Node.js not installed")
class TestSeasonThemes(unittest.TestCase):
    def test_every_theme_is_readable(self):
        themes = {e["key"]: season(e["key"])["theme"] for e in manifest()["seasons"]}
        with tempfile.TemporaryDirectory() as tmp:
            tmp = Path(tmp)
            (tmp / "theme.mjs").write_text((ROOT / "static" / "js" / "theme.js").read_text())
            (tmp / "check.mjs").write_text((ROOT / "tests" / "theme_check.mjs").read_text())
            (tmp / "themes.json").write_text(json.dumps(themes))
            out = subprocess.run(["node", str(tmp / "check.mjs"), str(tmp / "themes.json")],
                                 capture_output=True, text=True, timeout=60)
        self.assertEqual(out.returncode, 0, out.stderr)
        self.assertEqual(json.loads(out.stdout), [])


@unittest.skipUnless(shutil.which("node"), "Node.js not installed")
class TestArenaMagic(unittest.TestCase):
    """Each Champion's magic color stays bright and true to its hue; the 4 stages fill in order (static/js/art.js)."""
    def test_magic_and_stages(self):
        with tempfile.TemporaryDirectory() as tmp:
            tmp = Path(tmp)
            (tmp / "art.mjs").write_text((ROOT / "static" / "js" / "art.js").read_text())
            (tmp / "check.mjs").write_text((ROOT / "tests" / "arena_check.mjs").read_text())
            out = subprocess.run(["node", str(tmp / "check.mjs")], capture_output=True, text=True, timeout=60)
        self.assertEqual(out.returncode, 0, out.stderr)
        self.assertEqual(json.loads(out.stdout), [])


@unittest.skipUnless(shutil.which("node"), "Node.js not installed")
class TestCampaignScreens(unittest.TestCase):
    """The season opening plays once per season, the ending once, and replay works (static/js/campaign.js)."""
    def test_reveal_rules(self):
        with tempfile.TemporaryDirectory() as tmp:
            tmp = Path(tmp)
            (tmp / "campaign.mjs").write_text((ROOT / "static" / "js" / "campaign.js").read_text())
            (tmp / "check.mjs").write_text((ROOT / "tests" / "campaign_check.mjs").read_text())
            out = subprocess.run(["node", str(tmp / "check.mjs"), str(tmp)], capture_output=True, text=True, timeout=60)
        self.assertEqual(out.returncode, 0, out.stderr)
        self.assertEqual(json.loads(out.stdout), [])


if __name__ == "__main__":
    unittest.main()
