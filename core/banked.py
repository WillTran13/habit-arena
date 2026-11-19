"""
Banked.md Export Engine for Habit Arena.
Appends shipped wins to the user's Obsidian vault or local Banked.md.
Organized into 4 sections: data, school, social, life.
"""

from pathlib import Path
from datetime import datetime
from typing import Optional

VALID_SECTIONS = ["data", "school", "social", "life"]


def get_default_banked_path() -> Path:
    p = Path(__file__).parent.parent / "data" / "Banked.md"
    p.parent.mkdir(parents=True, exist_ok=True)
    return p


def append_to_banked_md(
    file_path: str,
    section: str,
    line: str,
    timestamp_str: Optional[str] = None
) -> bool:
    """
    Appends an entry under the specified section in Banked.md.
    If the section doesn't exist, it is created.
    """
    sec = section.lower() if section.lower() in VALID_SECTIONS else "life"
    target = Path(file_path)
    target.parent.mkdir(parents=True, exist_ok=True)

    if timestamp_str is None:
        timestamp_str = datetime.now().strftime("%Y-%m-%d %H:%M")

    entry_line = f"- {timestamp_str} {line.strip()}"

    if not target.exists():
        initial_content = "# Banked\n\n## data\n\n## school\n\n## social\n\n## life\n"
        target.write_text(initial_content, encoding="utf-8")

    content = target.read_text(encoding="utf-8")
    header = f"## {sec}"

    if header in content:
        # Insert entry directly after the header line
        parts = content.split(header, 1)
        # Find where to append
        after_header = parts[1]
        lines_after = after_header.split("\n", 1)
        first_line = lines_after[0]
        rest = lines_after[1] if len(lines_after) > 1 else ""

        new_content = f"{parts[0]}{header}\n{entry_line}\n{rest.lstrip()}"
        target.write_text(new_content, encoding="utf-8")
    else:
        # Append section at the bottom
        new_content = content.rstrip() + f"\n\n{header}\n{entry_line}\n"
        target.write_text(new_content, encoding="utf-8")

    return True


def export_match_to_banked(
    file_path: Optional[str],
    champion_name: str,
    banked_section: str,
    outcome: str,
    note: str,
    lp_earned: int
) -> bool:
    """
    Exports a match to Banked.md only if the outcome was 'shipped'.
    Returns True if exported, False otherwise.
    """
    if outcome.lower() != "shipped":
        return False

    if not file_path:
        file_path = str(get_default_banked_path())

    desc = note.strip() if note and note.strip() else "Shipped work session"
    line = f"{champion_name}: {desc} (+{lp_earned} LP)"
    return append_to_banked_md(file_path, banked_section, line)
