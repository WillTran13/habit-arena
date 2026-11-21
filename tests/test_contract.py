"""
The engine contract (Revision 6): sample event logs in contract/cases must still
give the numbers in their expected.json. The phone app will run the same cases.
After a rule change you meant, run: python3 tools/contract.py update
"""
import _sandbox  # noqa: F401

import json
import sys
import unittest
from pathlib import Path

sys.path.insert(0, str(Path(__file__).parent.parent))

from core.contract import cases, check  # noqa: E402


class TestEngineContract(unittest.TestCase):
    def test_cases_exist_and_are_complete(self):
        names = [c.name for c in cases()]
        self.assertGreaterEqual(len(names), 6, names)
        for case in cases():
            meta = json.loads((case / "case.json").read_text())
            self.assertTrue(meta["now"].endswith("Z") and meta["tz"] and meta["about"], case.name)
            self.assertTrue(list((case / "events").glob("*.jsonl")), case.name)
            self.assertTrue((case / "expected.json").exists(), case.name)

    def test_every_case_gives_its_expected_numbers(self):
        self.assertEqual(check(), {})


if __name__ == "__main__":
    unittest.main()
