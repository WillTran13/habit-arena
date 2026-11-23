"""Iron: a rank emblem built the way game rank helmets are built, but as a mask.

What the rank helmets teach (prompts/mask-design-language.md has the full notes):
  1. The base is a circle, not a face. Every part attaches to it in a fixed place:
     a crest on top (12 o'clock), wings at the upper sides (10 and 2), guards at the
     lower sides (8 and 4), points at the bottom (6). The whole thing fits a square.
  2. One strong vertical axis: crest, gem, the split between the eyes, the chin point.
  3. The eyes are not eyes. They are one abstract dark shape, the darkest value in the
     icon, placed where the design needs it (the circle's centre), not where eyes sit.
  4. Layers: wings behind, the round plate, overlapping plates on it, trim, the gem.
     Each layer has a bevel that catches a bright edge and a dark gap below it.
  5. One focal point: a gem above the eyes, on the axis.
  6. It must read as a silhouette at 32 px; the detail is for the large size.

Iron's own look (from Will's two pictures): cracked pale stone and marble, a black onyx
gem, a keel down the centre, layered ridges down the cheeks. Iron is a name, not a
material: no rust, no metal.

Run:
  python3 iron_icon.py design OUT_DIR           # the ControlNet guides and a preview
  python3 iron_icon.py finish RENDER OUT_DIR    # cut out, open the eyes, emblem files
"""
import math
import sys
from pathlib import Path

import numpy as np
from PIL import Image, ImageDraw
from scipy.ndimage import distance_transform_edt, gaussian_filter
from shapely import affinity
from shapely.geometry import LineString, Point, Polygon
from shapely.ops import unary_union

S = 1024                       # the canvas: a square, like every emblem
CX, CY, R = 512, 468, 268      # THE CIRCLE: everything is placed from it
NAVY = (10, 15, 28)


def at(deg, r=R):
    """A point on (or around) the circle; 0 degrees is 3 o'clock, angles turn clockwise."""
    t = math.radians(deg)
    return (CX + r * math.cos(t), CY + r * math.sin(t))


def mirror(g):
    return affinity.scale(g, xfact=-1, origin=(CX, 0))


def pair(g):
    return unary_union([g, mirror(g)])


def spline(pts, n=10):
    P = np.array(pts, float)
    P = np.vstack([2 * P[0] - P[1], P, 2 * P[-1] - P[-2]])
    out = []
    for i in range(1, len(P) - 2):
        p0, p1, p2, p3 = P[i - 1], P[i], P[i + 1], P[i + 2]
        for t in np.linspace(0, 1, n, endpoint=False):
            out.append(0.5 * (2 * p1 + (p2 - p0) * t + (2 * p0 - 5 * p1 + 4 * p2 - p3) * t * t
                              + (3 * p1 - p0 - 3 * p2 + p3) * t ** 3))
    out.append(P[-2])
    return [tuple(p) for p in out]


def jag(pts, amp, step, seed):
    line = LineString(pts)
    n = max(2, int(line.length / step))
    rng = np.random.default_rng(seed)
    out = []
    for i in range(n + 1):
        p = line.interpolate(i / n, normalized=True)
        q = line.interpolate(min(1, i / n + 0.01), normalized=True)
        tx, ty = q.x - p.x, q.y - p.y
        L = float(np.hypot(tx, ty)) or 1.0
        off = 0 if i in (0, n) else rng.normal(0, amp)
        out.append((p.x - ty / L * off, p.y + tx / L * off))
    return out


# ---------------------------------------------------------------- the parts, from the circle
DISC = Point(CX, CY).buffer(R, 128)
CHIN = Polygon([at(132), at(48), (CX, 902)])                       # the plate runs down to a point
NOTCH = Polygon([(CX - 66, CY - R - 40), (CX, CY - R + 92), (CX + 66, CY - R - 40)])   # the V on top
HORN = Polygon([at(237), (CX - 62, CY - R + 4), (CX - 92, CY - R - 92), (CX - 112, CY - R - 56)])
PLATE = unary_union([DISC, CHIN, pair(HORN)]).difference(NOTCH)

# Side plates hug the circle: each is joined to it along an arc and ends in one point.
WING = Polygon([at(238, R - 24), (CX - 150, CY - R - 4), (CX - 236, CY - R - 46), (CX - 330, CY - R - 70),
                (CX - 300, CY - R + 10), (CX - 276, CY - R + 92), at(196, R + 6), at(200, R - 24)])
GUARD = Polygon([at(194, R - 24), at(190, R + 18), (CX - 310, CY + 30), (CX - 318, CY + 150),
                 (CX - 296, CY + 250), at(146, R + 10), at(148, R - 24)])
PRONG = Polygon([(CX - 176, CY + 196), (CX - 214, CY + 300), (CX - 196, CY + 410),
                 (CX - 120, CY + 340), (CX - 86, CY + 340)])
BACK = unary_union([pair(WING), pair(GUARD), pair(PRONG)])        # the layer behind the plate

GEM = Polygon(spline([(CX, CY - R + 102), (CX + 17, CY - R + 124), (CX + 18, CY - R + 142),
                      (CX + 8, CY - R + 157), (CX, CY - R + 161), (CX - 8, CY - R + 157),
                      (CX - 18, CY - R + 142), (CX - 17, CY - R + 124), (CX, CY - R + 102)], 6))
SLIT = Polygon(spline([(CX - 24, CY - 4), (CX - 90, CY - 26), (CX - 170, CY - 52), (CX - 214, CY - 66),
                       (CX - 176, CY - 30), (CX - 104, CY + 10), (CX - 24, CY + 28)], 6))
EYES = pair(SLIT)                                                   # one chevron visor, on the circle's centre
KEEL = LineString([(CX, CY - R + 170), (CX, 880)])
BROW = LineString(spline([(CX - 22, CY - R + 150), (CX - 110, CY - 96), (CX - 200, CY - 108), (CX - 250, CY - 140)], 8))
PETALS = [spline([(CX - 40, CY + 50), (CX - 48, CY + 170), (CX - 22, CY + 330)]),
          spline([(CX - 100, CY + 30), (CX - 112, CY + 160), (CX - 70, CY + 300)]),
          spline([(CX - 160, CY + 8), (CX - 180, CY + 140), (CX - 128, CY + 262)]),
          spline([(CX - 222, CY - 20), (CX - 238, CY + 100), (CX - 182, CY + 212)])]

# Battle scars: the left horn's tip is broken off; cracks run down the left side.
CHIP = Polygon(jag([(CX - 128, CY - R - 40), (CX - 96, CY - R - 52), (CX - 74, CY - R - 92)], 5, 8, 7)
               + [(CX - 70, CY - R - 120), (CX - 140, CY - R - 110)])
CRACKS = [jag([(CX - 96, CY - R - 48), (CX - 110, CY - R + 40), (CX - 96, CY - R + 120), (CX - 128, CY - 66)], 6, 10, 21),
          jag([(CX - 150, CY + 0), (CX - 136, CY + 90), (CX - 168, CY + 170), (CX - 140, CY + 250)], 6, 10, 22),
          jag([(CX - 136, CY + 90), (CX - 200, CY + 120)], 4, 8, 23),
          jag([(CX + 120, CY + 150), (CX + 150, CY + 220), (CX + 136, CY + 290)], 5, 10, 24)]

PLATE = PLATE.difference(CHIP)
SHAPE = unary_union([PLATE, BACK]).difference(EYES)                 # what the emblem is: cut on this


def side_pair(line):
    return [list(line.coords), [(2 * CX - x, y) for x, y in line.coords]]


# ---------------------------------------------------------------- the ControlNet guides
def lineart(path):
    """White lines on black: every edge and gap of the design."""
    im = Image.new("RGB", (S, S), (0, 0, 0))
    d = ImageDraw.Draw(im)

    def poly(g, w):
        for part in getattr(g, "geoms", [g]):
            d.line([tuple(map(float, p)) for p in part.exterior.coords], fill="white", width=w, joint="curve")

    poly(BACK.difference(PLATE), 4)                                # only the parts that show
    poly(PLATE, 5)
    poly(PLATE.buffer(-16, join_style=2), 2)                        # the rim's engraved line
    poly(EYES, 5)
    poly(GEM, 3)
    poly(GEM.buffer(9), 2)
    for g in (pair(WING), pair(GUARD), pair(PRONG)):                # a ridge down each side plate
        for part in g.difference(PLATE.buffer(6)).geoms if g.difference(PLATE.buffer(6)).geom_type == "MultiPolygon" else [g.difference(PLATE.buffer(6))]:
            ring = list(part.exterior.coords)
            far = max(ring, key=lambda q: (q[0] - CX) ** 2 + (q[1] - CY) ** 2)
            near = min(ring, key=lambda q: (q[0] - CX) ** 2 + (q[1] - CY) ** 2)
            mid = ((near[0] * 2 + far[0]) / 3, (near[1] * 2 + far[1]) / 3)
            d.line([mid, far], fill="white", width=2)
    for side in side_pair(BROW):
        d.line(side, fill="white", width=3)
    for k in (-10, 10):
        d.line([(CX + k, CY - R + 170), (CX + k * 0.6, 880)], fill="white", width=3)
    for pts in PETALS:
        for side in side_pair(LineString(pts)):
            d.line(side, fill="white", width=3)
    for c in CRACKS:
        d.line(c, fill="white", width=3)
    im.save(path)


def depth(path):
    """White near, black far: the round dome, the layers, the deep eye slits."""
    y, x = np.mgrid[0:S, 0:S].astype(np.float32)

    def mask(g, grow=0.0):
        im = Image.new("L", (S, S), 0)
        dd = ImageDraw.Draw(im)
        gg = g.buffer(grow) if grow else g
        for part in getattr(gg, "geoms", [gg]):
            dd.polygon([tuple(map(float, p)) for p in part.exterior.coords], fill=255)
        return np.asarray(im, np.float32) / 255.0

    def band(line, w):
        return mask(line.buffer(w, cap_style=2))

    plate, back, eyes = mask(PLATE), mask(BACK), mask(EYES)
    r2 = ((x - CX) ** 2 + (y - CY) ** 2) / (R * 1.18) ** 2
    dome = 120 + 95 * np.sqrt(np.clip(1 - r2, 0, 1))
    h = back * 70.0
    h = np.where(plate > 0.5, dome, h)
    inside = distance_transform_edt(plate > 0.5)
    h += plate * 12 * ((inside > 4) & (inside < 18))                # the raised rim
    lower = np.clip((y - CY - 20) / 40, 0, 1)
    terr = np.floor(np.clip((np.abs(x - CX) - 26) / 62, 0, 4))      # plates step back toward the edge
    h -= plate * lower * terr * 9
    keel = mask(KEEL.buffer(12, cap_style=2))
    h += keel * 22 * (1 - np.clip(np.abs(x - CX) / 12, 0, 1) ** 2)
    for side in side_pair(BROW):
        h += band(LineString(side), 11) * 16
    gem = mask(GEM)
    h += gem * 34 + mask(GEM.buffer(9)) * (1 - gem) * 12
    h = np.where(eyes > 0.5, 0, h)
    h = gaussian_filter(h, 2.2)
    h = np.where(eyes > 0.5, 0, h)
    Image.fromarray(np.clip(h, 0, 255).astype(np.uint8)).convert("RGB").save(path)


def preview(path):
    """The design over its circle, in red: how every part hangs off the circle."""
    im = Image.new("RGB", (S, S), NAVY)
    d = ImageDraw.Draw(im)
    for part in getattr(SHAPE, "geoms", [SHAPE]):
        d.polygon([tuple(map(float, p)) for p in part.exterior.coords], fill=(150, 156, 170))
        for hole in part.interiors:
            d.polygon([tuple(map(float, p)) for p in hole.coords], fill=NAVY)
    d.ellipse([CX - R, CY - R, CX + R, CY + R], outline=(255, 70, 50), width=4)
    for deg in (270, 210, 330, 165, 15, 90):
        p = at(deg, R + 140)
        d.line([(CX, CY), p], fill=(255, 70, 50), width=1)
    im.save(path)


# ---------------------------------------------------------------- finish a render
def finish(render, out):
    out.mkdir(parents=True, exist_ok=True)
    src = Image.open(render).convert("RGB")
    k = src.width / S
    size = (src.width, src.height)
    rgb = np.asarray(src, np.float32) / 255.0

    im = Image.new("L", size, 0)
    d = ImageDraw.Draw(im)
    g = SHAPE.buffer(2.5)
    for part in getattr(g, "geoms", [g]):
        d.polygon([(float(a) * k, float(b) * k) for a, b in part.exterior.coords], fill=255)
        for hole in part.interiors:
            d.polygon([(float(a) * k, float(b) * k) for a, b in hole.coords], fill=0)
    alpha = gaussian_filter(np.asarray(im, np.float32) / 255.0, 0.7 * k)

    inside = alpha > 0.5                                             # a little depth at every cut edge
    dist = distance_transform_edt(inside) / k
    gy, gx = np.gradient(gaussian_filter(inside.astype(np.float32), 2.0 * k))
    away = np.clip(0.5 + 0.7 * (gx + gy) / (np.hypot(gx, gy) + 1e-6) * 0.7, 0.25, 1.0)
    rgb = rgb * (1 - 0.4 * (np.exp(-dist / 4.0) * away)[..., None])

    full = Image.fromarray((np.dstack([np.clip(rgb, 0, 1), alpha]) * 255 + 0.5).astype(np.uint8), "RGBA")
    ys, xs = np.where(alpha > 0.02)
    side = int(max(xs.max() - xs.min(), ys.max() - ys.min()) * 1.08)
    cx, cy = (xs.min() + xs.max()) // 2, (ys.min() + ys.max()) // 2
    canvas = Image.new("RGBA", (side, side), (0, 0, 0, 0))
    canvas.paste(full.crop((cx - side // 2, cy - side // 2, cx - side // 2 + side, cy - side // 2 + side)), (0, 0))
    emblem = canvas.resize((1024, 1024), Image.LANCZOS)
    emblem.save(out / "iron-emblem.png")

    sheet = Image.new("RGB", (1024 + 48 + 128 + 40 + 64 + 40 + 32 + 40, 1024), NAVY)
    sheet.paste(emblem, (0, 0), emblem)
    x = 1072
    for s in (128, 64, 32):
        e = emblem.resize((s, s), Image.LANCZOS)
        sheet.paste(e, (x, 512 - s // 2), e)
        x += s + 40
    sheet.save(out / "iron-emblem-navy.png")
    return emblem


if __name__ == "__main__":
    cmd = sys.argv[1] if len(sys.argv) > 1 else "design"
    if cmd == "design":
        out = Path(sys.argv[2] if len(sys.argv) > 2 else "/tmp/iron-icon")
        out.mkdir(parents=True, exist_ok=True)
        lineart(out / "iron-icon-lines.png")
        depth(out / "iron-icon-depth.png")
        preview(out / "iron-icon-circle.png")
        print("wrote", out)
    elif cmd == "finish":
        finish(Path(sys.argv[2]), Path(sys.argv[3]))
        print("done")
