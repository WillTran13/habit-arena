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


if __name__ == "__main__":
    unittest.main()
