"""
tools/scene_light.py (docs/BREAK_THEMES.md, "How to check it"): a scene's brightest area is the
largest mean over small squares, so one bright pixel (a star) does not count and a bright area (a
sun) does.
"""
import sys
import unittest
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
sys.path.insert(0, str(ROOT / "tools"))

try:  # the tool needs numpy; without it these tests are skipped
    import numpy as np
    import scene_light as light  # noqa: E402
except ImportError:
    np = light = None


@unittest.skipIf(np is None, "numpy is not installed")
class TestSceneLight(unittest.TestCase):
    def test_a_star_does_not_count_but_a_bright_area_does(self):
        lum = np.full((200, 300), 0.1)
        lum[50, 50] = 1.0                      # a star: one pixel at full white
        self.assertLess(light.brightest_area(lum, 20), 0.2)
        lum[100:140, 200:240] = 0.95           # a sun: an area at 95%
        self.assertAlmostEqual(light.brightest_area(lum, 20), 0.95, places=6)
        self.assertGreater(light.brightest_area(lum, 20), light.LIMIT)

    def test_the_mean_over_a_square_is_exact(self):
        lum = np.zeros((10, 10))
        lum[:5, :5] = 1
        self.assertAlmostEqual(light.brightest_area(lum, 5), 1.0)
        self.assertAlmostEqual(light.brightest_area(lum, 10), 0.25)


if __name__ == "__main__":
    unittest.main()
