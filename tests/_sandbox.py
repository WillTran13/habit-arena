"""
Test sandbox, imported first by every test module.

- HABIT_ARENA_HOME always points to a new temporary folder, so tests never
  touch the real events/, data/, backups/, or iCloud Drive, even when the
  shell has HABIT_ARENA_HOME set.
- HABIT_ARENA_TZ is always UTC, so day and week results do not depend on the
  machine. Tests that check local time switch zones inside the test.
- HABIT_ARENA_NOW starts the clock at 15:00 UTC today, so results do not depend
  on the hour the tests run.
"""

import atexit
import os
import shutil
import tempfile

if not os.environ.get("HABIT_ARENA_TEST_HOME"):
    _home = tempfile.mkdtemp(prefix="habit-arena-test-")
    os.environ["HABIT_ARENA_TEST_HOME"] = _home
    atexit.register(shutil.rmtree, _home, True)
os.environ["HABIT_ARENA_HOME"] = os.environ["HABIT_ARENA_TEST_HOME"]
os.environ["HABIT_ARENA_TZ"] = "UTC"

# A fixed clock: today at 15:00 UTC, then running forward in real time. Without it, a test
# that finishes a match "now" fails in the evening, when the bedtime guard gives 0 LP.
if not os.environ.get("HABIT_ARENA_NOW"):
    from datetime import datetime, timezone
    os.environ["HABIT_ARENA_NOW"] = datetime.now(timezone.utc).strftime("%Y-%m-%dT15:00:00Z")
