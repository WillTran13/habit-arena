"""
tools/break_preview.py: the preview page lists all ten themes by name, links only files that
exist, and says which job to run when a still or a sound is missing.
"""
import sys
import tempfile
import unittest
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
sys.path.insert(0, str(ROOT / "tools"))
import break_preview as preview  # noqa: E402


class TestBreakPreview(unittest.TestCase):
    def test_lists_every_theme_and_only_files_that_exist(self):
        with tempfile.TemporaryDirectory() as d:
            folder = Path(d)
            (folder / "breakshots").mkdir()
            (folder / "ambience").mkdir()
            (folder / "breakshots/break-koi-163.png").write_bytes(b"")
            (folder / "ambience/steady-koi.wav").write_bytes(b"")
            names = {t: f"Name of {t}" for t in preview.THEMES}
            page = preview.page(folder, names)
            for t in preview.THEMES:
                self.assertIn(f"Name of {t}", page)
            self.assertIn('src="breakshots/break-koi-163.png"', page)
            self.assertIn('src="ambience/steady-koi.wav"', page)
            self.assertNotIn("ambience-koi.wav", page)
            self.assertIn("run ./build.sh breakshots", page)   # the other nine have no still
            self.assertIn('preload="none"', page)              # nothing loads or plays by itself

    def test_says_what_each_scene_and_sound_is(self):
        md = ("Intro\n\n| Theme | Scene | Music | Nature |\n|---|---|---|---|\n"
              "| Koi pond | A pond from above | \"Water garden\": a `koto` | A small stream |\n"
              "| Campfire | A fire <under> the stars | A guitar | A wood fire |\n\nAfter the table.\n"
              "| Theme | B | C | Melody |\n|---|---|---|---|\n| Koi pond | x | y | z |\n")
        about = preview.descriptions(md)
        self.assertEqual(about["Koi pond"], ("A pond from above", '"Water garden": a koto', "A small stream"))
        self.assertEqual(set(about), {"Koi pond", "Campfire"})          # only the first table
        with tempfile.TemporaryDirectory() as d:
            page = preview.page(Path(d), {"koi": "Koi pond", "hearth": "Campfire"}, about)
        self.assertIn("<b>Scene</b> A pond from above", page)
        self.assertIn("A fire &lt;under&gt; the stars", page)            # escaped
        self.assertIn("&quot;Water garden&quot;: a koto", page)

    def test_reads_the_real_themes_table(self):
        about = preview.descriptions((ROOT / "docs/BREAK_THEMES.md").read_text(encoding="utf-8"))
        self.assertEqual(len(about), 10)
        self.assertIn("Campfire", about)


if __name__ == "__main__":
    unittest.main()
