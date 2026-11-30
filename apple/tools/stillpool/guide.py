#!/usr/bin/env python3
"""The Still Pool's composition guide (docs/STILL_POOL_PROMPTS.md, Prompt 0).

Draws two pictures from the first, guessed layout (guide-layout.json, beside this file):
  guide   a rough value sketch with no words: upload it with Prompt 0, so the image AI puts the
          pool, the moonbeam, the steps and the stream where the first plan expected them.
  layout  the same sketch with every place named.
The painting did not have to match it: the app's real places were measured on the painting
afterwards (apple/Art/StillPool/scene.json, which this tool does not read).

Usage: guide.py <guide-layout.json> <guide.png> <layout.png>
"""
import json
import math
import sys

import numpy as np
from PIL import Image, ImageDraw, ImageFilter, ImageFont

W, H = 3840, 2160     # plate pixels (scene.json)
OUT = (1920, 1080)    # saved size


def load(path):
    with open(path, encoding="utf-8") as f:
        return json.load(f)


def lerp(a, b, t):
    return a + (b - a) * t


def stream_points(s, n=60):
    """The stream's center line as a smooth curve (Catmull-Rom through the path points)."""
    pts = s["stream"]["path"]
    out = []
    for i in range(n + 1):
        u = i / n * (len(pts) - 1)
        k = min(len(pts) - 2, int(u))
        f = u - k
        p0, p1, p2, p3 = pts[max(0, k - 1)], pts[k], pts[k + 1], pts[min(len(pts) - 1, k + 2)]
        def cr(a, b, c, d):
            return 0.5 * (2 * b + (-a + c) * f + (2 * a - 5 * b + 4 * c - d) * f * f + (-a + 3 * b - 3 * c + d) * f ** 3)
        out.append((cr(p0[0], p1[0], p2[0], p3[0]), cr(p0[1], p1[1], p2[1], p3[1])))
    return out


def add(a, b):
    """Two gray pictures added, light on dark (clipped at white)."""
    return Image.fromarray(np.clip(np.asarray(a, dtype="int16") + np.asarray(b, dtype="int16"), 0, 255).astype("uint8"))


def sketch(s):
    """The value sketch, in gray, at plate size."""
    img = Image.new("L", (W, H), 18)
    d = ImageDraw.Draw(img)
    # Darker ceiling, a little lighter low in the cave.
    for y in range(H):
        v = int(lerp(12, 22, min(1, y / (H * 0.7))))
        d.line([(0, y), (W, y)], fill=v)
    # The moonlight's soft spread around where it lands.
    glow = Image.new("L", (W, H), 0)
    gd = ImageDraw.Draw(glow)
    mx, my = s["moon"]["center"]
    for r in range(1300, 0, -40):
        gd.ellipse([mx - r, my - r * 0.75, mx + r, my + r * 0.75], fill=int(46 * (1 - r / 1300) ** 1.6))
    img = add(img, glow)
    d = ImageDraw.Draw(img)
    # Far columns on the other side of the pool (faint, moonlit on the side facing the light).
    for x, top, bottom, w in [(700, 560, 1160, 100), (1060, 380, 1110, 120), (2380, 300, 1090, 140)]:
        d.rectangle([x, top, x + w, bottom], fill=38)
        edge = x + w - 22 if x < mx else x
        d.rectangle([edge, top, edge + 22, bottom], fill=66)
        d.polygon([(x - 10, top), (x + w * 0.4, top - 40), (x + w + 10, top + 10)], fill=38)
    # The stone steps from the upper left down to the pool.
    (x0, y0), (x1, y1), n = s["steps"]["from"], s["steps"]["to"], s["steps"]["count"]
    for i in range(n):
        t = i / n
        sx, sy = lerp(x0, x1, t), lerp(y0, y1, t)
        w = lerp(560, 380, t)
        d.polygon([(sx - 40, sy), (sx + w, sy), (sx + w - 30, sy + 110), (sx - 70, sy + 110)], fill=42)
        d.line([(sx - 40, sy), (sx + w, sy)], fill=84, width=10)
    # The near floor around the pool.
    d.rectangle([0, 1560, W, H], fill=22)
    # The pool: black water with a carved rim catching a little light.
    ex, ey, rx, ry = s["pool"]["ellipse"]
    d.ellipse([ex - rx - 46, ey - ry - 30, ex + rx + 46, ey + ry + 30], fill=58)
    d.ellipse([ex - rx, ey - ry, ex + rx, ey + ry], fill=5)
    # The stream leaving the pool toward the bottom edge.
    line = stream_points(s)
    w0, w1 = s["stream"]["width"]
    for i, (px, py) in enumerate(line):
        t = i / (len(line) - 1)
        r = lerp(w0, w1, t) / 2
        d.ellipse([px - r - 30, py - r * 0.5 - 16, px + r + 30, py + r * 0.5 + 16], fill=40)
    for i, (px, py) in enumerate(line):
        t = i / (len(line) - 1)
        r = lerp(w0, w1, t) / 2
        d.ellipse([px - r, py - r * 0.5, px + r, py + r * 0.5], fill=7)
    d.ellipse([ex - rx, ey - ry, ex + rx, ey + ry], fill=5)
    # The moon's light on the water, and the shaft from the crack.
    beam = Image.new("L", (W, H), 0)
    ImageDraw.Draw(beam).polygon([tuple(p) for p in s["beam"]], fill=34)
    img = add(img, beam.filter(ImageFilter.GaussianBlur(60)))
    d = ImageDraw.Draw(img)
    (mcx, mcy), (mrx, mry) = s["moon"]["center"], s["moon"]["radius"]
    spot = Image.new("L", (W, H), 0)
    ImageDraw.Draw(spot).ellipse([mcx - mrx, mcy - mry, mcx + mrx, mcy + mry], fill=210)
    img = add(img, spot.filter(ImageFilter.GaussianBlur(36)))
    d = ImageDraw.Draw(img)
    d.line([tuple(p) for p in s["crack"]], fill=235, width=16)
    # The right third: a plain wall in deep shadow, darker toward the edge.
    zone = s["reading_zone_x"]
    shade = Image.new("L", (W, H), 0)
    sd = ImageDraw.Draw(shade)
    for x in range(zone - 220, W):
        t = min(1, (x - (zone - 220)) / 440)
        sd.line([(x, 0), (x, H)], fill=int(255 * t))
    dark = Image.new("L", (W, H), 7)
    img = Image.composite(dark, img, shade)
    return img.filter(ImageFilter.GaussianBlur(5))


def font(size):
    try:
        return ImageFont.load_default(size=size)
    except TypeError:
        return ImageFont.load_default()


def layout(s, base):
    """The sketch, lighter, with every place outlined and named (plate pixels, then halved)."""
    img = base.point(lambda v: int(40 + v * 0.75)).convert("RGB")
    d = ImageDraw.Draw(img, "RGBA")
    f = font(46)
    gold, cyan, white, rose, sage = (232, 196, 110), (120, 210, 235), (235, 240, 250), (235, 140, 140), (150, 215, 160)

    def label(x, y, text, color=white, anchor="la"):
        box = d.textbbox((x, y), text, font=f, anchor=anchor)
        d.rectangle([box[0] - 12, box[1] - 8, box[2] + 12, box[3] + 8], fill=(5, 8, 15, 200))
        d.text((x, y), text, font=f, fill=color, anchor=anchor)

    def dashed_rect(r, color, width=6, dash=40):
        x0, y0, x1, y1 = r
        for a, b in [((x0, y0), (x1, y0)), ((x1, y0), (x1, y1)), ((x1, y1), (x0, y1)), ((x0, y1), (x0, y0))]:
            length = math.dist(a, b)
            for k in range(0, int(length), dash * 2):
                t0, t1 = k / length, min(1, (k + dash) / length)
                d.line([(lerp(a[0], b[0], t0), lerp(a[1], b[1], t0)), (lerp(a[0], b[0], t1), lerp(a[1], b[1], t1))], fill=color, width=width)

    zone = s["reading_zone_x"]
    for k in range(-H, W, 90):
        d.line([(max(zone, k), max(0, zone - k) if k < zone else 0), (k + H, H)], fill=(235, 140, 140, 60), width=4)
    d.rectangle([zone, 0, W, H], outline=rose, width=6)
    label(zone + 40, 60, "Reading zone: stays dark.", rose)
    label(zone + 40, 130, "The card opens here.", rose)
    sx, sy, sw, sh = s["safe"]
    dashed_rect([sx, sy, sx + sw, sy + sh], white)
    label(sx + 24, sy + 24, "Safe area: everything you can click", white)
    d.line([tuple(p) for p in s["crack"]], fill=white, width=8)
    label(s["crack"][-1][0] + 30, 50, "Moon crack", white)
    d.polygon([tuple(p) for p in s["beam"]], outline=(235, 240, 250, 120))
    d.polygon([tuple(p) for p in s["pool"]["outline"]], outline=cyan, width=8)
    ex, ey, rx, ry = s["pool"]["ellipse"]
    label(ex + rx - 260, ey - ry - 90, "Pool", cyan)
    (mcx, mcy), (mrx, mry) = s["moon"]["center"], s["moon"]["radius"]
    d.ellipse([mcx - mrx, mcy - mry, mcx + mrx, mcy + mry], outline=white, width=5)
    label(mcx, mcy - mry - 90, "Moonlight on the water", white, "ma")
    kb = s["keeper"]["box"]
    d.rectangle(kb, outline=gold, width=8)
    label(kb[0] + 10, kb[1] - 70, "Well Keeper (kneels here, faces right)", gold)
    stx, sty = s["keeper"]["stone"]
    dx, dy = s["keeper"]["drop"]
    d.ellipse([stx - 30, sty - 22, stx + 30, sty + 22], fill=white)
    d.line([(stx, sty + 26), (dx, dy - 10)], fill=white, width=5)
    d.ellipse([dx - 50, dy - 16, dx + 50, dy + 16], outline=white, width=5)
    label(dx - 70, dy + 40, "Stone falls here", white, "ra")
    tx, ty = s["tablet"]["anchor"]
    th = s["tablet"]["height"]
    tw = th * s["tablet"]["aspect"]
    d.rectangle([tx - tw / 2, ty - th, tx + tw / 2, ty], outline=gold, width=8)
    label(tx - tw / 2, ty - th - 70, "Tablet (the count)", gold)
    ax, ay = s["altar"]["anchor"]
    ah = s["altar"]["height"]
    aw = ah * s["altar"]["aspect"]
    d.rectangle([ax - aw / 2, ay - ah, ax + aw / 2, ay], outline=gold, width=8)
    label(ax - aw / 2 - 20, ay + 20, "Big Idea altar", gold, "la")
    line = stream_points(s)
    d.line(line, fill=cyan, width=6)
    label(line[-1][0] - 40, line[-1][1] - 120, "Stream", cyan, "ra")

    def on_stream(u):
        i = u * (len(line) - 1)
        k = min(len(line) - 2, int(i))
        f2 = i - k
        return lerp(line[k][0], line[k + 1][0], f2), lerp(line[k][1], line[k + 1][1], f2)

    for n, u in enumerate(s["river"]):
        px, py = on_stream(u)
        d.ellipse([px + 20, py - 24, px + 120, py + 24], outline=sage, width=6)
    rx0, ry0 = on_stream(s["river"][0])
    label(rx0 + 150, ry0 - 40, "River lanterns (next steps)", sage)
    for px, py in s["ideas"]:
        d.ellipse([px - 55, py - 40, px + 55, py + 40], outline=gold, width=6)
    label(s["ideas"][-1][0] + 80, s["ideas"][-1][1] - 10, "Big Idea lanterns", gold)
    heights = s["lantern_heights"]
    for n, ((lx, ly), shape) in enumerate(zip(s["lanterns"], ["round", "tall", "small"])):
        lh = heights[shape]
        lw = lh * (0.8 if shape == "round" else 0.55 if shape == "tall" else 0.85)
        d.rounded_rectangle([lx - lw / 2, ly - lh / 2, lx + lw / 2, ly + lh / 2], radius=40, outline=gold, width=7)
    label(s["lanterns"][0][0], s["lanterns"][0][1] - 230, "Golden lanterns rise here", gold, "ma")
    sw2 = s["storm_width"]
    for px, py in s["storms"]:
        d.ellipse([px - sw2 / 2, py - sw2 * 0.21, px + sw2 / 2, py + sw2 * 0.21], outline=rose, width=6)
    label(s["storms"][1][0] + 60, s["storms"][1][1] - 150, "Storms (under the water)", rose, "ma")
    kxa, kya, krx, kry = s["koi"]["area"]
    d.ellipse([kxa - krx, kya - kry, kxa + krx, kya + kry], outline=(120, 210, 235, 110), width=4)
    fx, fy = s["focus"]
    d.line([(fx - 40, fy), (fx + 40, fy)], fill=white, width=6)
    d.line([(fx, fy - 40), (fx, fy + 40)], fill=white, width=6)
    label(fx - 60, fy - 110, "Focus point", white, "ra")
    (fx0, fy0), (fx1, fy1) = s["steps"]["from"], s["steps"]["to"]
    label(fx0 + 20, fy0 - 120, "Steps down to the pool", white)
    d.rectangle([0, 0, 300, H], outline=(200, 200, 210, 140), width=5)
    label(20, H - 140, "Front column", white)
    rh = s["columns"]["right"]["height_share"]
    d.rectangle([W - 260, H * (1 - rh), W, H], outline=(200, 200, 210, 140), width=5)
    label(W - 280, H * (1 - rh) - 70, "Front stump", white, "ra")
    return img


def main():
    if len(sys.argv) != 4:
        sys.exit(__doc__)
    s = load(sys.argv[1])
    base = sketch(s)
    base.resize(OUT, Image.LANCZOS).save(sys.argv[2], optimize=True)
    layout(s, base).resize(OUT, Image.LANCZOS).save(sys.argv[3], optimize=True)
    print("guide:", sys.argv[2], "layout:", sys.argv[3])


if __name__ == "__main__":
    main()
