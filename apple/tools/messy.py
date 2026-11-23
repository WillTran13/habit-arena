#!/usr/bin/env python3
"""Writes apple/tools/cases/messy-log: an event folder as bad as real life can make it.
Both engines must read it the same way and lose no good event (./build.sh parity).

What is in it: a line cut short in the middle of a file and at the end, blank lines, lines
that are JSON but not events, events with no id, a bad time, no data, an unknown
type, numbers sent as text, the same event twice (in one file and across files), an iCloud
conflict copy ("mac 2.jsonl"), a file with Windows line ends, a file that starts with a
byte-order mark, times written with Z, with an offset and with microseconds, and names with
Vietnamese letters and emoji.

Not in it, on purpose: an event with no time at all (both engines give it the time of the
rebuild, so the stored time is never the same twice), and bytes that are not UTF-8 (Python
stops with UnicodeDecodeError; Swift keeps every other line: EventReaderTests).
"""
import json
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]
BASE = ROOT / "contract" / "cases" / "busy-days-and-streaks"
OUT = Path(__file__).resolve().parent / "cases" / "messy-log"


def line(ev):
    return json.dumps(ev, ensure_ascii=False)


def main():
    base = [l for l in (BASE / "events" / "mac.jsonl").read_text(encoding="utf-8").splitlines() if l.strip()]
    meta = json.loads((BASE / "case.json").read_text())
    ev = lambda i, kind, ts, data, device="mac": {  # noqa: E731
        "event_id": f"messy-{i:04d}", "device": device, "event_type": kind, "timestamp": ts, "data": data}

    mac = []
    mac += base[:3]
    mac.append('{"event_id": "messy-cut-in-the-middle", "device": "mac", "event_ty')   # cut short
    mac.append("")
    mac.append("   ")
    mac += ["[1, 2, 3]", '"just text"', "null", "42", "true"]
    mac.append(line({"device": "mac", "event_type": "care_action_logged",
                     "timestamp": "2026-11-17T18:00:00+00:00", "data": {"id": "no-id", "action_type": "sleep_7h"}}))
    mac.append(line({"event_id": "", "device": "mac", "event_type": "care_action_logged",
                     "timestamp": "2026-11-17T18:00:00+00:00", "data": {"id": "empty-id", "action_type": "sleep_7h"}}))
    mac.append(line(ev(1, "event_type_from_the_future", "2026-11-17T18:05:00+00:00", {"anything": [1, {"a": None}]})))
    mac.append(line(ev(3, "care_action_logged", "not a time", {"id": "bad-time", "action_type": "sleep_7h"})))
    mac.append(line({"event_id": "messy-0004", "device": "mac", "event_type": "care_action_logged",
                     "timestamp": "2026-11-18T03:00:00+00:00"}))
    mac.append(line({"event_id": "messy-0005", "device": "mac", "event_type": "care_action_logged",
                     "timestamp": "2026-11-18T03:01:00+00:00", "data": None}))
    mac += base[3:8]
    mac.append(base[1])                                        # the same event twice in one file
    mac.append(line(ev(6, "champion_created", "2026-11-18T16:00:00Z",
                       {"id": "c-viet", "name": "Đọc sách 📚", "role": "Học tập", "weekly_goal": "2",
                        "color": "#3987E5", "icon": "book", "default_duration": "25"})))
    mac.append(line(ev(7, "match_finished", "2026-11-18T17:30:00.123456+00:00",
                       {"id": "m-text", "champion_id": "c-viet", "start_time": "2026-11-18T09:00:00-08:00",
                        "end_time": "2026-11-18T09:30:00-08:00", "duration_minutes": "30",
                        "planned_minutes": "30", "outcome": "progress"})))
    mac += base[8:]
    mac_bytes = ("\n".join(mac) + "\n").encode("utf-8")
    mac_bytes += b'{"event_id": "messy-cut-at-the-end", "device": "mac", "event_type": "care_ac'   # no newline

    phone = [
        base[2],                                               # the same event as the Mac's file
        line(ev(8, "care_action_logged", "2026-11-19T15:00:00Z", {"id": "ip-1", "action_type": "workout_or_run"}, "iphone")),
        line(ev(9, "match_finished", "2026-11-19T18:25:00+00:00",
                {"id": "ip-m1", "champion_id": "c-viet", "start_time": "2026-11-19T18:00:00+00:00",
                 "end_time": "2026-11-19T18:25:00+00:00", "duration_minutes": 25, "planned_minutes": 25,
                 "outcome": "shipped"}, "iphone")),
    ]
    phone_bytes = ("\r\n".join(phone) + "\r\n").encode("utf-8")   # Windows line ends

    bom_bytes = b"\xef\xbb\xbf" + (line(ev(10, "care_action_logged", "2026-11-20T15:00:00+00:00",
                                           {"id": "bom-1", "action_type": "sleep_7h"}, "ipad")) + "\n"
                                   + line(ev(11, "care_action_logged", "2026-11-20T16:00:00+00:00",
                                             {"id": "bom-2", "action_type": "workout_or_run"}, "ipad")) + "\n").encode("utf-8")

    conflict_bytes = ("\n".join(base[:5]) + "\n").encode("utf-8")   # iCloud's "mac 2" copy

    (OUT / "events").mkdir(parents=True, exist_ok=True)
    (OUT / "events" / "mac.jsonl").write_bytes(mac_bytes)
    (OUT / "events" / "iphone.jsonl").write_bytes(phone_bytes)
    (OUT / "events" / "ipad.jsonl").write_bytes(bom_bytes)
    (OUT / "events" / "mac 2.jsonl").write_bytes(conflict_bytes)
    (OUT / "events" / "notes.txt").write_bytes(b"not an event file\n")
    (OUT / "case.json").write_text(json.dumps({
        "name": "messy-log", "about": "Broken, repeated and odd lines: both engines must read them the same way.",
        "now": meta["now"], "tz": meta["tz"]}, indent=2) + "\n")
    print("wrote", OUT)


if __name__ == "__main__":
    main()
