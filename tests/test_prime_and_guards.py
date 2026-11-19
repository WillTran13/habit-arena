import unittest
from datetime import datetime, date, timedelta, time
import sys
from pathlib import Path

sys.path.insert(0, str(Path(__file__).parent.parent))

from core.guards import is_in_prime_hours, is_champion_inactive_10d


class TestPrimeAndGuards(unittest.TestCase):
    def test_prime_hours(self):
        """
        Will works rotating shifts (morning 10:00-18:00, evening 15:00-23:30).
        """
        # Morning shift test
        t_inside_morning = datetime(2026, 11, 19, 14, 0)  # 14:00 is inside 10:00-18:00
        self.assertTrue(is_in_prime_hours(t_inside_morning, shift="morning"))

        t_outside_morning = datetime(2026, 11, 19, 8, 30)  # 08:30 is outside
        self.assertFalse(is_in_prime_hours(t_outside_morning, shift="morning"))

        # Evening shift test
        t_inside_evening = datetime(2026, 11, 19, 19, 30)  # 19:30 is inside 15:00-23:30
        self.assertTrue(is_in_prime_hours(t_inside_evening, shift="evening"))

        t_outside_evening = datetime(2026, 11, 19, 12, 0)  # 12:00 is outside
        self.assertFalse(is_in_prime_hours(t_outside_evening, shift="evening"))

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
