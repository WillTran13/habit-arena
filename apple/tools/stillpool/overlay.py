#!/usr/bin/env python3
"""The Still Pool put together without the app (docs/STILL_POOL_PIPELINE.md, step 8).

Draws the background and every piece at its place from scene.json, the way the app does, for one
window size. With --marks it also draws the measured outlines (pool, stream, beam, moorings), to
check them against the painting.

Usage: overlay.py <art folder> <out.jpg> [--size 1204x848] [--left <plate x>] [--marks] [--card]
"""
import json
import os
import sys

from PIL import Image, ImageDraw


def main():
    argv, opts, args = sys.argv[1:], {}, []
    while argv:
        a = argv.pop(0)
        if a in ("--size", "--left") and argv:
            opts[a] = argv.pop(0)
        elif a.startswith("--"):
            opts[a] = True
        else:
            args.append(a)
    if len(args) != 2:
        sys.exit(__doc__)
    art, out = args
    sc = json.load(open(os.path.join(art, "scene.json"), encoding="utf-8"))
    sprites = json.load(open(os.path.join(art, "sprites.json"), encoding="utf-8"))
    w, h = (int(v) * 2 for v in opts.get("--size", "1204x848").split("x"))     # 2x pixels
    s = h / sc["plate"][1] * 1.02
    oy = (h - sc["plate"][1] * s) / 2
    bx, by, bw, bh = sc["back"]["rect"]
    left = float(opts["--left"]) if "--left" in opts else sc["focus"][0] - 0.46 * w / s
    left = max(bx, min(bx + bw - w / s, left))

    def pt(x, y):
        return ((x - left) * s, oy + y * s)

    img = Image.new("RGB", (w, h), (5, 7, 11))
    back = Image.open(os.path.join(art, sc["back"]["file"])).convert("RGB")
    back = back.resize((round(bw * s), round(bh * s)), Image.LANCZOS)
    img.paste(back, (round(pt(bx, by)[0]), round(pt(bx, by)[1])))

    def place(name, foot=None, center=None, top=None, height=None, width=None, flip=False):
        """A piece by its content box: its foot (bottom centre), its centre, or its top centre."""
        im = Image.open(os.path.join(art, name)).convert("RGBA")
        x0, y0, x1, y1 = sprites[name]["box"]
        k = (height * s / (y1 - y0)) if height else (width * s / (x1 - x0))
        im = im.resize((max(1, round(im.width * k)), max(1, round(im.height * k))), Image.LANCZOS)
        cx = (x0 + x1) / 2 * k
        if foot:
            p = pt(*foot); x, y = p[0] - cx, p[1] - y1 * k
        elif top:
            p = pt(*top); x, y = p[0] - cx, p[1] - y0 * k
        else:
            p = pt(*center); x, y = p[0] - cx, p[1] - (y0 + y1) / 2 * k
        img.paste(im, (round(x), round(y)), im)
        return x, y, k

    def on_stream(u):
        pts = sc["stream"]["path"]
        x = u * (len(pts) - 1)
        i = min(len(pts) - 2, int(x)); f = x - i
        return (pts[i][0] + (pts[i + 1][0] - pts[i][0]) * f, pts[i][1] + (pts[i + 1][1] - pts[i][1]) * f)

    # Under the water: storms, squashed to the pool's tilt.
    for (x, y), name in zip(sc["storms"], ["sp_storm_full.png", "sp_storm_forming.png", "sp_storm_breaking.png"]):
        im = Image.open(os.path.join(art, name)).convert("RGBA")
        sw = round(sc["storm_width"] * s)
        im = im.resize((sw, max(1, round(sw * sc["pool"]["squash"] * 1.15))), Image.LANCZOS)
        im.putalpha(im.getchannel("A").point(lambda v: int(v * 0.8)))
        p = pt(x, y)
        img.paste(im, (round(p[0] - im.width / 2), round(p[1] - im.height / 2)), im)
    place("sp_tablet.png", foot=sc["tablet"]["foot"], height=sc["tablet"]["height"])
    for (x, y), name in zip(sc["ideas"], ["sp_idea_lantern.png"] * 3):
        place(name, foot=(x, y), height=sc["idea_height"])
    for u, name in zip(sc["river"], ["sp_river_lotus.png", "sp_river_lotus.png", "sp_river_boat.png"]):
        place(name, foot=on_stream(u), width=sc["river_width"])
    place("sp_altar.png", foot=sc["altar"]["foot"], height=sc["altar"]["height"])
    kx, ky, kk = place("sp_keeper.png", foot=sc["keeper"]["foot"], height=sc["keeper"]["height"])
    heights = sc["lantern_heights"]
    for (x, y), shape in zip(sc["lanterns"], ["round", "tall", "small"]):
        place(f"sp_lantern_{shape}.png", top=(x, y - heights[shape] / 2), height=heights[shape])
    col, stump = sc["column"], sc["stump"]
    place("sp_column_left.png", foot=(col["x"], 2160 + 0.04 * col["height"]), height=col["height"])
    place("sp_column_right.png", foot=(stump["x"], 2160 + 0.03 * stump["height"]), height=stump["height"])

    d = ImageDraw.Draw(img, "RGBA")
    if "--marks" in opts:
        d.polygon([pt(*p) for p in sc["pool"]["outline"]], outline=(120, 210, 235, 255))
        d.line([pt(*p) for p in sc["stream"]["path"]], fill=(120, 210, 235, 255), width=3)
        d.polygon([pt(*p) for p in sc["beam"]], outline=(255, 255, 255, 120))
        (mx, my), (rx, ry) = sc["moon"]["center"], sc["moon"]["radius"]
        d.ellipse([pt(mx - rx, my - ry), pt(mx + rx, my + ry)], outline=(255, 255, 255, 255))
        (kx0, ky0), (rx, ry) = sc["koi"]["center"], sc["koi"]["radius"]
        d.ellipse([pt(kx0 - rx, ky0 - ry), pt(kx0 + rx, ky0 + ry)], outline=(120, 210, 235, 110))
        st = sprites["sp_keeper.png"].get("stone")
        if st:
            sx, sy = kx + (st[0] + st[2]) / 2 * kk, ky + (st[1] + st[3]) / 2 * kk
            dx, dy = pt(*sc["keeper"]["drop"])
            d.line([(sx, sy), (dx, dy)], fill=(255, 255, 255, 255), width=2)
            d.ellipse([dx - 16, dy - 6, dx + 16, dy + 6], outline=(255, 255, 255, 255))
        x = pt(sc["card_edge_x"], 0)[0]
        d.line([(x, 0), (x, h)], fill=(235, 140, 140, 200), width=2)
    if "--card" in opts:
        cw = 430 * 2
        d.rectangle([w - cw - 56, 56, w - 56, h - 56], fill=(12, 17, 27, 235), outline=(176, 138, 62, 255), width=3)
    img.save(out, quality=88)
    print(out, img.size, "left", round(left))


if __name__ == "__main__":
    main()
