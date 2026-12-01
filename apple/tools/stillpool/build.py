#!/usr/bin/env python3
"""The Still Pool's art, from the image AI's files to the app (docs/STILL_POOL_PIPELINE.md).

Reads <source>/manifest.json and <source>/raw/, and writes the app's art into <out>:
cuts each piece off its gray backdrop, splits the rows of three, sizes every piece onto its
canvas, keeps the Keeper's two frames lined up, and makes the background and the card's stone.
It never writes into raw/. Each output is made again from its raw file.

Usage: build.py <source> <out> [--only p01_keeper] [--sheet review.jpg]
"""
import json
import os
import sys

import numpy as np
from PIL import Image
from scipy import ndimage as ndi

LO, HI = 5.0, 15.0      # colour distance from the backdrop (CIE Lab): clear below LO, solid above HI
HOLE = 3.2              # an enclosed patch this close to the backdrop is backdrop too (a cord's loop)


def find_raw(raw_dir, key):
    """The raw file for a manifest key: any file whose name holds the key (raw:p01_keeper.png)."""
    hits = sorted(f for f in os.listdir(raw_dir) if key + "." in f or f.split(".")[0].endswith(key))
    return os.path.join(raw_dir, hits[0]) if hits else None


def load(path):
    return np.asarray(Image.open(path).convert("RGB")).astype(np.float32) / 255


def lab(rgb):
    """sRGB (0..1) to CIE Lab (D65)."""
    c = np.where(rgb > 0.04045, ((rgb + 0.055) / 1.055) ** 2.4, rgb / 12.92)
    m = np.array([[0.4124, 0.3576, 0.1805], [0.2126, 0.7152, 0.0722], [0.0193, 0.1192, 0.9505]], dtype=np.float32)
    xyz = c @ m.T / np.array([0.9505, 1.0, 1.089], dtype=np.float32)
    f = np.where(xyz > 0.008856, np.cbrt(xyz), 7.787 * xyz + 16 / 116)
    return np.stack([116 * f[..., 1] - 16, 500 * (f[..., 0] - f[..., 1]), 200 * (f[..., 1] - f[..., 2])], -1)


def backdrop(im):
    """The gray behind the piece at every pixel: a smooth surface fitted to the picture's border."""
    h, w, _ = im.shape
    ring = max(12, int(min(h, w) * 0.02))
    yy, xx = np.mgrid[0:h, 0:w]
    edge = (yy < ring) | (yy >= h - ring) | (xx < ring) | (xx >= w - ring)
    x, y = (xx / w - 0.5).astype(np.float32), (yy / h - 0.5).astype(np.float32)
    basis = np.stack([np.ones_like(x), x, y, x * x, y * y, x * y], -1)
    a = basis[edge][::7]
    out = np.empty_like(im)
    for c in range(3):
        coef, *_ = np.linalg.lstsq(a, im[..., c][edge][::7], rcond=None)
        out[..., c] = basis @ coef.astype(np.float32)
    return out


def sstep(a, b, x):
    t = np.clip((x - a) / (b - a), 0, 1)
    return t * t * (3 - 2 * t)


def cut(im, soft=False):
    """Colour and alpha for a piece painted on a flat gray backdrop."""
    bg = backdrop(im)
    de = np.linalg.norm(lab(im) - lab(bg), axis=-1)
    de = ndi.gaussian_filter(de, 0.6)
    if soft:
        # Smoke: how solid it is follows how far its colour is from the gray.
        a = sstep(2.5, 16.0, de)
        a[ndi.gaussian_filter(a, 6) < 0.02] = 0          # lone specks of noise
        col = np.clip((im - (1 - a[..., None]) * bg) / np.maximum(a[..., None], 0.08), 0, 1)
        return col, a
    near = de < LO
    lab_n, _ = ndi.label(near)
    border = np.unique(np.concatenate([lab_n[0], lab_n[-1], lab_n[:, 0], lab_n[:, -1]]))
    back = np.isin(lab_n, border[border > 0])
    # Enclosed patches of backdrop: the inside of a cord's loop, a gap between fins.
    holes_n, n = ndi.label((de < HOLE) & ~back)
    if n:
        idx = np.arange(1, n + 1)
        area = ndi.sum(np.ones_like(de), holes_n, idx)
        mean = ndi.mean(de, holes_n, idx)
        keep = idx[(area >= 220) & (mean < 2.0)]
        hole = np.isin(holes_n, keep)
        hole = ndi.binary_dilation(hole, iterations=2) & (de < LO)
        back |= hole
    dist = ndi.distance_transform_edt(~back)
    a = np.where(back, 0.0, np.where(dist > 3.5, 1.0, sstep(LO, HI, de))).astype(np.float32)
    # Pull the edge in about a pixel and smooth it; edge colours come from the nearest solid pixel,
    # so no gray is left in them.
    a = sstep(0.45, 0.95, ndi.gaussian_filter(a, 0.9)).astype(np.float32)
    solid = dist > 3.5
    if solid.any():
        _, (iy, ix) = ndi.distance_transform_edt(~solid, return_indices=True)
        edge = (a < 0.995) & ~solid
        col = im.copy()
        col[edge] = im[iy[edge], ix[edge]]
    else:
        col = im
    return col, a


def spans(a, count):
    """The x ranges of `count` pieces in a row: split at the widest empty gaps."""
    cols = (a > 0.3).sum(0) > 2
    xs = np.flatnonzero(cols)
    if xs.size == 0:
        raise SystemExit("nothing found in the row")
    gaps, start = [], None
    for x in range(xs[0], xs[-1] + 1):
        if not cols[x] and start is None:
            start = x
        if cols[x] and start is not None:
            gaps.append((x - start, start, x)); start = None
    gaps = sorted(sorted(gaps, reverse=True)[:count - 1], key=lambda g: g[1])
    if len(gaps) != count - 1:
        raise SystemExit(f"found {len(gaps) + 1} pieces, expected {count}: two pieces touch (fix F2)")
    cuts = [xs[0]] + [(g[1] + g[2]) // 2 for g in gaps] + [xs[-1] + 1]
    return [(cuts[i], cuts[i + 1]) for i in range(count)]


def bbox(a, thr=0.02):
    ys, xs = np.flatnonzero((a > thr).any(1)), np.flatnonzero((a > thr).any(0))
    return xs[0], ys[0], xs[-1] + 1, ys[-1] + 1


def premul(col, a):
    return np.dstack([col * a[..., None], a])


def to_image(pm):
    """Premultiplied float RGBA to a straight-alpha image."""
    a = pm[..., 3:4]
    rgb = np.where(a > 1e-4, pm[..., :3] / np.maximum(a, 1e-4), 0)
    return Image.fromarray((np.clip(np.dstack([rgb, a]), 0, 1) * 255 + 0.5).astype(np.uint8), "RGBA")


def resize_pm(pm, size):
    chans = [Image.fromarray(pm[..., c], "F").resize(size, Image.LANCZOS) for c in range(4)]
    return np.clip(np.dstack([np.asarray(c) for c in chans]), 0, 1)


def rotate_pm(pm, degrees):
    if not degrees:
        return pm
    chans = [Image.fromarray(pm[..., c], "F").rotate(degrees, Image.BICUBIC, expand=True) for c in range(4)]
    return np.clip(np.dstack([np.asarray(c) for c in chans]), 0, 1)


def margins(m):
    return [m] * 4 if isinstance(m, (int, float)) else list(m)   # top, right, bottom, left


def fit(pm, canvas, anchor, margin, box=None):
    """The piece trimmed (to `box` when given), scaled to fit its canvas less the margins, pushed to its anchor."""
    x0, y0, x1, y1 = box or bbox(pm[..., 3])
    pm = pm[y0:y1, x0:x1]
    cw, ch = canvas
    mt, mr, mb, ml = margins(margin)
    scale = min((cw - ml - mr) / pm.shape[1], (ch - mt - mb) / pm.shape[0])
    w, h = max(1, round(pm.shape[1] * scale)), max(1, round(pm.shape[0] * scale))
    small = resize_pm(pm, (w, h))
    out = np.zeros((ch, cw, 4), np.float32)
    x = ml if "left" in anchor else cw - mr - w if "right" in anchor else ml + (cw - ml - mr - w) // 2
    y = mt if "top" in anchor else ch - mb - h if "bottom" in anchor else mt + (ch - mt - mb - h) // 2
    out[y:y + h, x:x + w] = small
    return out, scale


def match_wide(wide0, base):
    """The wide painting scaled so the 16:9 one fits inside it, how well they match, and where it sits."""
    small = np.asarray(base.convert("L").resize((base.width // 4, base.height // 4), Image.BOX), dtype=np.float32)
    c = small - small.mean()
    best = None
    for scale in [1.0, 1.005, 1.01, 1.015, 1.02, 1.03, 1.04]:
        wh = round(base.height * scale)
        wide = wide0.resize((round(wide0.width * wh / wide0.height), wh), Image.LANCZOS)
        w = np.asarray(wide.convert("L").resize((wide.width // 4, wide.height // 4), Image.BOX), dtype=np.float32)
        for dy in range(0, w.shape[0] - small.shape[0] + 1):
            for dx in range(0, w.shape[1] - small.shape[1] + 1, 1):
                if abs(dx - (w.shape[1] - small.shape[1]) / 2) > small.shape[1] * 0.08:
                    continue                                    # it sits near the middle
                a = w[dy:dy + small.shape[0], dx:dx + small.shape[1]]
                a = a - a.mean()
                r = float((a * c).sum() / np.sqrt((a * a).sum() * (c * c).sum()))
                if best is None or r > best[1]:
                    best = (wide, r, (dx * 4, dy * 4))
    return best


def main():
    argv, opts, args = sys.argv[1:], {}, []
    while argv:
        a = argv.pop(0)
        if a in ("--only", "--sheet") and argv:
            opts[a] = argv.pop(0)
        else:
            args.append(a)
    if len(args) != 2:
        sys.exit(__doc__)
    src, out = args
    only = opts.get("--only")
    manifest = json.load(open(os.path.join(src, "manifest.json"), encoding="utf-8"))
    raw = os.path.join(src, "raw")
    os.makedirs(out, exist_ok=True)
    report, cuts, seats = {}, {}, {}

    def piece(key):
        if key not in cuts:
            opts = manifest.get(key, {})
            path = find_raw(raw, key)
            if not path:
                raise SystemExit(f"missing raw file for {key}")
            # The outermost pixels of an AI picture often hold a line or a frame: leave them out.
            rgb, alpha = cut(load(path)[8:-8, 8:-8], soft=opts.get("soft", False))
            if opts.get("no_shadow"):
                # A painted drop shadow on the gray: darker than the backdrop and without colour.
                val, sat = rgb.max(-1), (rgb.max(-1) - rgb.min(-1)) / np.maximum(rgb.max(-1), 1e-4)
                shadow = ndi.binary_opening((val < 0.52) & (sat < 0.16), iterations=1)
                alpha = alpha * (1 - ndi.gaussian_filter(shadow.astype(np.float32), 1.2).clip(0, 1))
                alpha = np.where(ndi.binary_dilation(shadow, iterations=2) & (alpha < 0.6), 0, alpha)
                # What is left of it in loose bits: keep only the big pieces.
                lab_n, n = ndi.label(alpha > 0.3)
                if n > 1:
                    sizes = ndi.sum(alpha > 0.3, lab_n, range(1, n + 1))
                    keep = np.isin(lab_n, 1 + np.nonzero(sizes > 0.02 * sizes.max())[0])
                    alpha = alpha * ndi.binary_dilation(keep, iterations=2)
            other = opts.get("alpha_of")
            if other and find_raw(raw, other):
                # The same piece painted again with light in it: its light may spill onto the gray,
                # so it takes the first picture's outline.
                o = piece(other)
                if o.shape[:2] == alpha.shape:
                    alpha = o[..., 3]
            cuts[key] = premul(rgb, alpha)
        return cuts[key]

    for key, m in manifest.items():
        if only and key != only and m.get("pair") != only:
            continue
        path = find_raw(raw, key)
        if not path:
            if m.get("optional"):
                continue
            raise SystemExit(f"missing raw file for {key}")
        kind = m["kind"]
        if kind == "plate":
            im = Image.open(path).convert("RGB")
            rw, rh = m["ratio"]
            w = min(im.width, im.height * rw // rh) // 2 * 2
            h = w * rh // rw
            x, y = (im.width - w) // 2, (im.height - h) // 2
            im = im.crop((x, y, x + w, y + h))
            info = {"from": os.path.basename(path), "plate_at": [0, 0, w, h]}
            wide_path = find_raw(raw, m["wide"]) if m.get("wide") else None
            if wide_path:
                # The same cave painted wider: find where the 16:9 painting sits in it, keep the
                # 16:9 painting in the middle (it is sharper) and blend its sides into the wide one.
                wide, r, (dx, dy) = match_wide(Image.open(wide_path).convert("RGB"), im)
                if r < m.get("min_match", 0.9):
                    print(f"  the wide painting does not match the 16:9 one (match {r:.2f}): left out")
                else:
                    wide = wide.crop((0, dy, wide.width, dy + h))
                    feather = m.get("feather", 220)
                    ramp = np.clip(np.minimum(np.arange(w), w - 1 - np.arange(w)) / feather, 0, 1)
                    ramp = ramp * ramp * (3 - 2 * ramp)
                    wide.paste(im, (dx, 0), Image.fromarray((np.tile(ramp, (h, 1)) * 255).astype(np.uint8), "L"))
                    im = wide
                    info.update({"wide_from": os.path.basename(wide_path), "match": round(r, 3), "plate_at": [dx, 0, w, h]})
            im.save(os.path.join(out, m["out"]), quality=93, subsampling=0)
            info["size"] = list(im.size)
            print("  background", info)
            report[m["out"]] = info
        elif kind == "swatch":
            im = Image.open(path).convert("RGB").resize(tuple(m["size"]), Image.LANCZOS)
            im.save(os.path.join(out, m["out"]), quality=90)
            report[m["out"]] = {"size": list(im.size), "from": os.path.basename(path)}
        elif kind == "lamps":
            # Standing lanterns, lit, with the same row painted dark: each lantern is cut from its
            # base, so it can lift off and leave the base on the stone. The dark row gives the
            # shapes; the lit row is cut the same way, so the two match to the pixel.
            lit, dark = piece(key), piece(m["dark"])
            if lit.shape != dark.shape:
                raise SystemExit(f"{key}: the lit and the dark rows differ in size")
            parts = spans(dark[..., 3], m["count"])
            for i, name in enumerate(m["names"]):
                x0, x1 = parts[i]
                d, l = dark[:, x0:x1].copy(), lit[:, x0:x1].copy()
                al = d[..., 3] > 0.5
                bx0, by0, bx1, by1 = bbox(d[..., 3])
                wide = al.sum(1)
                low = by0 + int((by1 - by0) * 0.8)       # the disc and its feet are the lowest fifth
                wdisc = wide[low:by1].max()
                top = int(low + np.argmax(wide[low:by1]))
                while top > by0 and wide[top - 1] >= 0.975 * wdisc:
                    top -= 1
                # The lantern stands on the disc's top face: inside its own width it reaches a
                # little below the disc's back edge (`sink`, a share of the top face's height).
                cols = np.nonzero(al[max(by0, top - 4)])[0]
                xl, xr = int(cols.min()), int(cols.max()) + 1
                seat = top + int(round(m.get("sink", [0, 0, 0])[i] * 0.11 * wdisc))
                yy, xx = np.mgrid[0:d.shape[0], 0:d.shape[1]]
                # Beside the lantern the disc's face starts a little higher (its far edge is narrower).
                far = top - int(round(0.05 * wdisc))
                is_lamp = (yy < far) | ((yy < seat) & (xx >= xl) & (xx < xr))
                if not m.get("bases", True):
                    is_lamp = np.ones_like(is_lamp)        # the lantern stands by itself: nothing to cut off
                lamp_d, lamp_l, base = d * is_lamp[..., None], l * is_lamp[..., None], d * (~is_lamp)[..., None]
                for y in range(far, seat):
                    # Where the lantern stood, the disc's face goes on (from the pixels beside it).
                    if base[y, max(0, xl - 3), 3] < 0.5 or base[y, min(base.shape[1] - 1, xr + 2), 3] < 0.5:
                        continue
                    a, b = base[y, max(0, xl - 3)], base[y, min(base.shape[1] - 1, xr + 2)]
                    t = np.linspace(0, 1, xr - xl)[:, None]
                    base[y, xl:xr] = a * (1 - t) + b * t
                box = bbox(lamp_d[..., 3])
                fit_d, s_l = fit(lamp_d, m["canvas"][i], "bottom", 8, box)
                fit_l, _ = fit(lamp_l, m["canvas"][i], "bottom", 8, box)
                to_image(fit_d).save(os.path.join(out, f"sp_lamp_{name}_dark.png"), optimize=True)
                to_image(fit_l).save(os.path.join(out, f"sp_lamp_{name}.png"), optimize=True)
                report[f"sp_lamp_{name}.png"] = {"size": m["canvas"][i], "from": os.path.basename(path), "part": i, "scale": round(s_l, 4)}
                if not m.get("bases", True):
                    continue
                bbox_b = bbox(base[..., 3])
                fit_b, s_b = fit(base, m["base_canvas"], "center", 6, bbox_b)
                to_image(fit_d).save(os.path.join(out, f"sp_lamp_{name}_dark.png"), optimize=True)
                to_image(fit_l).save(os.path.join(out, f"sp_lamp_{name}.png"), optimize=True)
                to_image(fit_b).save(os.path.join(out, f"sp_lamp_{name}_base.png"), optimize=True)
                # Where the lantern's foot sits on the base's canvas, and the base's scale against the lantern's.
                bw, bh = round((bbox_b[2] - bbox_b[0]) * s_b), round((bbox_b[3] - bbox_b[1]) * s_b)
                ox = 6 + (m["base_canvas"][0] - 12 - bw) // 2
                oy = 6 + (m["base_canvas"][1] - 12 - bh) // 2
                seats[f"sp_lamp_{name}_base.png"] = {"seat": [round(ox + ((xl + xr) / 2 - bbox_b[0]) * s_b, 1), round(oy + (seat - bbox_b[1]) * s_b, 1)],
                                                     "rel": round(s_l / s_b, 4)}
                report[f"sp_lamp_{name}.png"] = {"size": m["canvas"][i], "from": os.path.basename(path), "part": i, "scale": round(s_l, 4)}
        elif kind == "patch":
            # A part of a finished piece painted again (the Keeper's face with light in it, made by
            # ComfyUI from a crop of the piece): blended back in around one point, inside the piece only.
            base = np.asarray(Image.open(os.path.join(out, m["base"])).convert("RGBA"), dtype=np.float32) / 255
            x0, y0, x1, y1 = m["crop"]
            new = np.asarray(Image.open(path).convert("RGB").resize((x1 - x0, y1 - y0), Image.LANCZOS), dtype=np.float32) / 255
            yy, xx = np.mgrid[y0:y1, x0:x1]
            w = np.exp(-(((xx - m["center"][0]) ** 2 + (yy - m["center"][1]) ** 2) / (2.0 * m["sigma"] ** 2)))
            w = np.clip(w * 1.6, 0, 1)[..., None]
            lit = base.copy()
            lit[y0:y1, x0:x1, :3] = base[y0:y1, x0:x1, :3] * (1 - w) + new * w
            Image.fromarray((lit * 255 + 0.5).astype(np.uint8), "RGBA").save(os.path.join(out, m["out"]), optimize=True)
            report[m["out"]] = {"size": [lit.shape[1], lit.shape[0]], "from": os.path.basename(path), "base": m["base"]}
        elif kind == "cutout":
            pm = piece(key)
            box = None
            if m.get("pair") and find_raw(raw, m["pair"]):
                # Two frames of one figure: one crop and one scale for both, so they stay lined up.
                a, b = bbox(pm[..., 3]), bbox(piece(m["pair"])[..., 3])
                box = (min(a[0], b[0]), min(a[1], b[1]), max(a[2], b[2]), max(a[3], b[3]))
            fitted, scale = fit(pm, m["canvas"], m["anchor"], m["margin"], box)
            to_image(fitted).save(os.path.join(out, m["out"]), optimize=True)
            report[m["out"]] = {"size": m["canvas"], "from": os.path.basename(path), "scale": round(scale, 4)}
        elif kind == "row":
            pm = piece(key)
            parts = spans(pm[..., 3], m["count"])
            picks = m.get("pick", list(range(m["count"])))
            for n, i in enumerate(picks):
                x0, x1 = parts[i]
                part = pm[:, x0:x1]
                part = rotate_pm(part, (m.get("rotate") or [0] * m["count"])[i])
                fitted, scale = fit(part, m["canvas"][n], m["anchor"], m["margin"])
                to_image(fitted).save(os.path.join(out, m["out"][n]), optimize=True)
                report[m["out"][n]] = {"size": m["canvas"][n], "from": os.path.basename(path), "part": i, "scale": round(scale, 4)}
        print("made", key)

    extras(out)

    # Where each piece sits on its canvas (the app places and sizes pieces by this box).
    sprites = {}
    for name in sorted(os.listdir(out)):
        if name.endswith(".png"):
            im = Image.open(os.path.join(out, name))
            al = np.asarray(im.getchannel("A"), dtype=np.float32) / 255
            x0, y0, x1, y1 = bbox(al, 0.04)
            sprites[name] = {"size": [im.width, im.height], "box": [int(x0), int(y0), int(x1), int(y1)]}
    a, b = os.path.join(out, "sp_keeper.png"), os.path.join(out, "sp_keeper_open.png")
    if os.path.exists(a) and os.path.exists(b):
        # The stone: the bright part that is in her hands in one frame and gone in the other.
        ia, ib = (np.asarray(Image.open(q).convert("RGBA"), dtype=np.float32) / 255 for q in (a, b))
        la = ia[..., :3].mean(-1) * ia[..., 3]
        lb = ib[..., :3].mean(-1) * ib[..., 3]
        gone = ndi.binary_opening((la - lb) > 0.25, iterations=2)
        if gone.any():
            lab_n, n = ndi.label(gone)
            big = 1 + int(np.argmax(ndi.sum(gone, lab_n, range(1, n + 1))))
            ys, xs = np.nonzero(lab_n == big)
            sprites["sp_keeper.png"]["stone"] = [int(xs.min()), int(ys.min()), int(xs.max()) + 1, int(ys.max()) + 1]
    # A lantern's base keeps where the lantern stands on it (kept from the last run when this one made other pieces).
    old = {}
    if os.path.exists(os.path.join(out, "sprites.json")):
        old = json.load(open(os.path.join(out, "sprites.json"), encoding="utf-8"))
    for name, entry in sprites.items():
        extra = seats.get(name) or {k: old.get(name, {})[k] for k in ("seat", "rel") if k in old.get(name, {})}
        entry.update(extra)
    json.dump(sprites, open(os.path.join(out, "sprites.json"), "w"), indent=1)
    if "--sheet" in opts:
        sheet(out, report, opts["--sheet"])
    if not only:
        json.dump(report, open(os.path.join(src, "built.json"), "w"), indent=1)


def gold_of(rgb, alpha=None):
    """Where a picture is gold (the painted inlay and trim): 0 ... 1, soft."""
    r, g, b = rgb[..., 0], rgb[..., 1], rgb[..., 2]
    mx, mn = rgb.max(-1), rgb.min(-1)
    sat = (mx - mn) / np.maximum(mx, 1e-4)
    # Gold: red over green over blue, warm, not the orange of a flame's core.
    hue_ok = (r >= g) & (g > b) & ((r - g) < 0.75 * (r - b)) & ((r - g) > 0.12 * (r - b))
    k = sstep(0.14, 0.3, sat) * sstep(0.13, 0.28, mx) * hue_ok
    k = ndi.gaussian_filter(k.astype(np.float32), 0.8)
    return k if alpha is None else k * alpha


FOOT_PAD = 48           # a lantern's foot glow canvas: its own canvas with this much more left, right and below


def foot_of(a):
    """Where a dark lantern's bottom catches the gold light under it (it stands on the pool's
    rim): 0 ... 1, on the lantern's canvas grown by FOOT_PAD left, right and below, so the glow
    under it is never cut off. Traced from the lantern's own bottom edge, column by column;
    brightest on the edge, fading up the base, and only in the lantern's lowest part."""
    a = np.pad(a, ((0, FOOT_PAD), (FOOT_PAD, FOOT_PAD), (0, 0)))
    al = a[..., 3]
    H, W = al.shape
    solid = al > 0.5
    rows = np.nonzero(solid.any(1))[0]
    if rows.size == 0:
        return np.zeros_like(al)
    top, bot = rows.min(), rows.max()
    bh = max(1, bot - top)
    ys = np.arange(H, dtype=np.float32)[:, None]
    edge = np.where(solid.any(0), H - 1 - np.argmax(solid[::-1], 0), -10**6).astype(np.float32)
    d = edge[None, :] - ys                                  # how far above the bottom edge of its column
    fall = np.exp(-np.maximum(d, 0) / (0.045 * bh)) * (d >= 0)
    wide = np.exp(-np.maximum(d, 0) / (0.1 * bh)) * (d >= 0)
    low = sstep(bot - 0.22 * bh, bot - 0.03 * bh, ys)       # only the bottom of the lantern
    lum = a[..., :3].mean(-1)
    lo, hi = np.percentile(lum[solid], [5, 98])
    shine = np.clip((lum - lo) / max(1e-4, hi - lo), 0, 1)  # its metal catches more light than its paper
    inside = np.maximum(fall, 0.45 * wide) * low * (0.3 + 0.7 * shine) * al
    line = ndi.gaussian_filter(((d >= 0) & (d < 0.022 * bh) & solid).astype(np.float32) * low, 1.5)
    glow = ndi.gaussian_filter(np.maximum(line, inside), 0.045 * bh) * 1.8
    # The glow fades out before the canvas's edge, so the edge never cuts it off.
    xs = np.arange(W, dtype=np.float32)[None, :]
    near = np.minimum(np.minimum(ys, H - 1 - ys), np.minimum(xs, W - 1 - xs))
    glow = glow * sstep(0, 8, near)
    return np.clip(np.maximum.reduce([inside, 0.9 * line, glow * (1 - 0.6 * al)]), 0, 1)


def lamp_feet(out):
    """sp_lamp_<shape>_foot.png: the warm glow on a dark lantern's bottom while the gold around
    the pool shines (the Keeper prays). The lantern's painting is not changed."""
    for shape in ("round", "tall", "small"):
        path = os.path.join(out, f"sp_lamp_{shape}_dark.png")
        if not os.path.exists(path):
            continue
        a = np.asarray(Image.open(path).convert("RGBA"), dtype=np.float32) / 255
        k = foot_of(a)
        tint = np.broadcast_to(np.array([1.0, 0.8, 0.45], dtype=np.float32), k.shape + (3,))
        im = np.dstack([tint, k])
        Image.fromarray((im * 255 + 0.5).astype(np.uint8), "RGBA").save(os.path.join(out, f"sp_lamp_{shape}_foot.png"), optimize=True)


def extras(out):
    """Masks the app lights on their own: the gold of the painting and of the figures (it breathes
    while the Keeper prays), and the water that runs down the Saint (it moves)."""
    def rgba(name):
        path = os.path.join(out, name)
        return np.asarray(Image.open(path).convert("RGBA"), dtype=np.float32) / 255 if os.path.exists(path) else None

    def save(name, rgb, k):
        im = np.dstack([np.clip(rgb, 0, 1), np.clip(k, 0, 1)])
        Image.fromarray((im * 255 + 0.5).astype(np.uint8), "RGBA").save(os.path.join(out, name), optimize=True)

    lamp_feet(out)
    back = os.path.join(out, "sp_back.jpg")
    if os.path.exists(back):
        im = Image.open(back).convert("RGB")
        im = im.resize((im.width // 2, im.height // 2), Image.LANCZOS)
        rgb = np.asarray(im, dtype=np.float32) / 255
        # The cave is blue and dim, so its gold inlay (the bands around the pool, the lines on the
        # pillars) is the only place where red is over blue. The picture's own gold is too dark to
        # light anything, so the mask carries a bright gold of its own, with a soft glow around it.
        warm = rgb[..., 0] - rgb[..., 2]
        k = sstep(-0.03, 0.03, warm) * sstep(0.1, 0.2, rgb.max(-1))
        k = ndi.gaussian_filter(k.astype(np.float32), 0.8)
        glow = ndi.gaussian_filter(k, 5.0) * 1.3
        tint = np.broadcast_to(np.array([1.0, 0.78, 0.4], dtype=np.float32), rgb.shape)
        save("sp_back_gold.png", tint, np.maximum(k, glow))
    for name in ("sp_saint.png", "sp_keeper_pray.png", "sp_keeper_rest.png"):
        a = rgba(name)
        if a is not None:
            save(name.replace(".png", "_gold.png"), a[..., :3], gold_of(a[..., :3], a[..., 3]))
    a = rgba("sp_koi_pale.png")
    if a is not None:
        # The koi turned "gold": the same fish in a shiny yellow (not metal), so the two pictures
        # match to the pixel and one can take the other's place.
        lum = a[..., :3].mean(-1)
        lo, hi = np.percentile(lum[a[..., 3] > 0.5], [3, 97])
        v = np.clip((lum - lo) / max(1e-4, hi - lo), 0, 1)[..., None]
        dark, mid, light = (np.array(c, dtype=np.float32) for c in ([0.78, 0.5, 0.08], [1.0, 0.8, 0.2], [1.0, 0.96, 0.7]))
        rgb = np.where(v < 0.55, dark + (mid - dark) * (v / 0.55), mid + (light - mid) * ((v - 0.55) / 0.45))
        save("sp_koi_yellow.png", rgb, a[..., 3])
    a = rgba("sp_saint.png")
    if a is not None:
        # The rust on her halo: it glows gold while the Keeper prays.
        rgb = a[..., :3]
        mx, mn = rgb.max(-1), rgb.min(-1)
        sat = (mx - mn) / np.maximum(mx, 1e-4)
        warm = (rgb[..., 0] > rgb[..., 1] * 1.12) & (rgb[..., 1] > rgb[..., 2] * 1.05)
        ys, xs = np.nonzero(a[..., 3] > 0.5)
        fy = (np.mgrid[0:a.shape[0], 0:a.shape[1]][0] - ys.min()) / max(1, ys.max() - ys.min())
        k = sstep(0.25, 0.45, sat) * sstep(0.2, 0.34, mx) * warm * (1 - sstep(0.2, 0.24, fy)) * a[..., 3]
        k = ndi.gaussian_filter(k.astype(np.float32), 1.2)
        save("sp_saint_rust.png", np.ones_like(rgb) * np.array([1.0, 0.78, 0.42], dtype=np.float32), k * 0.9)
        # The water on her: thin streaks lighter than the stone around them, below her chin.
        val = a[..., :3].mean(-1)
        streak = val - ndi.grey_opening(val, size=(1, 15))
        sat = (a[..., :3].max(-1) - a[..., :3].min(-1)) / np.maximum(a[..., :3].max(-1), 1e-4)
        k = sstep(0.045, 0.12, streak) * (1 - sstep(0.3, 0.5, sat)) * a[..., 3]
        ys, xs = np.nonzero(a[..., 3] > 0.5)
        y0, y1, x0, x1 = ys.min(), ys.max(), xs.min(), xs.max()
        yy, xx = np.mgrid[0:a.shape[0], 0:a.shape[1]]
        fy, fx = (yy - y0) / max(1, y1 - y0), (xx - x0) / max(1, x1 - x0)
        k = k * sstep(0.2, 0.25, fy) * (1 - sstep(0.8, 0.86, fy)) * sstep(0.36, 0.4, fx) * (1 - sstep(0.62, 0.68, fx))
        k = ndi.gaussian_filter(k.astype(np.float32), 1.0)
        save("sp_saint_tears.png", np.ones_like(a[..., :3]) * np.array([0.82, 0.9, 1.0], dtype=np.float32), k * 1.6)


def sheet(out, report, path):
    """Every cut piece on the cave's own dark blue and on white, to check the edges by eye."""
    names = [n for n in report if n.endswith(".png")]
    cell = 360
    cols = 6
    rows = -(-len(names) // cols)
    img = Image.new("RGB", (cols * cell, rows * cell * 2), (10, 16, 30))
    for i, n in enumerate(names):
        im = Image.open(os.path.join(out, n))
        im.thumbnail((cell - 16, cell - 16), Image.LANCZOS)
        for k, bgc in enumerate([(10, 16, 30), (235, 235, 235)]):
            x, y = (i % cols) * cell, (i // cols) * cell * 2 + k * cell
            tile = Image.new("RGB", (cell, cell), bgc)
            tile.paste(im, ((cell - im.width) // 2, (cell - im.height) // 2), im)
            img.paste(tile, (x, y))
    img.save(path, quality=88)


if __name__ == "__main__":
    main()
