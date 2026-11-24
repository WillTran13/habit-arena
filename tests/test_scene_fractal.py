"""
tools/scene_fractal.py (docs/BREAK_RESEARCH.md, section 7): the box count gives 1 for a smooth
line, about 1.26 for a Koch curve and 2 for edges that fill the plane, and its port of the
scenes' ridge lines gives the numbers the app draws.
"""
import math
import sys
import unittest
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
sys.path.insert(0, str(ROOT / "tools"))

try:  # the tool needs numpy and Pillow; without them these tests are skipped
    import numpy as np
    import PIL  # noqa: F401
    import scene_fractal as fractal  # noqa: E402
except ImportError:
    np = fractal = None


def koch(d, k):
    """A Koch curve along the bottom third (dimension log 4 / log 3 = 1.262), the land below it."""
    pts = [(100.0, 700.0), (1340.0, 700.0)]
    for _ in range(6):
        out = []
        for (x0, y0), (x1, y1) in zip(pts, pts[1:]):
            dx, dy = (x1 - x0) / 3, (y1 - y0) / 3
            a, b = (x0 + dx, y0 + dy), (x0 + 2 * dx, y0 + 2 * dy)
            c = (a[0] + dx * 0.5 + dy * math.sqrt(3) / 2, a[1] + dy * 0.5 - dx * math.sqrt(3) / 2)
            out += [(x0, y0), a, c, b]
        out.append(pts[-1])
        pts = out
    d.polygon([(100, fractal.H)] + pts + [(1340, fractal.H)], fill=k)


@unittest.skipIf(fractal is None, "numpy or Pillow is not installed")
class TestSceneFractal(unittest.TestCase):
    def test_a_straight_skyline_is_one(self):
        d, _ = fractal.measure([lambda dr, k: fractal.band(dr, k, fractal.H * 0.5)])
        self.assertAlmostEqual(d, 1.0, delta=0.03)

    def test_a_koch_curve_is_close_to_its_dimension(self):
        d, _ = fractal.measure([koch])
        self.assertGreater(d, 1.18)
        self.assertLess(d, 1.30)

    def test_edges_that_fill_the_plane_are_two(self):
        e = np.indices((256, 256)).sum(axis=0) % 2 == 0   # a one-pixel checkerboard
        self.assertAlmostEqual(fractal.box_dimension(e), 2.0, delta=0.01)

    def test_the_port_draws_the_apps_ridge(self):
        # Seeded and Ink.ridge as the app has them; these values put the snow's hills within a
        # pixel of the break shot (break-snow-163.png).
        g = fractal.Seeded(1)
        self.assertEqual([g.next() for _ in range(3)], [0.17545975040345752, 0.6660226166951394, 0.7022180730538407])
        r = fractal.ridge(902, octaves=5, start=2)
        self.assertEqual(len(r), 180)
        self.assertEqual((min(r), max(r)), (0.0, 1.0))
        for i, v in [(45, 0.36616535882367407), (65, 0.2719667790151498), (85, 0.13425804652138978),
                     (105, 0.22435589423252486), (125, 0.2222975790181295)]:
            self.assertAlmostEqual(r[i], v, places=12)

    def test_trees_on_a_ridge_raise_its_dimension(self):
        r = fractal.ridge(903, octaves=6, start=9)
        bare, _ = fractal.measure([lambda d, k: fractal.land(d, k, r, fractal.H * 0.7, fractal.H * 0.06)])
        wooded, _ = fractal.measure([lambda d, k: fractal.pines(d, k, r, fractal.H * 0.7, fractal.H * 0.06, fractal.H * 0.07, 905)])
        self.assertLess(bare, 1.1)
        self.assertGreater(wooded, bare + 0.12)

    def test_every_scene_measures_between_a_line_and_a_plane(self):
        for name, layers in fractal.SCENES.items():
            d, large = fractal.measure(layers)
            self.assertGreaterEqual(d, 1.0, name)
            self.assertLess(d, 1.6, name)
            self.assertGreaterEqual(large, d - 0.02, name)


if __name__ == "__main__":
    unittest.main()
