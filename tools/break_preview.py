"""
One page to see and hear the ten break themes (docs/BREAK_THEMES.md, "How to check it"): each
scene's still and three recordings of its sound: the opening (the first 3 minutes), a steady
minute (5:30 to 6:30), and the close of a 5-minute break with its bell.

Run after ./build.sh ambience and ./build.sh breakshots:
    python3 tools/break_preview.py apple/build-output
then open apple/build-output/break-preview.html in a browser. Nothing plays until you press play.
The theme names come from locales/en.json (break_themes); what each scene, music and nature is,
from the themes table in docs/BREAK_THEMES.md.
"""
import html
import json
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
THEMES = ["petals", "shore", "rain", "aurora", "fireflies", "deep", "dunes", "koi", "hearth", "snow"]
CLIPS = [("ambience", "Opening: the first 3 minutes"), ("steady", "A steady minute: 5:30 to 6:30"),
         ("ending", "The close of a 5-minute break, and its bell")]


def descriptions(markdown):
    """{theme name: (scene, music, nature)} from the themes table (| Theme | Scene | Music | Nature |)."""
    lines = markdown.splitlines()
    for i, line in enumerate(lines):
        if [c.strip() for c in line.strip().strip("|").split("|")] == ["Theme", "Scene", "Music", "Nature"]:
            out = {}
            for row in lines[i + 2:]:
                if not row.startswith("|"):
                    break
                cells = [c.strip().replace("`", "") for c in row.strip().strip("|").split("|")]
                if len(cells) == 4:
                    out[cells[0]] = (cells[1], cells[2], cells[3])
            return out
    return {}


def page(folder, names, about=None):
    """The page's HTML for the files found in `folder` (paths relative to it). `about`: what each
    theme's scene, music and nature is, by theme name (descriptions)."""
    about = about or {}
    rows = []
    for theme in THEMES:
        still = next((f"breakshots/break-{theme}-{t}.png" for t in (163, 47, 331)
                      if (folder / f"breakshots/break-{theme}-{t}.png").exists()), None)
        clips = [(f"ambience/{kind}-{theme}.wav", label) for kind, label in CLIPS
                 if (folder / f"ambience/{kind}-{theme}.wav").exists()]
        picture = f'<img src="{html.escape(still)}" alt="">' if still else '<p class="missing">No still: run ./build.sh breakshots</p>'
        sounds = "".join(f'<p>{html.escape(label)}</p><audio controls preload="none" src="{html.escape(path)}"></audio>'
                         for path, label in clips) or '<p class="missing">No sound: run ./build.sh ambience</p>'
        name = names.get(theme, theme)
        told = "".join(f'<p class="about"><b>{label}</b> {html.escape(text)}</p>'
                       for label, text in zip(("Scene", "Music", "Nature"), about.get(name, ())))
        rows.append(f'<section><h2>{html.escape(name)}</h2>{picture}<div>{sounds}</div>{told and f"<div class=info>{told}</div>"}</section>')
    return ("<!DOCTYPE html><html lang=\"en\"><head><meta charset=\"utf-8\"><title>Break themes</title><style>"
            "body{background:#101018;color:#e8e4ee;font:15px/1.45 -apple-system,system-ui,sans-serif;margin:32px auto;max-width:1100px;padding:0 20px}"
            "section{display:grid;grid-template-columns:minmax(0,3fr) minmax(0,2fr);gap:20px;align-items:center;margin:0 0 36px}"
            "h2{grid-column:1/-1;margin:0;font-weight:600;font-size:19px}"
            "img{width:100%;border-radius:8px;display:block}"
            "audio{width:100%;margin:0 0 10px}p{margin:6px 0 4px;color:#b9b3c6}.missing{color:#d99}"
            ".info{grid-column:1/-1}.about{margin:2px 0;color:#a39cb3;font-size:14px;max-width:75ch}.about b{color:#e8e4ee;font-weight:600}"
            "</style></head><body><h1>Break themes</h1>"
            "<p>Each scene as the break screen draws it, and its sound. Nothing plays until you press play.</p>"
            + "".join(rows) + "</body></html>")


def main(argv):
    if len(argv) < 2:
        print(__doc__.strip())
        return 2
    folder = Path(argv[1])
    words = json.loads((ROOT / "locales/en.json").read_text(encoding="utf-8"))
    out = folder / "break-preview.html"
    table = ROOT / "docs/BREAK_THEMES.md"
    about = descriptions(table.read_text(encoding="utf-8")) if table.exists() else {}
    out.write_text(page(folder, words.get("break_themes", {}), about), encoding="utf-8")
    print(f"wrote {out}")
    return 0


if __name__ == "__main__":
    sys.exit(main(sys.argv))
