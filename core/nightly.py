"""
The nightly check (section 4t item 7; November 23, 2026, at Will's request).

Once a night, with or without an app open, one job makes sure every copy is current:

  data    the event files go to the private data repo (core/history.py), and the push works
  drill   the copies are restored into throwaway folders and give the live numbers
          (core/recovery.py)
  backup  the newest iCloud backup is not far behind a log that changed (core/backup.py;
          the app that writes your data makes the backups while it runs)
  code    commits that are not on GitHub yet are pushed. Never forced. Work you did not
          commit is counted and left alone.

It runs from the same macOS launch agent as the daily history copy did (the Mac app's
"Copy now" button starts it too). The result is saved next to the data in nightly.json,
and Settings shows it. It never deletes anything, never asks for a password, and never
shows an alert.
"""

import json
import os
import subprocess
from datetime import datetime, timedelta
from pathlib import Path
from typing import Any, Callable, Dict, List, Optional

from core import backup, history, paths
from core.clock import now_utc

ROOT = Path(__file__).resolve().parent.parent
DEFAULTS = {"hour": 3, "minute": 30, "backup_stale_hours": 36, "push_code": True}


def _cfg() -> Dict[str, Any]:
    from core.scoring import rules_readonly
    return {**DEFAULTS, **rules_readonly().get("backup", {}).get("nightly", {})}


def status_file() -> Path:
    """Next to the event folder, like drill.json."""
    return paths.location("events").parent / "nightly.json"


def last_run() -> Optional[Dict[str, Any]]:
    try:
        return json.loads(status_file().read_text(encoding="utf-8"))
    except (OSError, ValueError):
        return None


def _step(name: str, ok: Optional[bool], detail: str, **more) -> Dict[str, Any]:
    """ok: True = current, False = needs you, None = nothing to check."""
    return {"step": name, "ok": ok, "detail": detail, **more}


# ── 1. The event files, off this Mac ───────────────────────────────────────
def data_step() -> Dict[str, Any]:
    if not history.is_configured():
        return _step("data", False, "The daily history copy is not set up. In Terminal: "
                                    "python3 tools/history.py setup --remote <your habit-arena-data URL>")
    res = history.snapshot()
    events = res.get("events")
    if res.get("pushed") is True:
        return _step("data", True, f"{events} events are in your private data repo on GitHub.", events=events)
    if res.get("pushed") is None and res.get("ok"):
        return _step("data", False, "The history copy has no GitHub repo to push to, so it only lives on this Mac. "
                                    "Run tools/history.py setup with your habit-arena-data URL.", events=events)
    return _step("data", False, f"The event files are copied here, but the push to GitHub failed: {res.get('error')}. "
                                "Check your Git login (gh auth status).", events=events)


# ── 2. The copies restore to the live numbers ──────────────────────────────
def drill_step() -> Dict[str, Any]:
    from core.recovery import run_drill
    res = run_drill(push_history=False)   # the data step just pushed
    bad = [c for c in res.get("checks", []) if c.get("ok") is False]
    if bad:
        return _step("drill", False, "; ".join(f"{c['copy']}: {c['detail']}" for c in bad) + ". See docs/RECOVERY.md.")
    checked = [c["copy"] for c in res.get("checks", []) if c.get("ok")]
    if not checked:
        return _step("drill", None, "No copy to restore yet.")
    return _step("drill", True, "Restored and checked against the live log: " + ", ".join(checked) + ".")


# ── 3. The iCloud backups keep up ──────────────────────────────────────────
def backup_step(cfg: Optional[Dict[str, Any]] = None) -> Dict[str, Any]:
    cfg = cfg or _cfg()
    e_dir = paths.events_dir()
    if not any(size for size in backup._log_sizes(e_dir).values()):
        return _step("backup", None, "Nothing is logged yet.")
    made = [at for at in (backup._stamp(f.name) for f in paths.backups_dir().glob("backup_*.json")) if at is not None]
    if not made:
        return _step("backup", False, "There is no backup yet. Open the Mac app: it makes one when it starts.")
    newest = max(made)
    hours = max(0.0, (datetime.now() - newest).total_seconds() / 3600)
    when = newest.strftime("%Y-%m-%d %H:%M")
    if backup._log_changed(e_dir, None) and timedelta(hours=hours) > timedelta(hours=int(cfg["backup_stale_hours"])):
        return _step("backup", False, f"The newest backup is from {when} and the log changed since. "
                                      "Open the Mac app: it makes a backup when it starts.", newest=when)
    return _step("backup", True, f"The newest backup is from {when}.", newest=when)


# ── 4. The code, on GitHub ─────────────────────────────────────────────────
def _git(root: Path, *args: str, timeout: int = 30) -> subprocess.CompletedProcess:
    env = dict(os.environ, GIT_TERMINAL_PROMPT="0", GIT_ASKPASS="echo")   # never wait for a password
    return subprocess.run(["git", *args], cwd=str(root), capture_output=True, text=True, timeout=timeout, env=env)


def code_step(root: Optional[Path] = None, cfg: Optional[Dict[str, Any]] = None) -> Dict[str, Any]:
    cfg = cfg if cfg is not None else _cfg()
    root = Path(root or ROOT)
    if not cfg.get("push_code", True):
        return _step("code", None, "The code push is turned off (backup.nightly.push_code).", pushed=0)
    top = _git(root, "rev-parse", "--show-toplevel")
    if top.returncode != 0 or Path(top.stdout.strip()).resolve() != root.resolve():
        return _step("code", None, "The code folder is not a Git repository.", pushed=0)
    upstream = _git(root, "rev-parse", "--abbrev-ref", "--symbolic-full-name", "@{u}")
    if upstream.returncode != 0:
        return _step("code", None, "This branch has no branch on GitHub to push to.", pushed=0)
    dirty = sum(1 for line in _git(root, "status", "--porcelain").stdout.splitlines() if line.strip())
    note = f" {dirty} file(s) are changed but not committed; a push sends only commits." if dirty else ""
    count = _git(root, "rev-list", "--count", "@{u}..HEAD")
    ahead = int(count.stdout.strip() or 0) if count.returncode == 0 else 0
    if not ahead:
        return _step("code", True, "The code on GitHub is current." + note, pushed=0, uncommitted=dirty)
    push = _git(root, "push", "-q", timeout=120)   # a plain push: Git refuses anything that would rewrite GitHub
    if push.returncode != 0:
        why = (push.stderr or push.stdout).strip().splitlines()
        return _step("code", False, f"{ahead} commit(s) are not on GitHub: the push failed"
                                    + (f" ({why[-1][:200]})" if why else "") + "." + note, pushed=0, uncommitted=dirty)
    return _step("code", True, f"Pushed {ahead} commit(s) to GitHub." + note, pushed=ahead, uncommitted=dirty)


# ── The whole run ──────────────────────────────────────────────────────────
def run(code_root: Optional[Path] = None) -> Dict[str, Any]:
    """Every step runs, even when an earlier one breaks. Safe to run any time."""
    steps: List[Dict[str, Any]] = []
    jobs: List[tuple] = [("data", lambda: data_step()), ("drill", lambda: drill_step()),
                         ("backup", lambda: backup_step()), ("code", lambda: code_step(code_root))]
    for name, job in jobs:
        try:
            steps.append(job())
        except Exception as err:   # one broken check must not hide the others
            steps.append(_step(name, False, f"This check could not run: {err}"))
    result = {"at": now_utc().isoformat(), "ok": all(s["ok"] is not False for s in steps),
              "steps": steps, "problems": [s["detail"] for s in steps if s["ok"] is False]}
    try:
        status_file().write_text(json.dumps(result, indent=2) + "\n", encoding="utf-8")
    except OSError:
        pass
    return result


# ── The macOS launch agent (the same one as the daily history copy) ────────
def agent_plist(python: str, code_root: Path) -> Dict[str, Any]:
    cfg = _cfg()
    plist = history.agent_plist(python, code_root)
    plist["ProgramArguments"] = [python, str(code_root / "tools" / "nightly.py"), "run"]
    plist["StartCalendarInterval"] = {"Hour": int(cfg["hour"]), "Minute": int(cfg["minute"])}   # a missed run happens at wake
    return plist


def install_agent(python: str, code_root: Path) -> Dict[str, Any]:
    return history.install_agent(python, code_root, plist=agent_plist(python, code_root))
