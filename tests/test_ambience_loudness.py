"""
tools/ambience_loudness.py (docs/BREAK_THEMES.md, "How to check it"): the A-weighting curve
matches its published values, and a low tone measures as loud as a mid one in plain RMS but much
quieter A-weighted, which is why the themes are levelled by the A-weighted figure.
"""
import sys
import unittest
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
sys.path.insert(0, str(ROOT / "tools"))

try:  # the tool needs numpy, as apple/Art's scripts do; without it these tests are skipped
    import numpy as np
    import ambience_loudness as loud  # noqa: E402
except ImportError:
    np = loud = None


@unittest.skipIf(np is None, "numpy is not installed")
class TestAmbienceLoudness(unittest.TestCase):
    def test_the_parts_stay_out_of_the_themes_comparison(self):
        names = ["steady-koi.wav", "steady-music-koi.wav", "steady-nature-koi.wav", "ambience-koi.wav", "steady-rain.wav"]
        themes, parts = loud.split_files(names)
        self.assertEqual([t for t, _ in themes], ["koi", "rain"])
        self.assertEqual(parts, {"koi": {"music": "steady-music-koi.wav", "nature": "steady-nature-koi.wav"}})

    def test_the_a_curve_matches_its_published_values(self):
        # IEC 61672: 0 dB at 1 kHz, -19.1 dB at 100 Hz, -30.2 dB at 50 Hz, +1.2 dB at 2.5 kHz.
        self.assertAlmostEqual(float(loud.a_weight_db(1000)), 0.0, delta=0.1)
        self.assertAlmostEqual(float(loud.a_weight_db(100)), -19.1, delta=0.2)
        self.assertAlmostEqual(float(loud.a_weight_db(50)), -30.2, delta=0.2)
        self.assertAlmostEqual(float(loud.a_weight_db(2500)), 1.3, delta=0.2)

    def test_a_low_swell_measures_loud_but_sounds_quiet(self):
        rate = 32000
        t = np.arange(rate * 2) / rate
        mid = np.stack([0.1 * np.sin(2 * np.pi * 1000 * t)] * 2, axis=1)
        low = np.stack([0.1 * np.sin(2 * np.pi * 50 * t)] * 2, axis=1)
        rms_mid, a_mid, shares_mid = loud.levels(mid, rate)
        rms_low, a_low, shares_low = loud.levels(low, rate)
        self.assertAlmostEqual(rms_mid, -23.0, delta=0.1)         # 0.1 peak: -23 dB RMS
        self.assertAlmostEqual(rms_low, rms_mid, delta=0.1)       # the same in plain RMS
        self.assertAlmostEqual(a_mid, rms_mid, delta=0.3)         # 1 kHz is unweighted
        self.assertAlmostEqual(a_low, rms_low - 30.2, delta=0.5)  # 50 Hz: 30 dB quieter to the ear
        self.assertGreater(shares_low[0], 0.99)                   # all of it below 100 Hz
        self.assertGreater(shares_mid[3], 0.99)                   # all of it in 1 to 4 kHz


if __name__ == "__main__":
    unittest.main()
