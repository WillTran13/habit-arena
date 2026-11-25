#!/usr/bin/env python3
"""
The writer lock for switch day (docs/SWIFT_TRANSITION.md, section 9).

    python3 apple/tools/writer.py           who writes your data now
    python3 apple/tools/writer.py swift     the Mac app writes from now on (a backup comes first)
    python3 apple/tools/writer.py python    back to the web app (the way back)

It finds your event folder the way the app does (storage.json), writes events/.writer, and
never deletes anything. Quit the app that stops writing first: the web server or the Mac app.
"""
import json
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]
sys.path.insert(0, str(ROOT))

from core import paths  # noqa: E402
from core.clock import now_utc  # noqa: E402
from core.events import WRITER_FILE, can_write, writer_lock_owner  # noqa: E402

NEXT = {
    "swift": "Open the Mac app. It leaves read-only mode and copies the frozen recaps once.\n"
             "Then: one match, one care action and one Undo, and check the numbers.",
    "python": "Bring the web app back from archive/web (archive/README.md), then start it with ./run.sh. It reads what the Mac app wrote; nothing is lost.",
}


def main(argv) -> int:
    ev = paths.events_dir()
    if len(argv) < 2:
        print(f"Event folder: {ev}")
        print(f"Writer: {writer_lock_owner() or 'python (no lock file)'}")
        return 0
    want = argv[1]
    if want not in NEXT:
        print(__doc__)
        return 2
    if want == "swift" and can_write():
        # Python is the writer until this line: it makes the last backup.
        from core.backup import create_backup
        b = create_backup(reason="before_switch")
        print(f"Backup: {b['file_path']} ({b['events_count']} events)")
    (ev / WRITER_FILE).write_text(json.dumps({"app": want, "since": now_utc().isoformat()}) + "\n", encoding="utf-8")
    print(f"Writer: {want}  ({ev / WRITER_FILE})")
    print(NEXT[want])
    return 0


if __name__ == "__main__":
    sys.exit(main(sys.argv))
