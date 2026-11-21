"""
The engine contract (Revision 6).

Any app that scores Habit Arena (this Mac app today, the phone app later) must
turn the same events and the same config/rules.json into the same numbers.
contract/cases/ holds sample event logs; each case's expected.json is what the
Python engine produces. Another implementation passes when its numbers match.

snapshot() picks the numbers that matter (LP, ranks, streaks, CP, Embers, the
LP of each match) and leaves out wording, which may change freely.
"""
import json
import os
import shutil
import tempfile
from contextlib import contextmanager
from pathlib import Path
from typing import Any, Dict, Iterator, Optional

CONTRACT_DIR = Path(__file__).resolve().parent.parent / "contract"
CASES_DIR = CONTRACT_DIR / "cases"


@contextmanager
def _private_env(events: Path, now: Optional[str], tz: Optional[str]) -> Iterator[Path]:
    """A private copy of the events in a temporary folder, with its own clock and time zone."""
    home = Path(tempfile.mkdtemp(prefix="ha-contract-"))
    (home / "events").mkdir()
    for f in Path(events).glob("*.jsonl"):
        shutil.copy2(f, home / "events" / f.name)
    keys = ("HABIT_ARENA_HOME", "HABIT_ARENA_NOW", "HABIT_ARENA_TZ")
    old = {k: os.environ.get(k) for k in keys}
    os.environ["HABIT_ARENA_HOME"] = str(home)
    for k, v in (("HABIT_ARENA_NOW", now), ("HABIT_ARENA_TZ", tz)):
        if v:
            os.environ[k] = v
    try:
        yield home
    finally:
        for k, v in old.items():
            if v is None:
                os.environ.pop(k, None)
            else:
                os.environ[k] = v
        shutil.rmtree(home, ignore_errors=True)


def snapshot(case_dir: Path) -> Dict[str, Any]:
    """Run the Python engine on one case and return the numbers the contract checks."""
    meta = json.loads((Path(case_dir) / "case.json").read_text())
    return snapshot_of(Path(case_dir) / "events", meta["now"], meta["tz"])


def snapshot_of(events: Path, now: Optional[str] = None, tz: Optional[str] = None) -> Dict[str, Any]:
    """The contract numbers for any events folder (read only: the engine works on a copy)."""
    from core.database import init_db
    from core.queries import get_current_app_state
    from core.shop import wishlist

    with _private_env(Path(events), now, tz):
        s = get_current_app_state()
        conn = init_db()
        try:
            ledger: Dict[str, int] = {}
            for r in conn.execute("SELECT source, SUM(points) AS p FROM lp_ledger GROUP BY source ORDER BY source"):
                ledger[r["source"]] = int(r["p"] or 0)
            matches = [{"id": r["ref_id"], "lp": int(r["points"])} for r in conn.execute(
                "SELECT ref_id, points FROM lp_ledger WHERE source = 'match' ORDER BY local_day, ref_id")]
            shop = wishlist(conn)
        finally:
            conn.close()

    def champ(c: Dict[str, Any]) -> Dict[str, Any]:
        r = c["rank"]
        return {
            "id": c["id"], "season_lp": c["season_lp"], "carry_lp": c["carry_lp"], "placements_left": c["placements_left"],
            "rank": {k: r[k] for k in ("display_name", "tier", "division", "marks", "marks_total")},
            "weekly": {k: c["weekly"][k] for k in ("wins", "goal", "met", "frozen")},
            "effective_weekly_goal": c["effective_weekly_goal"],
            "weekly_streak": {k: c["weekly_streak"][k] for k in ("current", "best")},
            "today_wins": c["today_wins"], "total_hours": c["total_hours"], "mastery_level": c["mastery_level"],
            "today_cp": c.get("today_cp"),
        }

    ds = s["daily_streak"]
    return {
        "today": {"logical_day": s["now"]["logical_day"], "week_start": s["now"]["week_start"]},
        "season": {"key": s["season"]["key"], "week_number": s["season"]["week_number"]},
        "account": {"level": s["account_level"], "points": s["account_points"]},
        "daily_streak": {k: ds[k] for k in ("current", "best", "total_wins", "shields_available", "shields_used")},
        "champions": sorted((champ(c) for c in s["champions"]), key=lambda c: c["id"]),
        "ledger_by_source": ledger,
        "match_lp": matches,
        "embers": {k: shop["embers"][k] for k in ("earned", "spent", "balance")},
        "wishes": {"open": sorted(w["name"] for w in shop["wishes"]), "claimed": sorted(w["name"] for w in shop["claimed"])},
    }


def cases() -> list:
    return sorted(p for p in CASES_DIR.iterdir() if (p / "case.json").exists()) if CASES_DIR.exists() else []


def check() -> Dict[str, str]:
    """Problems by case name; empty when every case matches its expected.json."""
    problems = {}
    for case in cases():
        expected = json.loads((case / "expected.json").read_text())
        got = snapshot(case)
        if got != expected:
            diff = [k for k in expected if expected.get(k) != got.get(k)]
            problems[case.name] = f"different: {', '.join(diff)}"
    return problems
