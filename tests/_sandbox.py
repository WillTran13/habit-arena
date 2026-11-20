"""
Test sandbox, imported first by every test module.

- HABIT_ARENA_HOME always points to a new temporary folder, so tests never
  touch the real events/, data/, backups/, or iCloud Drive, even when the
  shell has HABIT_ARENA_HOME set.
- HABIT_ARENA_TZ is always UTC, so day and week results do not depend on the
  machine. Tests that check local time switch zones inside the test.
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
