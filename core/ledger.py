"""
The LP ledger (sections 4, 4f, 4i, 4m, 4n, 4q).

Every LP and CP point is derived here from facts in the event log:
match times, outcomes, care actions, finished skill tree nodes, and Clash
results. Events never carry trusted point values. This keeps one rule set
for every device ("only the Mac app calculates LP"), and a rebuild always
gives the same result as if all events came from one device.

The ledger walks one timeline in local time:
  season starts -> carry-over LP and placements
  week closes   -> Balanced Week bonus
  matches       -> outcome LP, first win, caps, guards, placements, weekly goal bonus
  care actions  -> CP with the daily cap and the Recovery week multiplier
  nodes, Clash  -> node bonus, Clash Victory bonus

Output tables: lp_ledger, weeks, season_results, and the computed columns
in matches (lp_earned, is_win, lp_breakdown, guard) and care_actions (cp_earned).
"""

import json
import sqlite3
from collections import defaultdict
from dataclasses import dataclass, field
from datetime import date, datetime, time, timedelta
from typing import Any, Dict, List, Optional, Tuple

from core.clock import now_local, parse_local
from core.guards import is_in_sleep_window, parse_hhmm
from core.schedule import ScheduleHistory, plan_day, prefs_from
from core.scoring import load_rules
from core.seasons_calc import season_bounds, season_key, calculate_season_reset
from core.streaks import calculate_effective_weekly_goal, week_start_of

VITALITY_ID = "vitality"

# Legacy builds wrote bonuses as fake 10-minute matches. The ledger makes
# those bonuses from facts now, so the old rows are skipped.
LEGACY_BONUS_PREFIXES = ("node_bonus_", "balanced_bonus_", "clash_bonus_")


@dataclass
class WeekRecord:
    champion_id: str
    week_start: date
    goal: int
    frozen: bool
    wins: int = 0
    goal_met: bool = False
    met_at: Optional[str] = None


@dataclass
class LedgerResult:
    rows: List[Tuple] = field(default_factory=list)
    match_updates: List[Tuple] = field(default_factory=list)
    care_updates: List[Tuple] = field(default_factory=list)
    weeks: Dict[Tuple[str, date], WeekRecord] = field(default_factory=dict)
    season_results: Dict[Tuple[str, str], Dict[str, Any]] = field(default_factory=dict)
    created_weeks: Dict[str, date] = field(default_factory=dict)


def logical_day_of(local_dt: datetime, day_start_hour: int) -> date:
    return (local_dt - timedelta(hours=day_start_hour)).date()


def day_start_dt(d: date, day_start_hour: int) -> datetime:
    return datetime.combine(d, time(day_start_hour, 0))


class History:
    """Values of a key over time, for example a Champion's weekly goal."""

    def __init__(self):
        self.items: Dict[str, List[Tuple[datetime, Any]]] = defaultdict(list)

    def add(self, key: str, at: datetime, value: Any):
        self.items[key].append((at, value))

    def finish(self):
        for k in self.items:
            self.items[k].sort(key=lambda x: x[0])

    def value_at(self, key: str, at: datetime, default: Any = None, before_first: str = "first") -> Any:
        entries = self.items.get(key)
        if not entries:
            return default
        if at < entries[0][0] and before_first == "default":
            return default  # a setting changed later never rewrites the past
        value = entries[0][1]  # before the first change, use the first known value
        for when, v in entries:
            if when <= at:
                value = v
            else:
                break
        return value

    def any_between(self, key: str, start: datetime, end: datetime, predicate) -> bool:
        if predicate(self.value_at(key, start)):
            return True
        for when, v in self.items.get(key, []):
            if start <= when < end and predicate(v):
                return True
        return False


def _truthy(v: Any) -> bool:
    if isinstance(v, str):
        return v.strip().lower() in ("1", "true", "yes")
    return bool(v)


def compute_ledger(conn: sqlite3.Connection, today: Optional[date] = None,
                   now: Optional[datetime] = None) -> LedgerResult:
    """Pure computation: reads facts from the database, returns derived rows."""
    rules = load_rules()
    dsh = rules.get("day_start_hour", 4)
    if now is None:
        now = now_local()
    if today is None:
        today = logical_day_of(now, dsh)
    current_week = week_start_of(today)

    scoring = rules["scoring"]
    limits = rules["limits"]
    care_cfg = rules["care_points"]
    care_alias = rules.get("care_aliases", {})
    cap_exempt = set(rules.get("care_cap_exempt", ["weekly_checkup"]))
    min_win = rules["match"]["min_win_minutes"]
    balanced_min = rules["balance"]["balanced_week_min_cp_percent"]
    dl_cfg = rules.get("deadlines", {})

    res = LedgerResult()

    # ------------------------------------------------------------------ facts
    champs = {r["id"]: dict(r) for r in conn.execute("SELECT * FROM champions")}
    if not champs:
        return res

    hist: Dict[str, History] = defaultdict(History)
    for r in conn.execute("SELECT champion_id, key, value, effective_at FROM champion_history ORDER BY id"):
        at = parse_local(r["effective_at"])
        if at is not None:
            hist[r["champion_id"]].add(r["key"], at, r["value"])
    for cid, c in champs.items():
        h = hist[cid]
        created = parse_local(c["created_at"]) or now
        c["_created"] = created
        for key in ("weekly_goal", "mode", "is_benched", "is_retired"):
            if key not in h.items:
                h.add(key, created, c[key])
        h.finish()

    settings_hist = History()
    for r in conn.execute("SELECT key, value, effective_at FROM settings_history ORDER BY id"):
        at = parse_local(r["effective_at"])
        if at is not None:
            settings_hist.add(r["key"], at, r["value"])
    settings_hist.finish()

    busy = set()
    for r in conn.execute("SELECT date FROM busy_days"):
        try:
            busy.add(date.fromisoformat(r["date"]))
        except Exception:
            pass

    # Clash periods: freeze for the other Champions, 5 h focus limit,
    # then a 7-day Recovery week (2x CP, 50% goals).
    clash_periods: List[Tuple[str, date, date]] = []
    recovery_days = set()
    clash_finishes = []
    for r in conn.execute("SELECT * FROM clashes"):
        try:
            start = date.fromisoformat(r["start_date"][:10])
        except Exception:
            continue
        fin_local = parse_local(r["finished_at"]) if r["finished_at"] else None
        if fin_local is not None:
            end = logical_day_of(fin_local, dsh)
        else:
            try:
                end = min(date.fromisoformat(r["end_date"][:10]), today)
            except Exception:
                end = today
        clash_periods.append((r["champion_id"], start, end))
        if fin_local is not None:
            fin_day = logical_day_of(fin_local, dsh)
            for i in range(7):
                recovery_days.add(fin_day + timedelta(days=i))
            if r["is_victorious"]:
                clash_finishes.append((fin_local, dict(r)))

    def clash_on(d: date) -> bool:
        return any(s <= d <= e for _, s, e in clash_periods)

    def frozen_by_clash(cid: str, week: date) -> bool:
        wk_end = week + timedelta(days=6)
        for clash_cid, s, e in clash_periods:
            if clash_cid != cid and s <= wk_end and e >= week:
                return True
        return False

    def is_recovery_week(week: date) -> bool:
        # Any week that touches the 7 Recovery days gets 50% goals.
        return any(week + timedelta(days=i) in recovery_days for i in range(7))

    # ------------------------------------------------------------ week goals
    def week_record(cid: str, week: date) -> WeekRecord:
        key = (cid, week)
        if key in res.weeks:
            return res.weeks[key]
        c = champs[cid]
        h = hist[cid]
        ws = day_start_dt(week, dsh)
        we = ws + timedelta(days=7)
        created_day = logical_day_of(c["_created"], dsh)
        if week + timedelta(days=6) < created_day:
            # The Champion did not exist yet: this week never counts.
            rec = WeekRecord(cid, week, goal=0, frozen=True)
        elif cid == VITALITY_ID or c["is_vitality"]:
            rec = WeekRecord(cid, week, goal=1, frozen=False)
        else:
            frozen = (
                h.any_between("mode", ws, we, lambda v: str(v).lower() == "normal")
                or h.any_between("is_benched", ws, we, _truthy)
                or h.any_between("is_retired", ws, we, _truthy)
                or frozen_by_clash(cid, week)
            )
            try:
                base_goal = int(h.value_at("weekly_goal", max(ws, c["_created"]), c["weekly_goal"]) or 0)
            except (TypeError, ValueError):
                base_goal = 0  # a goal that is not a number counts as none (as Swift)
            free_days = sum(1 for i in range(7) if week + timedelta(days=i) not in busy)
            goal = 0 if frozen else calculate_effective_weekly_goal(
                base_goal, free_days=free_days, is_clash_recovery=is_recovery_week(week))
            rec = WeekRecord(cid, week, goal=goal, frozen=frozen or goal <= 0)
        res.weeks[key] = rec
        return rec

    # ------------------------------------------------------------- timeline
    timeline: List[Tuple[datetime, int, str, Any]] = []

    match_rows = [dict(r) for r in conn.execute("SELECT * FROM matches")]
    for m in match_rows:
        st = parse_local(m["start_time"])
        if st is None:
            continue
        timeline.append((st, 2, "match", m))

    care_rows = [dict(r) for r in conn.execute("SELECT * FROM care_actions")]
    for c in care_rows:
        at = parse_local(c["created_at"])
        if at is None:
            continue
        timeline.append((at, 2, "care", c))

    for n in conn.execute("SELECT * FROM tree_nodes WHERE state = 'done' AND done_at IS NOT NULL"):
        at = parse_local(n["done_at"])
        if at is not None:
            timeline.append((at, 2, "node", dict(n)))

    for fin_local, clash in clash_finishes:
        timeline.append((fin_local, 2, "clash", clash))

    # Earliest moment with any data decides the first week and season.
    starts = [c["_created"] for c in champs.values()] + [t[0] for t in timeline]
    first_moment = min(starts) if starts else now
    first_day = logical_day_of(first_moment, dsh)
    first_week = week_start_of(first_day)

    wk = first_week
    while wk < current_week:
        timeline.append((day_start_dt(wk + timedelta(days=7), dsh), 0, "week_close", wk))
        wk += timedelta(days=7)

    s_start, _ = season_bounds(first_day, rules)
    _, s_end = season_bounds(s_start, rules)
    nxt = s_end + timedelta(days=1)
    while nxt <= today:
        timeline.append((day_start_dt(nxt, dsh), 1, "season_start", nxt))
        _, s_end = season_bounds(nxt, rules)
        nxt = s_end + timedelta(days=1)

    timeline.sort(key=lambda x: (x[0], x[1]))

    # ---------------------------------------------------------------- state
    earned: Dict[Tuple[str, str], int] = defaultdict(int)
    carry: Dict[Tuple[str, str], int] = {}
    activity: Dict[Tuple[str, str], str] = {}
    placements_left: Dict[str, int] = defaultdict(int)
    benched_at_change: Dict[str, bool] = {}
    wins_day: Dict[Tuple[str, date], int] = defaultdict(int)
    focus_day: Dict[date, int] = defaultdict(int)
    cp_day: Dict[date, int] = defaultdict(int)
    lp_week: Dict[date, int] = defaultdict(int)
    cp_week: Dict[date, int] = defaultdict(int)
    end_streak: Dict[Tuple[str, str], int] = {}
    row_n = [0]

    def add_row(cid: str, source: str, points: int, day: date, ref: Optional[str], note: str = "",
                counts_as_earned: bool = True):
        row_n[0] += 1
        skey = season_key(day, rules)
        if counts_as_earned:
            earned[(cid, skey)] += points
        res.rows.append((f"L{row_n[0]:07d}", cid, source, int(points), day.isoformat(), skey, ref, note))

    def setting_at(key: str, at: datetime, default: Any) -> Any:
        v = settings_hist.value_at(key, at, None, before_first="default")
        return default if v in (None, "") else v

    sched_hist = ScheduleHistory(conn)

    def bedtime_on(day: date, at: datetime) -> str:
        """Bedtime for the night after `day`, from the schedule and settings as they were at `at`."""
        prefs = prefs_from(lambda k: setting_at(k, at, None), rules)
        return plan_day(day, sched_hist.entries_around(day, at), prefs)["bedtime"]

    def streak_before(cid: str, before_week: date) -> int:
        n = 0
        wk_ = before_week - timedelta(days=7)
        guard = 0
        while guard < 400:
            guard += 1
            rec = res.weeks.get((cid, wk_))
            if rec is None:
                if wk_ < first_week:
                    break
                rec = week_record(cid, wk_)
            if rec.frozen:
                wk_ -= timedelta(days=7)
                continue
            if rec.goal_met:
                n += 1
                wk_ -= timedelta(days=7)
            else:
                break
        return n

    def balanced(week: date) -> bool:
        tot = lp_week[week] + cp_week[week]
        return tot > 0 and cp_week[week] * 100.0 / tot >= balanced_min

    for at, _order, kind, item in timeline:
        if kind == "week_close":
            week = item
            is_bal = balanced(week)
            vit = week_record(VITALITY_ID, week) if VITALITY_ID in champs else None
            if vit is not None:
                vit.goal_met = is_bal
            if is_bal:
                bonus = scoring["balanced_week_bonus_lp"]
                for cid in champs:
                    if cid == VITALITY_ID:
                        continue
                    rec = res.weeks.get((cid, week))
                    if rec and rec.goal_met:
                        add_row(cid, "balanced_week", bonus, week + timedelta(days=6), None,
                                "Balanced Week")
            continue

        if kind == "season_start":
            new_day = item
            new_key = season_key(new_day, rules)
            prev_key = season_key(new_day - timedelta(days=1), rules)
            boundary_week = week_start_of(new_day)
            is_yearly = new_day.month == 1 and new_day.day == 1
            for cid, c in champs.items():
                if c["_created"] >= at:
                    continue
                h = hist[cid]
                if _truthy(h.value_at("is_retired", at, 0)):
                    continue
                final_prev = carry.get((cid, prev_key), 0) + earned.get((cid, prev_key), 0)
                # Activity: how many of the last 8 weeks (frozen weeks skipped) met the goal.
                # A week that crosses the boundary counts in the season where it started.
                last_week = week_start_of(new_day - timedelta(days=1))
                met = 0
                counted = 0
                wk_ = last_week
                guard = 0
                while counted < 8 and wk_ >= first_week and guard < 60:
                    guard += 1
                    rec = week_record(cid, wk_)
                    if not rec.frozen:
                        counted += 1
                        if rec.goal_met:
                            met += 1
                    wk_ -= timedelta(days=7)
                had_win = any(
                    week_record(cid, last_week - timedelta(days=7 * i)).wins > 0
                    for i in range(8) if last_week - timedelta(days=7 * i) >= first_week
                )
                end_streak[(cid, prev_key)] = streak_before(cid, week_start_of(new_day) + timedelta(days=7))
                benched_now = _truthy(h.value_at("is_benched", at, 0))
                is_normal = str(h.value_at("mode", at, "ranked")).lower() == "normal"
                if benched_now and not benched_at_change.get(cid, False):
                    # Bench freeze: keep the rank for 1 season change.
                    new_lp = final_prev
                    act = "bench_freeze"
                    placements = 0
                else:
                    reset = calculate_season_reset(
                        final_prev, met, is_normal_mode=is_normal, had_win_in_last_8_weeks=had_win,
                        is_yearly_reset=is_yearly, rules=rules)
                    new_lp = reset.new_season_lp
                    act = reset.activity_level
                    placements = reset.placements_remaining if cid != VITALITY_ID else 0
                benched_at_change[cid] = benched_now
                carry[(cid, new_key)] = new_lp
                activity[(cid, new_key)] = act
                placements_left[cid] = placements
                if new_lp:
                    add_row(cid, "season_carry", new_lp, new_day, None, f"Carry-over from {prev_key}",
                            counts_as_earned=False)
            continue

        day = logical_day_of(at, dsh)
        week = week_start_of(day)

        if kind == "match":
            m = item
            cid = m["champion_id"]
            breakdown: Dict[str, Any] = {}
            guard_name = None
            lp = 0
            mid = str(m["id"])
            if cid not in champs or champs[cid]["is_vitality"] or mid.startswith(LEGACY_BONUS_PREFIXES):
                res.match_updates.append((0, 0, json.dumps({"skipped": True}), "not_counted", m["id"]))
                continue
            duration = int(m["duration_minutes"] or 0)
            outcome = (m["outcome"] or "progress").lower()
            is_win = duration >= min_win and outcome != "abandoned"
            if not is_win:
                res.match_updates.append((0, 0, json.dumps({"abandoned": True}), "abandoned", m["id"]))
                continue

            n_before = wins_day[(cid, day)]
            base = scoring["outcome_lp"].get(outcome, scoring["outcome_lp"]["progress"])
            first_bonus = scoring["first_win_of_day_bonus_lp"] if n_before == 0 else 0
            limit_h = limits["daily_focus_hours_limit_clash"] if clash_on(day) else limits["daily_focus_hours_limit"]
            bedtime = bedtime_on(day, at)

            if n_before >= limits["max_daily_lp_wins_per_champion"]:
                guard_name = "daily_cap"
            elif focus_day[day] >= int(limit_h * 60):
                guard_name = "focus_limit"
            elif is_in_sleep_window(at, bedtime):
                guard_name = "sleep_window"

            if guard_name is None:
                lp = base + first_bonus
                breakdown = {"base": base, "first_win": first_bonus}
                if outcome == "shipped":
                    breakdown["shipped_bonus"] = scoring.get("shipped_bonus_lp", 15)
                if placements_left[cid] > 0:
                    mult = scoring["placements_multiplier"]
                    extra = int(lp * mult) - lp
                    lp += extra
                    placements_left[cid] -= 1
                    breakdown["placement"] = extra
            else:
                breakdown = {"guard": guard_name}

            wins_day[(cid, day)] += 1
            focus_day[day] += duration
            add_row(cid, "match", lp, day, m["id"], outcome)
            lp_week[week] += lp

            rec = week_record(cid, week)
            rec.wins += 1
            if not rec.frozen and not rec.goal_met and rec.goal > 0 and rec.wins >= rec.goal:
                rec.goal_met = True
                rec.met_at = m["id"]
                bonus = scoring["weekly_goal_met_bonus_lp"]
                add_row(cid, "weekly_goal", bonus, day, m["id"], "Weekly goal met")
                lp_week[week] += bonus
                breakdown["weekly_goal"] = bonus

            res.match_updates.append((lp, 1, json.dumps(breakdown), guard_name, m["id"]))
            continue

        if kind == "care":
            c = item
            action = c["action_type"]
            key = care_alias.get(action, action)
            if key in care_cfg:
                base_cp = int(care_cfg[key])
            else:
                base_cp = int(c.get("base_cp") or 0)
            if key == "shutdown_note":
                bh, bm = parse_hhmm(bedtime_on(day, at), (23, 0))
                # "Shutdown note done before the cutoff": the cutoff is bedtime.
                t = (at.hour * 60 + at.minute - dsh * 60) % 1440
                b = (bh * 60 + bm - dsh * 60) % 1440
                if t > b:
                    base_cp = 0
            mult = dl_cfg.get("recovery_cp_multiplier", 2.0) if day in recovery_days else 1.0
            pts = int(round(base_cp * mult))
            if key in cap_exempt:
                award = pts
            else:
                award = max(0, min(pts, limits["max_daily_cp"] - cp_day[day]))
                cp_day[day] += award
            cp_week[week] += award
            if VITALITY_ID in champs:
                add_row(VITALITY_ID, "care", award, day, c["id"], key)
                rec = week_record(VITALITY_ID, week)
                rec.wins += 1
            res.care_updates.append((award, c["id"]))
            continue

        if kind == "node":
            n = item
            if n["champion_id"] in champs:
                add_row(n["champion_id"], "node", scoring["node_completed_bonus_lp"], day, n["id"],
                        n["title"])
                lp_week[week] += scoring["node_completed_bonus_lp"]
            continue

        if kind == "clash":
            clash = item
            if clash["champion_id"] in champs:
                add_row(clash["champion_id"], "clash_victory", scoring["clash_victory_bonus_lp"], day,
                        clash["id"], "Clash Victory")
                lp_week[week] += scoring["clash_victory_bonus_lp"]
            continue

    # ------------------------------------------------- weeks up to this week
    for cid, c in champs.items():
        created_week = week_start_of(logical_day_of(c["_created"], dsh))
        res.created_weeks[cid] = created_week
        wk_ = max(created_week, first_week)
        while wk_ <= current_week:
            rec = week_record(cid, wk_)
            if cid == VITALITY_ID and wk_ == current_week:
                rec.goal_met = balanced(wk_)
            wk_ += timedelta(days=7)

    # Season results for the current season and every season with data.
    cur_key = season_key(today, rules)
    keys = set(k for (_, k) in earned.keys()) | set(k for (_, k) in carry.keys()) | {cur_key}
    for cid in champs:
        for skey in keys:
            c_lp = carry.get((cid, skey), 0)
            e_lp = earned.get((cid, skey), 0)
            if skey != cur_key and c_lp == 0 and e_lp == 0:
                continue
            res.season_results[(cid, skey)] = {
                "carry_lp": c_lp,
                "earned_lp": e_lp,
                "final_lp": c_lp + e_lp,
                "activity": activity.get((cid, skey)),
                "placements_left": placements_left.get(cid, 0) if skey == cur_key else 0,
                "end_streak": end_streak.get((cid, skey)),
            }
    return res


def recompute_ledger(conn: sqlite3.Connection, today: Optional[date] = None,
                     now: Optional[datetime] = None) -> LedgerResult:
    """Compute the ledger and write it into the derived tables."""
    result = compute_ledger(conn, today=today, now=now)
    rules = load_rules()
    dsh = rules.get("day_start_hour", 4)
    if now is None:
        now = now_local()
    if today is None:
        today = logical_day_of(now, dsh)
    current_week = week_start_of(today)

    with conn:
        conn.execute("DELETE FROM lp_ledger")
        conn.execute("DELETE FROM weeks")
        conn.execute("DELETE FROM season_results")
        if result.rows:
            conn.executemany(
                "INSERT INTO lp_ledger (id, champion_id, source, points, local_day, season_key, ref_id, note) "
                "VALUES (?, ?, ?, ?, ?, ?, ?, ?)", result.rows)
        if result.match_updates:
            conn.executemany(
                "UPDATE matches SET lp_earned = ?, is_win = ?, lp_breakdown = ?, guard = ? WHERE id = ?",
                result.match_updates)
        if result.care_updates:
            conn.executemany("UPDATE care_actions SET cp_earned = ? WHERE id = ?", result.care_updates)
        conn.executemany(
            "INSERT INTO weeks (champion_id, week_start, goal, wins, goal_met, frozen, in_progress) "
            "VALUES (?, ?, ?, ?, ?, ?, ?)",
            [(r.champion_id, r.week_start.isoformat(), r.goal, r.wins, int(r.goal_met), int(r.frozen),
              int(r.week_start == current_week)) for r in result.weeks.values()
             if not (r.goal == 0 and r.frozen and r.wins == 0 and r.week_start < current_week
                     and r.champion_id in result.created_weeks
                     and r.week_start < result.created_weeks[r.champion_id])])
        conn.executemany(
            "INSERT INTO season_results (champion_id, season_key, carry_lp, earned_lp, final_lp, activity, "
            "placements_left, end_streak) VALUES (?, ?, ?, ?, ?, ?, ?, ?)",
            [(cid, skey, v["carry_lp"], v["earned_lp"], v["final_lp"], v["activity"], v["placements_left"],
              v["end_streak"]) for (cid, skey), v in result.season_results.items()])
        conn.execute("INSERT OR REPLACE INTO meta (key, value) VALUES ('ledger_day', ?)", (today.isoformat(),))
    return result
