"""
The parity tool (apple/tools/parity.py) after switch day (November 23, 2026).

Swift-only fields (pauses, moods) must stay empty in a log Python wrote. A real log that the
Mac app wrote can hold the Swift-only events behind them; then those fields are not compared.
Every other value is still compared either way.
"""
import _sandbox  # noqa: F401

import json
import shutil
import sys
import tempfile
import unittest
from pathlib import Path

ROOT = Path(__file__).parent.parent
sys.path.insert(0, str(ROOT / "apple" / "tools"))
sys.path.insert(0, str(ROOT))

from parity import diff, swift_only_events  # noqa: E402

PY = {"tables": {"matches": [{"id": "m1", "duration_minutes": 25}]}}
SW_PAUSE = {"tables": {"matches": [{"id": "m1", "duration_minutes": 25}],
                       "match_pauses": [{"match_id": "m1", "paused_at": None, "paused_seconds": 1, "pauses": 1}]}}


def problems(a, b, ok=False):
    out = []
    diff(a, b, "x", out, swift_only_ok=ok)
    return out


class TestDiff(unittest.TestCase):
    def test_a_filled_swift_only_field_fails_in_a_log_python_wrote(self):
        self.assertEqual(len(problems(PY, SW_PAUSE)), 1)

    def test_an_empty_swift_only_field_passes(self):
        sw = {"tables": {"matches": PY["tables"]["matches"], "match_pauses": []}}
        self.assertEqual(problems(PY, sw), [])

    def test_a_log_with_swift_only_events_may_fill_them(self):
        self.assertEqual(problems(PY, SW_PAUSE, ok=True), [])

    def test_every_other_value_is_still_compared(self):
        sw = json.loads(json.dumps(SW_PAUSE))
        sw["tables"]["matches"][0]["duration_minutes"] = 24
        self.assertEqual(len(problems(PY, sw, ok=True)), 1)
        sw["tables"]["new_table"] = [{"a": 1}]
        self.assertEqual(len(problems(PY, sw, ok=True)), 2, "a field that is not Swift-only is still a difference")


class TestSwiftOnlyEvents(unittest.TestCase):
    def setUp(self):
        self.tmp = Path(tempfile.mkdtemp(prefix="ha-par-"))

    def tearDown(self):
        shutil.rmtree(self.tmp, ignore_errors=True)

    def write(self, *kinds):
        lines = [json.dumps({"event_id": f"e{i}", "event_type": k}) for i, k in enumerate(kinds)]
        (self.tmp / "mac.jsonl").write_text("\n".join(lines + ["not json", "[1, 2]"]) + "\n", encoding="utf-8")

    def test_found(self):
        self.write("match_started", "match_paused", "match_resumed", "match_canceled")
        self.assertEqual(swift_only_events(self.tmp), {"match_paused", "match_resumed"})

    def test_none(self):
        self.write("match_started", "match_finished")
        self.assertEqual(swift_only_events(self.tmp), set())


if __name__ == "__main__":
    unittest.main()
