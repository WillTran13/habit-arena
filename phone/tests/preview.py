"""
A rough preview of the phone widgets: the scripts run in harness.js (demo data), and each widget's
items are laid out at the iPhone's widget sizes with a plain font. Text that does not fit even at
its minimum scale is drawn red and listed. Not Scriptable's own drawing: a layout check.

    python3 phone/tests/preview.py   → apple/build-output/phone-preview.png
"""
import json
import sys
import unittest
from datetime import datetime
from pathlib import Path

from PIL import Image, ImageDraw, ImageFont

sys.path.insert(0, str(Path(__file__).resolve().parent))
import test_phone as tp  # noqa: E402

SIZES = {"small": (170, 170), "medium": (364, 170), "large": (364, 382),
         "accessoryRectangular": (172, 76), "accessoryCircular": (76, 76), "accessoryInline": (260, 26)}
FONT = "/usr/share/fonts/truetype/dejavu/DejaVuSans.ttf"
BOLD = "/usr/share/fonts/truetype/dejavu/DejaVuSans-Bold.ttf"
S = 2   # pixels per point


def font(spec, scale=1.0):
    size = (spec or {}).get("size") or 13
    name = (spec or {}).get("font") or ""
    return ImageFont.truetype(BOLD if "bold" in name.lower() or "semibold" in name.lower() else FONT, int(size * S * scale))


def clock(iso, now):
    secs = int(abs((datetime.fromisoformat(iso.replace("Z", "+00:00")) - now).total_seconds()))
    h, m, s = secs // 3600, secs % 3600 // 60, secs % 60
    return f"{h}:{m:02}:{s:02}" if h else f"{m}:{s:02}"


def draw(widget, family, now, label):
    w, h = SIZES[family]
    img = Image.new("RGB", (w * S, (h + 16) * S), (30, 30, 34))
    d = ImageDraw.Draw(img)
    bg = (14, 21, 37) if not family.startswith("accessory") else (60, 60, 66)
    d.rounded_rectangle([0, 16 * S, w * S - 1, (h + 16) * S - 1], radius=(38 if family == "accessoryCircular" else 20) * S, fill=bg)
    d.text((2 * S, 1 * S), label, font=ImageFont.truetype(FONT, 10 * S), fill=(180, 180, 180))
    pad = 14 if not family.startswith("accessory") else 4
    items = widget["items"]
    fixed, flex = 0, 0
    for it in items:
        if it["kind"] == "spacer":
            if it.get("value") is None:
                flex += 1
            else:
                fixed += it.get("value")
        else:
            fixed += ((it.get("font") or {}).get("size") or 13) * 1.25
    space = max(0, h - 2 * pad - fixed) / flex if flex else 0
    y = 16 + pad
    problems = []
    for it in items:
        if it["kind"] == "spacer":
            y += space if it.get("value") is None else it.get("value")
            continue
        text = it["value"] if it["kind"] == "text" else clock(it["value"], now)
        text = text.replace("🔥", "*")
        spec = it.get("font") or {}
        f, scale = font(spec), 1.0
        min_scale = it.get("minimumScaleFactor") or 1
        while d.textlength(text, font=f) > (w - 2 * pad) * S and scale > min_scale:
            scale -= 0.05
            f = font(spec, scale)
        over = d.textlength(text, font=f) > (w - 2 * pad) * S
        if over:
            problems.append(f"{label}: '{text}' does not fit")
        col = (255, 80, 80) if over else ((200, 170, 110) if (it.get("textColor") or {}).get("hex") == "#C8AA6E" else (240, 230, 210))
        x = pad * S
        if it.get("centerAlignTextCalled"):
            x = (w * S - d.textlength(text, font=f)) / 2
        d.text((x, y * S), text, font=f, fill=col)
        y += (spec.get("size") or 13) * 1.25
    if y > h + 16:
        problems.append(f"{label}: content runs {int(y - h - 16)} pt past the bottom")
    return img, problems


class Preview(tp.PhoneScripts):
    def test_a_day_on_the_phone(self):
        pass

    def test_preview(self):
        shots, problems = [], []

        def take(minutes, label):
            for fam in SIZES:
                r = self.run_phone(minutes, widget={"family": fam})
                img, p = draw(r["widget"], fam, datetime.fromisoformat(tp.at(minutes).replace("Z", "+00:00")), f"{label} · {fam}")
                shots.append(img)
                problems.extend(p)

        take(0, "no match")
        name = max((c["name"] for c in self.summary["champions"] if not c["is_vitality"]), key=len)
        champ = next(c for c in self.summary["champions"] if c["name"] == name)
        self.run_phone(1, "start " + name, self.start_answers(champ))
        take(9, "running")
        self.run_phone(10, "pause")
        take(12, "paused")
        self.run_phone(13, "resume")
        take(60, "past the plan")
        cols = 6
        cw = max(i.width for i in shots)
        ch = max(i.height for i in shots)
        rows = (len(shots) + cols - 1) // cols
        sheet = Image.new("RGB", (cols * (cw + 20), rows * (ch + 20)), (20, 20, 24))
        for i, img in enumerate(shots):
            sheet.paste(img, ((i % cols) * (cw + 20) + 10, (i // cols) * (ch + 20) + 10))
        out = tp.ROOT / "apple" / "build-output" / "phone-preview.png"
        sheet.save(out)
        print("\n".join(problems) or "every text fits", "\n", out)


if __name__ == "__main__":
    unittest.main(defaultTest="Preview.test_preview")
