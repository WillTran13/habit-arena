"""
macOS Focus during matches (section 4g, item 8).

During a match the app can turn on a macOS Focus mode through Shortcuts,
to block feeds and alerts. It is off by default (Settings > Focus during
matches). It runs two Shortcuts the user creates once in the Shortcuts app:
"Habit Arena Focus On" and "Habit Arena Focus Off" (each one action:
Set Focus). The app never sends a notification of its own.
"""

import platform
import shutil
import subprocess
from typing import Any, Dict


def is_macos() -> bool:
    return platform.system() == "Darwin"


def set_macos_focus_mode(enabled: bool, focus_name: str = "Deep Work") -> Dict[str, Any]:
    """Run the matching Shortcut. Returns what happened; never raises."""
    result: Dict[str, Any] = {"success": False, "focus_enabled": bool(enabled), "method": None}
    if not is_macos():
        result["reason"] = "not_macos"
        return result
    from core.paths import is_sandboxed
    if is_sandboxed():
        result["reason"] = "sandbox"  # tests and demos never change the real Focus
        return result
    shortcuts_bin = shutil.which("shortcuts")
    if not shortcuts_bin:
        result["reason"] = "shortcuts_cli_missing"
        return result
    name = f"Habit Arena Focus {'On' if enabled else 'Off'}"
    try:
        proc = subprocess.run([shortcuts_bin, "run", name], capture_output=True, text=True, timeout=5)
        result.update({"success": proc.returncode == 0, "method": "shortcuts_cli", "shortcut_name": name})
        if proc.returncode != 0:
            result["reason"] = "shortcut_missing_or_failed"
    except Exception as err:  # timeout or permission problem
        result["reason"] = str(err)
    return result
