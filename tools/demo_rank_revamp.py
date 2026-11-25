"""
Rank revamp demo (docs/RANK_REVAMP.md): adds to the three-month demo log so the demo shows
the new ranks. Each Champion gets its own rank scale, Deep Learning, Product Sense and Site
Manager get skill trees with node sizes, and extra matches (some with stretch goals, a few
long ones) fill the season.

What the demo then shows (Python is the answer key; see tests/test_rank_revamp.py):
  Deep Learning   Standard  a finished branch opens Platinum
  Site Manager    Intense   many hours, still a low tier on the biggest scale
  Reading         Light     books on shelves; no shelf finished yet, so the rank waits at Gold I
  Product Sense   Standard  a small tree in progress, early tiers

Run from the repo root:  python3 tools/demo_rank_revamp.py
It is safe to run again: it drops the events it wrote before (ids start with "rr-") and
writes them again, the same every time. The original demo lines never change.
"""
import json
import random
import sys
import uuid
from datetime import datetime, timedelta, timezone
from pathlib import Path
from zoneinfo import ZoneInfo

ROOT = Path(__file__).resolve().parent.parent
LOG = ROOT / "contract" / "cases" / "demo-three-months" / "events" / "mac.jsonl"
TZ = ZoneInfo("America/Los_Angeles")
NS = uuid.UUID("6f1f5c1e-3a9b-4c7e-9a51-2b8d7c4e0f11")   # fixed, so the ids are the same every run
PREFIX = "rr-"
FIRST_DAY = datetime(2026, 9, 1, tzinfo=TZ)
LAST_DAY = datetime(2026, 11, 20, tzinfo=TZ)
NOW = datetime(2026, 11, 20, 23, 0, tzinfo=timezone.utc)    # the demo's "now": Nov 20, 15:00 in LA
DAILY_LIMIT = 240                                         # never past the 4-hour LP limit

PRESETS = {"c_dl": "standard", "c_site": "intense", "c_read": "light", "c_pm": "standard"}

# Sizes for Deep Learning's nine nodes (they were made before sizes existed).
DL_SIZES = {"n1": "small", "n2": "medium", "n3": "medium", "n4": "large", "n5": "medium",
            "n6": "large", "n7": "medium", "n8": "small", "n9": "small"}

# New trees: (branch, title, size, done on, in progress on)
TREES = {
    "c_pm": [
        ("Discovery", "Customer interviews", "medium", "2026-10-02", None),
        ("Discovery", "Problem framing", "small", None, None),
        ("Discovery", "Opportunity sizing", "large", None, None),
        ("Execution", "PRD writing", "medium", None, None),
        ("Execution", "Metrics and KPIs", "medium", None, None),
        ("Execution", "Roadmap trade-offs", "large", None, None),
        ("Strategy", "Competitive analysis", "medium", None, None),
        ("Strategy", "Pricing basics", "small", None, None),
    ],
    "c_site": [
        ("Operations", "Shift scheduler v2", "large", "2026-09-26", None),
        ("Operations", "Onboarding checklist", "medium", "2026-10-15", None),
        ("Operations", "QA audit routine", "medium", "2026-11-06", None),
        ("People", "1:1 template", "small", "2026-10-08", None),
        ("People", "Feedback training", "medium", None, None),
        ("Reporting", "Weekly dashboard", "medium", None, None),
        ("Reporting", "Data quality checks", "large", None, None),
    ],
    # Reading: a branch is a shelf (a theme), a node is one book, and the size is the book's
    # length (Small under 250 pages, Medium 250 to 450, Large over 450). No shelf is finished
    # yet, so the tree still holds the rank at Gold I: one finished shelf opens Platinum.
    # Reading is set to "Several branches at once": two books are In Progress (one per shelf).
    "c_read": [
        ("AI and Data", "Hands-On Machine Learning", "large", "2026-10-10", None),
        ("AI and Data", "Designing Data-Intensive Applications", "large", None, "2026-11-08"),
        ("Product", "The Mom Test", "small", "2026-09-12", None),
        ("Product", "Inspired", "medium", "2026-10-24", None),
        ("Product", "Escaping the Build Trap", "medium", None, None),
        ("Mind and Habits", "Atomic Habits", "medium", "2026-10-05", None),
        ("Mind and Habits", "Deep Work", "medium", None, "2026-10-20"),
        ("Mind and Habits", "Thinking, Fast and Slow", "large", None, None),
    ],
}
# A quest linked to a book node: the book you read next, with the first step.
READ_QUEST = {"id": "rr_t_read1", "champion_id": "c_read", "title": "Read chapters 5 and 6 of Designing Data-Intensive Applications",
              "size": "small", "physical_action": "Open the book at chapter 5", "due_date": None}

# Hours a week, match lengths, outcome mix, and how often a match has a stretch goal.
PLANS = {
    "c_dl": dict(hours=8.0, lengths=[25, 50, 50, 50, 50, 90, 120], shipped=0.35, stuck=0.08, stretch=0.35),
    "c_site": dict(hours=6.5, lengths=[30, 45, 60], shipped=0.25, stuck=0.10, stretch=0.10),
    "c_read": dict(hours=9.0, lengths=[25, 30, 45], shipped=0.15, stuck=0.0, stretch=0.0),
    "c_pm": dict(hours=4.0, lengths=[25, 50], shipped=0.20, stuck=0.15, stretch=0.40),
}
GOALS = {
    "c_dl": ["Derive the GRU update by hand", "Code backprop for a 2-layer net without notes",
             "Explain attention in 5 sentences", "Finish the A3 proof without hints", "Get the CNN past 80% on CIFAR"],
    "c_site": ["Draft the new shift plan in one pass", "Fix the audit sheet's data checks"],
    "c_pm": ["Write a one-page PRD from scratch", "Size the market with three methods", "Run a mock interview start to end"],
}


def utc(dt: datetime) -> str:
    return dt.astimezone(timezone.utc).isoformat()


def event(n: int, kind: str, at: datetime, data: dict) -> dict:
    return {"event_id": PREFIX + str(uuid.uuid5(NS, f"{n}")), "device": "mac", "event_type": kind,
            "timestamp": utc(at), "data": data}


def main() -> int:
    lines = [ln for ln in LOG.read_text(encoding="utf-8").splitlines() if ln.strip()]
    base = [ln for ln in lines if not json.loads(ln)["event_id"].startswith(PREFIX)]
    old = [json.loads(ln) for ln in base]
    rng = random.Random(20261124)
    out = []
    n = 0

    def add(kind: str, at: datetime, data: dict):
        nonlocal n
        n += 1
        out.append(event(n, kind, at, data))

    # 1. Rank scales, right after the Champions were made (Aug 31, evening in LA).
    made = datetime(2026, 9, 1, 1, 5, tzinfo=timezone.utc)
    for i, (cid, preset) in enumerate(PRESETS.items()):
        add("champion_updated", made + timedelta(seconds=i), {"id": cid, "rank_preset": preset})
    add("champion_updated", made + timedelta(seconds=9), {"id": "c_read", "parallel_branches": True})

    # 2. Deep Learning: sizes, then the Exam Prep branch gets finished (it opens Platinum).
    sized = datetime(2026, 9, 2, 2, 10, tzinfo=timezone.utc)
    for i, (nid, size) in enumerate(DL_SIZES.items()):
        add("tree_node_updated", sized + timedelta(seconds=i), {"id": nid, "size": size})
    for nid, when, state in (("n8", "2026-10-20T03:00:00+00:00", "done"), ("n9", "2026-10-20T03:00:01+00:00", "ready"),
                             ("n9", "2026-11-03T03:00:00+00:00", "done"), ("n3", "2026-11-10T03:00:00+00:00", "done"),
                             ("n4", "2026-11-10T03:00:01+00:00", "ready"), ("n4", "2026-11-14T03:00:00+00:00", "in_progress")):
        at = datetime.fromisoformat(when)
        data = {"id": nid, "champion_id": "c_dl", "state": state}
        if state == "done":
            data["done_at"] = utc(at)
        add("tree_node_updated", at, data)

    # 3. New trees for Product Sense and Site Manager. Like the app: a branch's first node is
    #    ready, the others are locked; finishing a node unlocks the next one. Only one node in
    #    the whole demo is In Progress (Attention, above): the WIP limit is 1 across Champions.
    made = datetime(2026, 9, 3, 2, 0, tzinfo=timezone.utc)
    k = 0
    for cid, nodes in TREES.items():
        branches = {}
        for branch, title, size, done_on, started_on in nodes:
            k += 1
            nid = f"rr_{cid[2:]}_{k}"
            parent = branches[branch][-1][0] if branch in branches else None
            add("tree_node_created", made + timedelta(minutes=k),
                {"id": nid, "champion_id": cid, "branch_name": branch, "title": title, "parent_id": parent,
                 "order_index": len(branches.get(branch, [])), "state": "locked" if parent else "ready", "size": size})
            branches.setdefault(branch, []).append((nid, done_on, started_on))
        for branch, chain in branches.items():
            for j, (nid, done_on, started_on) in enumerate(chain):
                if started_on:
                    add("tree_node_updated", datetime.fromisoformat(started_on + "T03:00:00+00:00"),
                        {"id": nid, "champion_id": cid, "state": "in_progress"})
                if not done_on:
                    break                      # the rest of the branch stays locked
                at = datetime.fromisoformat(done_on + "T03:00:00+00:00")
                add("tree_node_updated", at, {"id": nid, "champion_id": cid, "state": "done", "done_at": utc(at)})
                if j + 1 < len(chain):         # the next node unlocks
                    add("tree_node_updated", at + timedelta(seconds=1), {"id": chain[j + 1][0], "champion_id": cid, "state": "ready"})

    # The Reading quest points at its book node (the second node of "AI and Data").
    read_nodes = [f"rr_{'read'}_{i}" for i in range(k - len(TREES["c_read"]) + 1, k + 1)]
    add("task_created", datetime(2026, 11, 18, 3, 0, tzinfo=timezone.utc), dict(READ_QUEST, node_id=read_nodes[1]))

    # 4. Matches in the free hours of each day (the demo's own matches stay where they are).
    busy = {}
    minutes_day = {}
    for e in old:
        if e["event_type"] != "match_finished":
            continue
        d = e["data"]
        st = datetime.fromisoformat(d["start_time"])
        en = st + timedelta(minutes=int(d["duration_minutes"]))
        day = (st.astimezone(TZ) - timedelta(hours=4)).date()
        busy.setdefault(day, []).append((st, en))
        minutes_day[day] = minutes_day.get(day, 0) + int(d["duration_minutes"])
    slots = [(7, 0), (8, 0), (9, 30), (11, 0), (13, 30), (15, 0), (16, 30), (18, 0), (19, 30)]
    day = FIRST_DAY
    mid = 0
    while day.date() <= LAST_DAY.date():
        weekend = day.weekday() >= 5
        todo = []
        for cid, plan in PLANS.items():
            per_day = plan["hours"] * 60 / 7 * (1.35 if weekend else 0.86)
            left = per_day * rng.uniform(0.6, 1.4)
            while left >= 20:
                length = rng.choice(plan["lengths"])
                todo.append((cid, length))
                left -= length
        # The busiest Champions pick their hours first; the 4-hour limit trims the rest of the day.
        rng.shuffle(todo)
        todo.sort(key=lambda t: list(PLANS).index(t[0]) if t[0] in ("c_dl", "c_read") else 9)
        free = list(slots)
        for cid, length in todo:
            dkey = day.date()
            if minutes_day.get(dkey, 0) + length > DAILY_LIMIT:
                continue
            placed = None
            for h, m in list(free):
                st = day.replace(hour=h, minute=m)
                en = st + timedelta(minutes=length)
                if en <= NOW and all(en <= a or st >= b for a, b in busy.get(dkey, [])):
                    placed = (st, en)
                    free.remove((h, m))
                    break
            if not placed:
                continue
            st, en = placed
            busy.setdefault(dkey, []).append((st, en))
            minutes_day[dkey] = minutes_day.get(dkey, 0) + length
            plan = PLANS[cid]
            r = rng.random()
            outcome = "shipped" if r < plan["shipped"] else "stuck" if r < plan["shipped"] + plan["stuck"] else "progress"
            mid += 1
            data = {"id": f"rr_m{mid}", "champion_id": cid, "start_time": utc(st), "end_time": utc(en),
                    "duration_minutes": length, "planned_minutes": length, "outcome": outcome, "note": ""}
            if outcome == "stuck":
                data["blocker_note"] = "Lost the thread"
            if outcome == "shipped" and cid == "c_read":
                data["note"] = "Finished a chapter"
            if rng.random() < plan["stretch"] and cid in GOALS:
                data.update({"stretch": True, "stretch_goal": rng.choice(GOALS[cid]),
                             "stretch_result": "hit" if rng.random() < 0.55 else "missed"})
            add("match_finished", en, data)
        day += timedelta(days=1)

    text = "\n".join(base + [json.dumps(e, ensure_ascii=False) for e in out]) + "\n"
    LOG.write_text(text, encoding="utf-8")
    print(f"{len(base)} demo lines kept, {len(out)} added ({mid} matches)")
    return 0


if __name__ == "__main__":
    sys.exit(main())
