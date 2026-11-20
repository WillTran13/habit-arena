import _sandbox  # noqa: F401  (temporary data folder and fixed time zone)
import unittest
from datetime import datetime, date, timedelta, time
import sys
from pathlib import Path

sys.path.insert(0, str(Path(__file__).parent.parent))

from core.guards import is_in_prime_hours, is_champion_inactive_10d


class TestPrimeAndGuards(unittest.TestCase):
    def test_prime_hours(self):
        """
        Prime hours are the best focus hours, picked per shift (section 4g).
        Defaults in rules.json sit outside work: morning shift 07:00-09:30,
        evening shift 09:30-13:00. Settings can change each window.
        """
        self.assertTrue(is_in_prime_hours(datetime(2026, 11, 19, 8, 0), shift="morning"))
        self.assertFalse(is_in_prime_hours(datetime(2026, 11, 19, 14, 0), shift="morning"))
        self.assertTrue(is_in_prime_hours(datetime(2026, 11, 19, 11, 0), shift="evening"))
        self.assertFalse(is_in_prime_hours(datetime(2026, 11, 19, 19, 30), shift="evening"))

        # A window from Settings wins over the default.
        custom = {"prime_morning_start": "19:00", "prime_morning_end": "21:30"}
        self.assertTrue(is_in_prime_hours(datetime(2026, 11, 19, 20, 0), shift="morning", settings=custom))
        self.assertFalse(is_in_prime_hours(datetime(2026, 11, 19, 8, 0), shift="morning", settings=custom))

        # A window can cross midnight.
        self.assertTrue(is_in_prime_hours(datetime(2026, 11, 19, 0, 30), window=("22:00", "01:00")))
        self.assertFalse(is_in_prime_hours(datetime(2026, 11, 19, 1, 30), window=("22:00", "01:00")))

    def test_10_day_inactivity_hint(self):
        """
        Section 4d: If one Champion has no match for 10 days, card dims and shows 'Ready when you are'.
        """
        now = datetime(2026, 11, 19, 12, 0)

        # Match was 5 days ago: active
        last_match_5d = now - timedelta(days=5)
        self.assertFalse(is_champion_inactive_10d(last_match_5d, now))

        # Match was 11 days ago: inactive hint triggers
        last_match_11d = now - timedelta(days=11)
        self.assertTrue(is_champion_inactive_10d(last_match_11d, now))

        # Never had a match: doesn't trigger 10d inactivity hint (shows 'empty_state')
        self.assertFalse(is_champion_inactive_10d(None, now))


if __name__ == "__main__":
    unittest.main()
