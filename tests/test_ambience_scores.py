"""
tools/ambience_scores.py (docs/BREAK_THEMES.md, "How to check it"): it finds the notes that rub
against the harmony (a semitone from a chord tone, at the start or ringing on into the next
chord), leaves the harmony's own voices alone, and tells a repeated motif from a random walk.
"""
import sys
import tempfile
import unittest
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
sys.path.insert(0, str(ROOT / "tools"))

import ambience_scores as scores  # noqa: E402


class TestAmbienceScores(unittest.TestCase):
    def test_a_semitone_from_a_chord_tone_rubs(self):
        c_major = {0, 4, 7}
        self.assertTrue(scores.rubs(1, c_major))    # C-sharp against C
        self.assertTrue(scores.rubs(5, c_major))    # F against E
        self.assertFalse(scores.rubs(2, c_major))   # D sits a tone from C and from E
        self.assertFalse(scores.rubs(4, c_major))   # a chord tone never rubs

    def test_a_repeated_motif_scores_high_and_a_walk_low(self):
        motif = [60, 62, 64, 62, 67]
        self.assertGreater(scores.repetition(motif * 6), 0.8)
        walk = [60, 61, 63, 66, 70, 75, 81, 88, 96, 105]
        self.assertEqual(scores.repetition(walk), 0.0)

    def test_counts_rubs_at_the_start_and_ringing_on(self):
        with tempfile.TemporaryDirectory() as d:
            path = Path(d) / "score-test.tsv"
            path.write_text(
                "at\tvoice\tmidi\tvelocity\tlength\tpart\ttones\n"
                "0.000\tchord\t48.00\t0.000\t8.000\t0\t48 52 55\n"     # C major
                "8.000\tchord\t53.00\t0.000\t8.000\t0\t53 57 60\n"     # F major
                "0.000\tpad\t49.00\t0.300\t8.000\t-1\t\n"             # the harmony's own voice: not counted
                "1.000\tpiano\t61.00\t0.300\t1.000\t-1\t\n"           # C-sharp over C: rubs at once
                "2.000\tpiano\t67.00\t0.300\t1.000\t-1\t\n"           # G: sits well
                "6.000\tpiano\t64.00\t0.300\t4.000\t-1\t\n"           # E: rings on into F and rubs there
            )
            notes, chords = scores.read(str(path))
            stats = scores.check(notes, chords)
        self.assertEqual(len(chords), 2)
        self.assertEqual(stats["piano"]["n"], 3)
        self.assertEqual(stats["piano"]["rub"], 1)
        self.assertEqual(stats["piano"]["ring_rub"], 1)
        self.assertEqual(stats["pad"]["rub"], 0)


if __name__ == "__main__":
    unittest.main()
