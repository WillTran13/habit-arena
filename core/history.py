"""
The daily history copy (Revision 6, D3; docs/DATA_AND_BACKUP.md and docs/RECOVERY.md).

Once a day the event files are copied into a small Git repository next to the data
(`<data home>/history`) and pushed to your private GitHub repo `habit-arena-data`.
Git keeps every past version, so any day can come back, even after the Mac is lost.

Runs three ways, all safe to repeat: a macOS launch agent at 03:30 (missed runs happen
at wake), the app's hourly housekeeping when the last copy is older than
backup.history_every_hours, and `python3 tools/history.py run` by hand.
It never deletes anything and never asks for a password (it fails quietly instead and
says so in Settings).
"""

import json
import os
import platform
import shutil
import subprocess
from datetime import datetime, timedelta, timezone
from pathlib import Path
from typing import Any, Dict, List, Optional

from core import paths
from core.clock import now_utc

LABEL = "com.habitarena.history"
README = """# Habit Arena data history

The event log of Habit Arena, copied here once a day. Every past version stays in Git history.

- `events/*.jsonl`: one file per device. Each line is one event. This is the source of truth.
- Restore: see `docs/RECOVERY.md` in the code repo (habit-arena).

Private. Never make this repo public.
"""


def history_dir() -> Path:
    """Next to the event folder: ~/Library/Application Support/HabitArena/history after the move."""
    return paths.location("events").parent / "history"


def _status_file() -> Path:
    return history_dir() / ".status.json"


def _git(*args: str, cwd: Optional[Path] = None, timeout: int = 60) -> subprocess.CompletedProcess:
    env = dict(os.environ, GIT_TERMINAL_PROMPT="0", GIT_ASKPASS="echo")  # never wait for a password
    return subprocess.run(["git", *args], cwd=str(cwd or history_dir()), capture_output=True, text=True,
                          timeout=timeout, env=env)


def _identity() -> List[str]:
    """Use your own Git name if you have one; otherwise sign as the app."""
    have = subprocess.run(["git", "config", "--get", "user.email"], capture_output=True, text=True)
    return [] if have.stdout.strip() else ["-c", "user.name=Habit Arena", "-c", "user.email=habit-arena@localhost"]


def is_configured() -> bool:
    return (history_dir() / ".git").is_dir()


def _read_status() -> Dict[str, Any]:
    try:
        return json.loads(_status_file().read_text(encoding="utf-8"))
    except (OSError, ValueError):
        return {}


def _write_status(**fields) -> Dict[str, Any]:
    st = _read_status()
    st.update(fields)
    try:
        _status_file().write_text(json.dumps(st, indent=2) + "\n", encoding="utf-8")
    except OSError:
        pass
    return st


def _sources() -> Dict[str, Path]:
    """Every device file: this Mac's events folder first, then other devices in iCloud."""
    out: Dict[str, Path] = {}
    for f in sorted(paths.events_dir().glob("*.jsonl")):
        out[f.name] = f
    cloud = paths.cloud_dir(create=False)
    try:
        if cloud and (cloud / "events").is_dir():
            for f in sorted((cloud / "events").glob("*.jsonl")):
                out.setdefault(f.name, f)
    except OSError:
        pass  # iCloud can refuse a background job; the local copy still goes in
    return out


def _count_lines(folder: Path) -> int:
    n = 0
    for f in folder.glob("*.jsonl"):
        try:
            with open(f, "r", encoding="utf-8", errors="replace") as fh:   # a cut letter must not stop the count
                n += sum(1 for line in fh if line.strip())
        except OSError:
            pass
    return n


def status() -> Dict[str, Any]:
    st = _read_status()
    remote = ""
    if is_configured():
        r = _git("remote", "get-url", "origin", timeout=10)
        remote = r.stdout.strip() if r.returncode == 0 else ""
    return {"configured": is_configured(), "path": str(history_dir()), "remote": remote,
            "last_run": st.get("last_run"), "last_ok": st.get("last_ok"), "last_pushed": st.get("last_pushed"),
            "last_error": st.get("last_error"), "last_commit": st.get("last_commit"), "events": st.get("events"),
            "agent_installed": agent_path().exists() if platform.system() == "Darwin" else None}


def setup(remote: str, push: bool = True) -> Dict[str, Any]:
    """Make the history folder a clone of your private data repo (empty is fine), then take the first copy."""
    d = history_dir()
    if is_configured():
        if remote:
            _git("remote", "set-url", "origin", remote)
    else:
        d.parent.mkdir(parents=True, exist_ok=True)
        if d.exists() and any(d.iterdir()):
            raise ValueError(f"{d} exists and is not empty. Move it away, then run setup again.")
        r = _git("clone", remote, str(d), cwd=d.parent, timeout=120) if remote else None
        if r is None or r.returncode != 0:
            # No network, or no remote yet: start a local repo; the push can come later.
            d.mkdir(parents=True, exist_ok=True)
            _git("init")
            if remote:
                _git("remote", "add", "origin", remote)
        if _git("rev-parse", "--verify", "HEAD").returncode != 0:
            _git("symbolic-ref", "HEAD", "refs/heads/main")  # an empty repo starts on main
    if not (d / "README.md").exists():
        (d / "README.md").write_text(README, encoding="utf-8")
    (d / ".gitignore").write_text(".status.json\n.DS_Store\n", encoding="utf-8")
    return snapshot(push=push, first=True)


def snapshot(push: bool = True, first: bool = False) -> Dict[str, Any]:
    """Copy the event files in, commit when something changed, push. Safe to run any time."""
    now = now_utc().isoformat()
    if not is_configured():
        return {"ok": False, "reason": "not_set_up"}
    d = history_dir()
    dest = d / "events"
    dest.mkdir(parents=True, exist_ok=True)
    before = _count_lines(dest)
    copied = []
    for name, src in _sources().items():
        target = dest / name
        try:
            data = src.read_bytes()
        except OSError:
            continue
        if target.exists() and target.read_bytes() == data:
            continue
        tmp = target.with_suffix(".tmp")
        tmp.write_bytes(data)
        os.replace(tmp, target)  # never a half-written file in the history
        copied.append(name)
    total = _count_lines(dest)

    _git("add", "-A", ".")
    changed = _git("diff", "--cached", "--quiet").returncode != 0
    commit = None
    if changed:
        day = datetime.now().strftime("%Y-%m-%d")
        msg = (f"First copy {day}: {total} events" if first or not before
               else f"Daily copy {day}: {total} events (+{max(0, total - before)})")
        r = _git(*_identity(), "commit", "-q", "-m", msg)
        if r.returncode != 0:
            return _result(now, ok=False, error=(r.stderr or r.stdout).strip()[:300], events=total)
        commit = _git("rev-parse", "--short", "HEAD").stdout.strip()

    pushed, error = None, None
    if push and _git("remote").stdout.strip():
        branch = _git("symbolic-ref", "--short", "HEAD").stdout.strip() or "main"
        r = _git("push", "-q", "-u", "origin", branch, timeout=90)
        pushed = r.returncode == 0
        if not pushed:
            error = (r.stderr or r.stdout).strip().splitlines()[-1][:300] if (r.stderr or r.stdout).strip() else "push failed"
    return _result(now, ok=error is None, error=error, events=total, commit=commit, copied=copied, pushed=pushed)


def _result(now: str, ok: bool, error: Optional[str] = None, **fields) -> Dict[str, Any]:
    update = {"last_run": now, "last_error": error, "events": fields.get("events")}
    if ok:
        update["last_ok"] = now
    if fields.get("pushed"):
        update["last_pushed"] = now
    if fields.get("commit"):
        update["last_commit"] = fields["commit"]
    _write_status(**update)
    return {"ok": ok, "error": error, **fields}


def snapshot_if_due(rules: Optional[Dict[str, Any]] = None) -> Optional[Dict[str, Any]]:
    """The app's hourly check: copy again when the last good copy is older than history_every_hours."""
    if not is_configured() or paths.is_sandboxed():
        return None
    from core.scoring import load_rules
    hours = int((rules or load_rules()).get("backup", {}).get("history_every_hours", 20))
    last = _read_status().get("last_ok")
    if last:
        try:
            if now_utc() - datetime.fromisoformat(last) < timedelta(hours=hours):
                return None
        except ValueError:
            pass
    return snapshot()


# ── The macOS launch agent ─────────────────────────────────────────────────
def agent_path() -> Path:
    return Path.home() / "Library" / "LaunchAgents" / f"{LABEL}.plist"


def agent_plist(python: str, code_root: Path) -> Dict[str, Any]:
    return {
        "Label": LABEL,
        "ProgramArguments": [python, str(code_root / "tools" / "history.py"), "run"],
        "StartCalendarInterval": {"Hour": 3, "Minute": 30},  # a missed run happens when the Mac wakes
        "EnvironmentVariables": {"PATH": "/opt/homebrew/bin:/usr/local/bin:/usr/bin:/bin"},
        "StandardOutPath": str(history_dir().parent / "history.log"),
        "StandardErrorPath": str(history_dir().parent / "history.log"),
        "ProcessType": "Background",
    }


def install_agent(python: str, code_root: Path, plist: Optional[Dict[str, Any]] = None) -> Dict[str, Any]:
    """plist: the nightly check (core/nightly.py) installs itself under this same label."""
    import plistlib
    p = agent_path()
    p.parent.mkdir(parents=True, exist_ok=True)
    with open(p, "wb") as f:
        plistlib.dump(plist or agent_plist(python, code_root), f)
    uid = str(os.getuid())
    subprocess.run(["launchctl", "bootout", f"gui/{uid}", str(p)], capture_output=True)
    r = subprocess.run(["launchctl", "bootstrap", f"gui/{uid}", str(p)], capture_output=True, text=True)
    return {"ok": r.returncode == 0, "path": str(p), "error": (r.stderr or "").strip() or None}


def uninstall_agent() -> Dict[str, Any]:
    p = agent_path()
    if p.exists():
        subprocess.run(["launchctl", "bootout", f"gui/{os.getuid()}", str(p)], capture_output=True)
        p.unlink()
    return {"ok": True}


def restore_events(to_folder: Path, commit: Optional[str] = None) -> int:
    """Copy the history's event files (now, or as they were at a commit) into a folder. Returns event count."""
    to_folder.mkdir(parents=True, exist_ok=True)
    if commit:
        names = _git("ls-tree", "--name-only", commit, "events/").stdout.split()
        for name in names:
            blob = subprocess.run(["git", "show", f"{commit}:{name}"], cwd=str(history_dir()), capture_output=True)
            (to_folder / Path(name).name).write_bytes(blob.stdout)
    else:
        for f in (history_dir() / "events").glob("*.jsonl"):
            shutil.copy2(f, to_folder / f.name)
    return _count_lines(to_folder)
