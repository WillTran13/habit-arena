"""
Season content for the campaign of Vael (2027-2036), read from content/.

The content is data, not code. Each season is one sealed file (gzip + base64)
so that opening the repo does not spoil it. The server never sends a season
before its time:
  sealed   -> only its key and start date (a locked card)
  teaser   -> name, tagline, and colors, from teaser_days before it starts
  current  -> the full season, with chapters and weekly whispers up to the current week
  past     -> the full season, all chapters, the epilogue, and the tier gift
World lore opens the same way: a Legend's first bio paragraph when you meet them, the rest
after their season; history and factions marked "from" a season open when it starts.

Editing: python3 tools/content.py open 2027-S1  (writes content/_open/, ignored by git)
         python3 tools/content.py seal 2027-S1  (seals it back)
         python3 tools/content.py check          (validates every file)
"""
import base64
import gzip
import json
import re
from datetime import date, timedelta
from pathlib import Path
from typing import Any, Dict, List, Optional

from core.scoring import rules_readonly
from core.seasons_calc import season_bounds, season_key, season_start_for_key, season_week_number

CONTENT_DIR = Path(__file__).resolve().parent.parent / "content"
SEAL_HEADER = "HABIT-ARENA SEALED v1"

KINDS = {"rite", "voyage", "bloom"}
MECHANICS = {"vigil", "waystones", "lanterns", "islands", "parade", "forge", "silence", "night_market", "echoes",
             "hearth", "homecoming", "relics", "procession", "feast", "field_bells", "archive", "undercroft",
             "moth_light", "council", "kites", "wayfinding", "salvage", "storm_weeks", "masks", "one_cup",
             "stories", "reliefs", "blossom", "final_vigil", "summit"}
RULES = {"none", "prime_lp_pct", "focus_depth", "variety_cp_pct", "rest_cp_bonus", "comeback_lp_pct"}
TOWER_ELEMENTS = {"stepped_border", "light_slits", "carved_relief", "iron_frame", "gold_rule"}
COLOR_KEYS = ["bg", "surface", "raised", "line", "text", "muted", "primary", "accent", "accent2"]

# The campaign is inspired by real places and stories but never names them.
# Line drawings the app can draw for world projects (apple/HabitArena/Art/ProjectMotifs.swift).
PROJECT_ART = {"lamp", "anvil", "bell", "cairn", "well", "arcade", "lantern", "boat", "bridge", "beacon", "loom", "pier",
               "drum", "coral", "stilthouse", "stall", "sign", "stairs", "logs", "sled", "hall", "trough", "tower", "table",
               "oven", "windmill", "book", "dome", "bench", "house", "kite", "tent", "starmap", "lighthouse", "wall", "mask",
               "cup", "pavilion", "fountain", "tree", "gate", "charm", "shrine"}

BANNED = ["vietnam", "viet", "japan", "japanese", "china", "chinese", "greek", "greece", "spain", "spanish",
          "arrakis", "arrakeen", "blasphemous", "odyssey", "odysseus", "penelope", "ithaca", "athens",
          "parthenon", "miami", "venice", "venetian", "mongol", "mongolian", "polynesia", "polynesian", "hawaii",
          "persia", "persian", "arab", "arabic", "andalusia", "provence", "tuscany", "nordic", "viking",
          "scandinavia", "caribbean", "brazil", "hong kong", "tokyo", "kyoto", "saigon", "hanoi", "mekong",
          "tet", "sakura", "egypt", "alexandria", "seville", "mesopotamia", "ziggurat", "cornwall", "scotland",
          "gondola", "mid-autumn", "lunar new year", "christian", "catholic", "islam", "buddha", "buddhist", "hindu"]


def campaign_today() -> date:
    """Today's logical day for the campaign. In dev mode, HABIT_ARENA_CAMPAIGN_DATE can stand in for it."""
    import os
    from core.streaks import to_logical_day
    from core.clock import now_utc
    if os.environ.get("HABIT_ARENA_DEV") == "1" and os.environ.get("HABIT_ARENA_CAMPAIGN_DATE"):
        return date.fromisoformat(os.environ["HABIT_ARENA_CAMPAIGN_DATE"])
    return to_logical_day(now_utc())


# ── Sealing ─────────────────────────────────────────────────────────────────
def seal_text(obj: Dict[str, Any], label: str) -> str:
    raw = gzip.compress(json.dumps(obj, ensure_ascii=False, indent=1).encode(), mtime=0)
    b = base64.b64encode(raw).decode()
    return f"{SEAL_HEADER} | {label} | do not open: no spoilers\n" + "\n".join(b[i:i + 76] for i in range(0, len(b), 76)) + "\n"


def unseal_text(text: str) -> Dict[str, Any]:
    lines = text.strip().splitlines()
    if not lines or not lines[0].startswith(SEAL_HEADER):
        raise ValueError("not a sealed content file")
    return json.loads(gzip.decompress(base64.b64decode("".join(lines[1:]))).decode())


# ── Loading ─────────────────────────────────────────────────────────────────
_CACHE: Dict[str, Any] = {}


def _read(rel: str, root: Path) -> Dict[str, Any]:
    path = root / rel
    key = f"{path}:{path.stat().st_mtime}"
    if key not in _CACHE:
        _CACHE[key] = unseal_text(path.read_text())
    return _CACHE[key]


def manifest(root: Path = CONTENT_DIR) -> Dict[str, Any]:
    p = root / "manifest.json"
    return json.loads(p.read_text()) if p.exists() else {"seasons": []}


def world(root: Path = CONTENT_DIR) -> Dict[str, Any]:
    m = manifest(root)
    return _read(m["world"], root) if m.get("world") else {}


def season(key: str, root: Path = CONTENT_DIR) -> Optional[Dict[str, Any]]:
    entry = next((e for e in manifest(root)["seasons"] if e["key"] == key), None)
    return _read(entry["file"], root) if entry else None


def season_dates(key: str, rules: Optional[Dict[str, Any]] = None) -> Dict[str, date]:
    start = season_start_for_key(key, rules)
    end = season_bounds(start, rules)[1]
    return {"start": start, "end": end}


def stage(key: str, today: date, rules: Optional[Dict[str, Any]] = None) -> str:
    rules = rules or rules_readonly()
    d = season_dates(key, rules)
    teaser = d["start"] - timedelta(days=int(rules["campaign"]["teaser_days"]))
    if today > d["end"]:
        return "past"
    if today >= d["start"]:
        return "current"
    if today >= teaser:
        return "teaser"
    return "sealed"


# ── What the app may see ────────────────────────────────────────────────────
def _names(w: Dict[str, Any]):
    return ({r["id"]: r for r in w.get("regions", [])}, {x["id"]: x for x in w.get("legends", [])})


def _started(key: Optional[str], today: date, rules: Dict[str, Any]) -> bool:
    """True when the season named by key has started (no key: always)."""
    return not key or today >= season_dates(key, rules)["start"]


def _ended(key: str, today: date, rules: Dict[str, Any]) -> bool:
    return today > season_dates(key, rules)["end"]


def _full(s: Dict[str, Any], w: Dict[str, Any], week: Optional[int], rules: Dict[str, Any]) -> Dict[str, Any]:
    """A season as the app may show it. week=None means the season is over: show everything."""
    regions, legends = _names(w)
    over = week is None
    out = {k: v for k, v in s.items() if k not in ("chapters", "sound", "whispers", "epilogue", "gift")}
    out["region"] = {k: regions[s["region"]].get(k) for k in ("id", "name", "look", "feeling", "lore", "saying")}
    lg = legends[s["legend"]]
    out["legend"] = {k: lg.get(k) for k in ("id", "name", "title", "region", "about")}
    out["cameos"] = [{"id": c, "name": legends[c]["name"], "title": legends[c]["title"]} for c in s.get("cameos", [])]
    chapters = s.get("chapters", [])
    out["chapters"] = [c for c in chapters if over or c["unlock_week"] <= week]
    out["chapters_locked"] = len(chapters) - len(out["chapters"])
    whispers = s.get("whispers", [])
    out["whispers"] = whispers if over else whispers[:max(0, min(week, len(whispers)))]
    out["whisper"] = (whispers[-1] if over else whispers[min(week, len(whispers)) - 1]) if whispers else None
    if over:  # the ending and the gift wait until the season is done
        out["epilogue"], out["gift"] = s.get("epilogue"), s.get("gift")
    d = season_dates(s["key"], rules)
    out["starts"], out["ends"] = d["start"].isoformat(), d["end"].isoformat()
    return out


def _legend_view(lg: Dict[str, Any], today: date, rules: Dict[str, Any]) -> Dict[str, Any]:
    """First bio paragraph when met; the rest after their season, or when secret_until starts."""
    bio = lg.get("bio", [])
    secret = lg.get("secret_until")
    open_all = _started(secret, today, rules) if secret else _ended(lg["debut"], today, rules)
    out = {k: lg.get(k) for k in ("id", "name", "title", "region", "debut", "about", "quotes")}
    out["bio"] = bio if open_all else bio[:1]
    out["verse"] = lg.get("verse") if open_all else None
    out["ties"] = lg.get("ties") if open_all else []
    return out


def campaign(today: date, root: Path = CONTENT_DIR, rules: Optional[Dict[str, Any]] = None) -> Dict[str, Any]:
    """Everything the app may show today, and nothing more."""
    rules = rules or rules_readonly()
    m = manifest(root)
    if not m.get("seasons"):
        return {"available": False}
    w = world(root)
    current = teaser = None
    past, locked = [], []
    for e in m["seasons"]:
        st = stage(e["key"], today, rules)
        d = season_dates(e["key"], rules)
        if st == "sealed":
            locked.append({"key": e["key"], "saga": e["saga"], "starts": d["start"].isoformat()})
            continue
        s = season(e["key"], root)
        if st == "past":
            past.append(_full(s, w, None, rules))
        elif st == "current":
            current = _full(s, w, season_week_number(today, rules), rules)
            current["week"] = season_week_number(today, rules)
        elif st == "teaser":
            teaser = {"key": s["key"], "saga": s["saga"], "name": s["name"], "tagline": s["tagline"], "kind": s["kind"],
                      "starts": d["start"].isoformat(), "days_left": (d["start"] - today).days,
                      "theme": {"mode": s["theme"]["mode"], "colors": s["theme"]["colors"]}}
    seen = past + ([current] if current else [])
    # A guest you have not met yet stays unnamed until the season it appears in is over.
    met = {x["legend"]["id"] for x in past} | {c["id"] for x in past for c in x["cameos"]}
    if current:
        debuted = {lg["id"] for lg in w.get("legends", []) if lg["debut"] <= current["key"]}
        current["cameos"] = [c for c in current["cameos"] if c["id"] in met or c["id"] in debuted]
    shown_legends = {x["legend"]["id"] for x in seen} | {c["id"] for x in seen for c in x["cameos"]}
    regions, legends = _names(w)
    saga_no = current["saga"] if current else (past[-1]["saga"] if past else 0)
    wd = w["world"]
    if teaser:
        teaser["hook"] = (season(teaser["key"], root).get("invocation") or {}).get("lines", [""])[0]
    lore = {}
    if seen:
        lore = {
            "creation": wd.get("creation"),
            "history": [h for h in wd.get("history", []) if _started(h.get("from"), today, rules)],
            "stair": [t for t in wd.get("stair", []) if t["tier"] <= saga_no],
            "bell": wd.get("bell"), "undertow": wd.get("undertow"),
            "factions": [f for f in wd.get("factions", []) if _started(f.get("from"), today, rules)],
            "sayings": wd.get("sayings", []),
        }
    return {
        "available": True,
        "today": today.isoformat(),
        "world": {"name": wd["name"] if seen or teaser else None,
                  "premise": wd["premise"] if seen else [],
                  "rule_of_tone": wd["rule_of_tone"] if seen else None,
                  "terms": wd["terms"] if seen else {},
                  "lore": lore,
                  "legends": [_legend_view(legends[i], today, rules) for i in legends if i in shown_legends],
                  "regions": [regions[i] for i in regions if any(x["region"]["id"] == i for x in seen)]},
        "saga": next((dict(sg) for sg in w.get("sagas", []) if sg["saga"] == saga_no), None),
        "current": current, "teaser": teaser, "past": past, "locked": locked,
    }


# ── Checks (used by tests and tools/content.py check) ───────────────────────
def _lum(hex_color: str) -> float:
    h = hex_color.lstrip("#")
    def ch(c):
        c = int(c, 16) / 255
        return c / 12.92 if c <= 0.03928 else ((c + 0.055) / 1.055) ** 2.4
    r, g, b = (ch(h[i:i + 2]) for i in (0, 2, 4))
    return 0.2126 * r + 0.7152 * g + 0.0722 * b


def contrast(a: str, b: str) -> float:
    la, lb = sorted((_lum(a), _lum(b)), reverse=True)
    return (la + 0.05) / (lb + 0.05)


def _strings(obj) -> List[str]:
    if isinstance(obj, str):
        return [obj]
    if isinstance(obj, dict):
        return [s for v in obj.values() for s in _strings(v)]
    if isinstance(obj, list):
        return [s for v in obj for s in _strings(v)]
    return []


def check_all(root: Path = CONTENT_DIR, rules: Optional[Dict[str, Any]] = None) -> List[str]:
    """Return a list of problems. Empty means every content file is valid."""
    rules = rules or rules_readonly()
    problems: List[str] = []
    m = manifest(root)
    w = world(root)
    regions, legends = _names(w)
    keys = [e["key"] for e in m["seasons"]]
    seasons = [season(k, root) for k in keys]
    texts = _strings(w) + [t for s in seasons for t in _strings(s)]
    for word in BANNED:
        pat = re.compile(rf"\b{re.escape(word)}\b", re.I)
        hits = [t for t in texts if pat.search(t)]
        if hits:
            problems.append(f"names a real place, culture, or source: '{word}' in: {hits[0][:60]}")
    # Seasons follow each other with no gap, three per year.
    for a, b in zip(keys, keys[1:]):
        if season_key(season_dates(a, rules)["end"] + timedelta(days=1), rules) != b:
            problems.append(f"{b} does not follow {a}")
    max_pct = rules["campaign"]["max_rule_pct"]
    weeks = rules["campaign"]["chapter_weeks"]
    for s in seasons:
        k = s["key"]
        if s["kind"] not in KINDS:
            problems.append(f"{k}: kind {s['kind']}")
        if s["region"] not in regions:
            problems.append(f"{k}: unknown region {s['region']}")
        for lid in [s["legend"]] + s.get("cameos", []):
            if lid not in legends:
                problems.append(f"{k}: unknown legend {lid}")
        if legends.get(s["legend"], {}).get("debut") != k:
            problems.append(f"{k}: legend {s['legend']} should debut here")
        if s["mechanic"]["kind"] not in MECHANICS:
            problems.append(f"{k}: mechanic {s['mechanic']['kind']}")
        if s["rule"]["kind"] not in RULES or abs(s["rule"].get("value", 0)) > max_pct:
            problems.append(f"{k}: rule {s['rule']}")
        if [c["unlock_week"] for c in s["chapters"]] != weeks:
            problems.append(f"{k}: chapters must unlock on weeks {weeks}")
        for c in s["chapters"]:
            if c.get("draft") or len(c.get("text", "").split()) < 60:
                problems.append(f"{k}: chapter {c['n']} needs full text")
        if len(s.get("whispers", [])) != 17 or any(not x.strip() for x in s.get("whispers", [])):
            problems.append(f"{k}: needs 17 weekly whispers")
        for part in ("invocation", "epilogue"):
            if len((s.get(part) or {}).get("lines", [])) < 4 or not (s.get(part) or {}).get("title"):
                problems.append(f"{k}: {part} needs a title and at least 4 lines")
        for part in ("mechanic", "event", "finale"):
            if not s[part].get("lore"):
                problems.append(f"{k}: {part} needs lore")
        if set((s["rewards"].get("flavor") or {})) != {"title", "crest", "border"}:
            problems.append(f"{k}: rewards need flavor for title, crest, and border")
        if not (s.get("gift") or {}).get("name"):
            problems.append(f"{k}: needs a tier gift")

        th = s["theme"]
        c = th["colors"]
        if set(c) != set(COLOR_KEYS):
            problems.append(f"{k}: theme colors {sorted(c)}")
            continue
        if th["mode"] not in ("dark", "light"):
            problems.append(f"{k}: theme mode")
        for name, need in (("text", 7.0), ("muted", 4.5), ("primary", 3.0)):
            for bg in ("bg", "surface"):
                r = contrast(c[name], c[bg])
                if r < need:
                    problems.append(f"{k}: {name} on {bg} contrast {r:.2f} < {need}")
        if not set(th["tower_elements"]) <= TOWER_ELEMENTS:
            problems.append(f"{k}: tower elements {th['tower_elements']}")
        if s["kind"] == "rite" and set(th["tower_elements"]) != TOWER_ELEMENTS:
            problems.append(f"{k}: a Rite season keeps every tower element")
    wd = w["world"]
    if len(wd.get("stair", [])) != 10 or not wd.get("creation") or not wd.get("history"):
        problems.append("world: needs the creation verse, the history, and ten tiers")
    project_ids = []
    for r in regions.values():
        if not r.get("lore") or not r.get("saying"):
            problems.append(f"region {r['id']}: needs lore and a saying")
        # World projects (Revision 5, E2): one small, one medium, one large in every region.
        ps = r.get("projects", [])
        if sorted(p.get("size") for p in ps) != ["large", "medium", "small"]:
            problems.append(f"region {r['id']}: needs one small, one medium, and one large project")
        for p in ps:
            project_ids.append(p.get("id"))
            if not (p.get("id") and p.get("name") and p.get("about") and p.get("built")):
                problems.append(f"project in {r['id']}: needs an id, a name, about, and built")
            if p.get("size") not in rules["shop"]["project_costs"]:
                problems.append(f"project {p.get('id')}: unknown size")
            if p.get("art") not in PROJECT_ART:
                problems.append(f"project {p.get('id')}: unknown art '{p.get('art')}'")
    if len(project_ids) != len(set(project_ids)):
        problems.append("world: two projects share an id")
    for lg in legends.values():
        if len(lg.get("bio", [])) < 2 or len(lg.get("quotes", [])) < 3 or not (lg.get("verse") or {}).get("lines"):
            problems.append(f"legend {lg['id']}: needs a bio, quotes, and a verse")
        if lg.get("secret_until") and lg["secret_until"] not in keys:
            problems.append(f"legend {lg['id']}: unknown secret_until")
    for item in wd.get("history", []) + wd.get("factions", []):
        if item.get("from") and item["from"] not in keys:
            problems.append(f"world: unknown season {item['from']}")
    for year in sorted({s["saga"] for s in seasons}):

        kinds = sorted(s["kind"] for s in seasons if s["saga"] == year)
        if kinds != ["bloom", "rite", "voyage"]:
            problems.append(f"year {year}: needs one rite, one voyage, one bloom, has {kinds}")
    blooms = [s for s in seasons if s["kind"] == "bloom"]
    if not any(b["theme"]["break_out"] for b in blooms) or all(b["theme"]["break_out"] for b in blooms):
        problems.append("Bloom seasons must mix: some break out of the tower look, some keep parts of it")
    return problems
