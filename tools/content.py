#!/usr/bin/env python3
"""
Edit the sealed season content without spoiling the rest.

  python3 tools/content.py check            validate every file (no content printed)
  python3 tools/content.py list             keys and start dates only
  python3 tools/content.py open 2027-S1     unseal one season to content/_open/2027-S1.json
  python3 tools/content.py open world       unseal the world bible
  python3 tools/content.py seal 2027-S1     seal content/_open/2027-S1.json back, then delete the open copy
"""
import json
import sys
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parent.parent))
from core.content import CONTENT_DIR, check_all, manifest, seal_text, season_dates, unseal_text  # noqa: E402

OPEN = CONTENT_DIR / "_open"


def _file(key):
    m = manifest()
    if key == "world":
        return CONTENT_DIR / m["world"]
    entry = next(e for e in m["seasons"] if e["key"] == key)
    return CONTENT_DIR / entry["file"]


def main(argv):
    cmd = argv[1] if len(argv) > 1 else "check"
    if cmd == "check":
        problems = check_all()
        print("\n".join(problems) if problems else f"OK: {len(manifest()['seasons'])} seasons and the world are valid.")
        return 1 if problems else 0
    if cmd == "list":
        for e in manifest()["seasons"]:
            print(e["key"], "starts", season_dates(e["key"])["start"].isoformat())
        return 0
    key = argv[2]
    if cmd == "open":
        OPEN.mkdir(exist_ok=True)
        data = unseal_text(_file(key).read_text())
        (OPEN / f"{key}.json").write_text(json.dumps(data, ensure_ascii=False, indent=2) + "\n")
        print(f"Opened {OPEN / (key + '.json')} (spoilers inside). Seal it again when done.")
        return 0
    if cmd == "seal":
        src = OPEN / f"{key}.json"
        data = json.loads(src.read_text())
        _file(key).write_text(seal_text(data, key))
        src.unlink()
        problems = check_all()
        print("Sealed." + ("" if not problems else " Problems:\n" + "\n".join(problems)))
        return 1 if problems else 0
    print(__doc__)
    return 2


if __name__ == "__main__":
    sys.exit(main(sys.argv))
