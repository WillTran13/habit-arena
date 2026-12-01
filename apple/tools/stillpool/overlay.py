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

    def koi(center, length, angle, name="koi_kohaku.png"):
        """A stand-in koi from the Koi Pond break scene, flat on the water (squashed to the pool's tilt)."""
        path = os.path.join(art, "..", "BreakPaint", "koi", name)
        if not os.path.exists(path):
            return
        im = Image.open(path).convert("RGBA")
        k = length * s / im.height
        im = im.resize((max(1, round(im.width * k)), max(1, round(im.height * k))), Image.LANCZOS).rotate(angle, expand=True, resample=Image.BICUBIC)
        im = im.resize((im.width, max(1, round(im.height * sc["pool"]["squash"] * 1.3))), Image.LANCZOS)
        im.putalpha(im.getchannel("A").point(lambda v: int(v * 0.7)))
        p = pt(*center)
        img.paste(im, (round(p[0] - im.width / 2), round(p[1] - im.height / 2)), im)

    sa = sc["saint"]
    # Her reflection: mirrored at the water line, darker, under the koi.
    im = Image.open(os.path.join(art, "sp_saint.png")).convert("RGBA")
    x0, y0, x1, y1 = sprites["sp_saint.png"]["box"]
    k = sa["height"] * s / (y1 - y0)
    line = sa["foot"][1] - sa["height"] * sa["sink"]
    im = im.resize((round(im.width * k), round(im.height * k)), Image.LANCZOS)
    cut = round((y1 - (y1 - y0) * sa["sink"]) * k)
    refl = im.crop((0, 0, im.width, cut)).transpose(Image.FLIP_TOP_BOTTOM)
    refl = refl.resize((refl.width, round(refl.height * 0.55)), Image.LANCZOS)
    refl.putalpha(refl.getchannel("A").point(lambda v: int(v * 0.33)))
    px = pt(sa["foot"][0], line)
    img.paste(refl, (round(px[0] - (x0 + x1) / 2 * k), round(px[1])), refl)
    koi((1090, 1420), sc["koi"]["length"], 70)
    koi((1800, 1470), sc["koi"]["length"] * 0.8, -60)
    koi((1650, 1290), sc["koi"]["length"] * 0.6, 100)
    # The Saint: what is under the water line is left out.
    top = im.crop((0, 0, im.width, cut))
    img.paste(top, (round(px[0] - (x0 + x1) / 2 * k), round(px[1] - cut)), top)
    for (x, y) in sc["lotus"]:
        place("sp_river_lotus.png", foot=(x, y), width=sc["lotus_width"])
    kx, ky, kk = place("sp_keeper_rest.png" if "--rest" in opts else "sp_keeper_pray.png", foot=sc["keeper"]["foot"], height=sc["keeper"]["height"])
    heights = sc["lantern_heights"]
    spots = sc["lantern_rest"] if "--rest-lanterns" in opts else sc["lanterns"]
    for (x, y), shape in zip(spots, ["round", "tall", "small"]):
        if "--rest-lanterns" in opts:
            place(f"sp_lantern_{shape}.png", foot=(x, y), height=heights[shape])
        else:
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
        (ox, oy2), (rx, ry) = sc["koi"]["keep_out"]["center"], sc["koi"]["keep_out"]["radius"]
        d.ellipse([pt(ox - rx, oy2 - ry), pt(ox + rx, oy2 + ry)], outline=(235, 140, 140, 255))
        x = pt(sc["card_edge_x"], 0)[0]
        d.line([(x, 0), (x, h)], fill=(235, 140, 140, 200), width=2)
    if "--card" in opts:
        cw = 430 * 2
        d.rectangle([w - cw - 56, 56, w - 56, h - 56], fill=(12, 17, 27, 235), outline=(176, 138, 62, 255), width=3)
    img.save(out, quality=88)
    print(out, img.size, "left", round(left))


if __name__ == "__main__":
    main()
