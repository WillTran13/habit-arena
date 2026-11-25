#!/usr/bin/env python3
"""Every word the Mac app shows must exist in locales/en.json (CLAUDE.md principle 2).

Finds t("key"), tOpt("key"), words.value("key") and words.t("key") in apple/HabitArena and
checks each literal key, and the fixed part of each key built at run time (prefix.\\(x)).
Exit 1 when a key is missing."""
import json
import pathlib
import re
import sys

APPLE = pathlib.Path(__file__).resolve().parent.parent
ROOT = APPLE.parent
words = json.loads((ROOT / "locales" / "en.json").read_text(encoding="utf-8"))


def get(path):
    cur = words
    for part in path.split("."):
        if isinstance(cur, dict) and part in cur:
            cur = cur[part]
        elif isinstance(cur, list) and part.isdigit() and int(part) < len(cur):
            cur = cur[int(part)]
        else:
            return None
    return cur


def prefix_ok(prefix):
    """A run-time key: the part before the first \\( must be a group, or the start of a key in one."""
    if not prefix:
        return True
    if get(prefix.rstrip(".")) is not None:
        return True
    head, _, tail = prefix.rpartition(".")
    group = get(head) if head else words
    return isinstance(group, dict) and any(k.startswith(tail) for k in group)


pattern = re.compile(r'(?:\bt|tOpt|words\.value|words\.t)\("((?:[^"\\]|\\.)*)"')
missing = []
for f in sorted((APPLE / "HabitArena").rglob("*.swift")):   # the iPhone app is archived (archive/iphone-lite)
    src = f.read_text(encoding="utf-8")
    for m in pattern.finditer(src):
        key = m.group(1)
        line = src[: m.start()].count("\n") + 1
        where = f"{f.relative_to(APPLE)}:{line}"
        if "\\(" in key:
            if not prefix_ok(key.split("\\(")[0]):
                missing.append((key, where))
        elif get(key) is None:
            missing.append((key, where))
for key, where in missing:
    print(f"missing word: {key}  ({where})")
print(f"words: {'ok' if not missing else str(len(missing)) + ' missing'}")
sys.exit(1 if missing else 0)
