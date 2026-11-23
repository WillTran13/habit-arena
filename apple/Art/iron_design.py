"""Iron mask: the design, drawn as line art on the foundation face (reference/foundation-face.png).

The lines go to ComfyUI as a ControlNet guide (lineart), so the shape is ours and the model
only paints the material and the light. The same outline then cuts the mask out, so the
final emblem is the mask alone: no face, no head, eye holes open to darkness.

Design (Iron, the first rank: simpler, not simple):
  - Covers the face from the lower forehead to a pointed chin; the skull stays bare.
  - The top edge dips into a deep V over the brows; a small black gem sits at its tip.
  - Angular outline: peaks over the brows, straight cuts down the temples, a step at the
    cheekbones, a hard jaw, a point at the chin.
  - Raised brow blades sweep out from the gem; a keel runs down the nose.
  - Contour lines: a rim line inside the edge, ridges flowing down the cheeks to the chin.
  - Asymmetry, battle scars: the left peak is broken off and cracks run down the left side;
    the right side has one small crack.

Pixel units of the face image (896 x 1152): eyes at y 495, nose tip 650, mouth 770, chin 945.

Run:  python3 iron_design.py OUT_DIR
"""
import json
import sys
from pathlib import Path

import numpy as np
from PIL import Image, ImageDraw, ImageFilter
from shapely.geometry import LineString, Polygon
from shapely.ops import unary_union

HERE = Path(__file__).resolve().parent
FACE = HERE / "reference" / "foundation-face.png"
W, H = 896, 1152
CX = 452                                   # the face's centre line


def spline(pts, n=12):
    """Catmull-Rom through the points (ends kept)."""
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


def mx(pts):
    """Mirror points across the centre line."""
    return [(2 * CX - x, y) for x, y in pts]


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


# ---------------------------------------------------------------- the outline
# Right half, from the tip of the V down round the edge to the chin point. Corners are
# kept sharp on purpose: the mask is cut, not moulded.
RIGHT = [(CX, 338), (520, 270), (575, 214),          # up the V to the peak over the right brow
         (640, 262), (700, 330), (728, 410),          # a straight cut down the temple
         (733, 472), (716, 506),                      # a notch at the side of the eye
         (748, 560),                                  # the cheekbone point
         (712, 660), (668, 760),                      # the cheek falls in
         (646, 812),                                  # the jaw corner
         (586, 880), (520, 925), (CX, 968)]           # the jaw runs to a point under the chin
LEFT = mx(RIGHT[1:-1])[::-1]
OUTLINE = Polygon(RIGHT + LEFT)

# Battle scar: the left peak is broken off along a jagged line.
BREAK = jag([(268, 236), (305, 300), (346, 262)], 5, 9, 11)
OUTLINE = OUTLINE.difference(Polygon(BREAK + [(330, 190), (250, 200)]))


def eye(inner, top, outer, bottom):
    up = spline([inner, ((inner[0] + top[0]) / 2, top[1] + 6), top, outer], 8)
    lo = spline([outer, bottom, ((inner[0] + bottom[0]) / 2, bottom[1] - 4), inner], 8)
    return Polygon(up + lo[1:-1])


EYE_L = eye((392, 512), (322, 474), (236, 478), (318, 528))
EYE_R = Polygon(mx(list(EYE_L.exterior.coords)))
EYES = unary_union([EYE_L, EYE_R])

GEM = Polygon(spline([(CX, 352), (CX + 15, 382), (CX + 13, 404), (CX, 414), (CX - 13, 404),
                      (CX - 15, 382), (CX, 352)], 6))


def lines():
    """Every line of the design: (points, width). Widths in pixels at 896 x 1152."""
    L = []

    def add(pts, w=3, closed=False):
        pts = list(pts)
        if closed:
            pts = pts + [pts[0]]
        L.append((pts, w))

    for g in getattr(OUTLINE, "geoms", [OUTLINE]):
        add(g.exterior.coords, 4)
    rim = OUTLINE.buffer(-15, join_style=2)
    for g in getattr(rim, "geoms", [rim]):
        add(g.exterior.coords, 2)                                   # the rim line inside the edge
    for e in (EYE_L, EYE_R):
        add(e.exterior.coords, 4)
        add(e.buffer(13, join_style=1).exterior.coords, 2)          # a groove round each eye
    add(GEM.exterior.coords, 3)
    add(GEM.buffer(9).exterior.coords, 2)                           # its setting

    # brow blades: from the gem out over each eye to the temple
    for side in (1, -1):
        def s(pts):
            return pts if side == 1 else mx(pts)
        add(spline(s([(468, 392), (540, 420), (630, 438), (712, 446)])), 3)
        add(spline(s([(466, 412), (540, 448), (630, 462), (708, 470)])), 3)
    # the keel down the nose, and the nose itself under the mask
    for side in (1, -1):
        def s(pts):
            return pts if side == 1 else mx(pts)
        add(spline(s([(CX + 11, 418), (CX + 13, 520), (CX + 16, 610), (CX + 9, 650)])), 3)
        add(spline(s([(CX + 30, 560), (CX + 52, 620), (CX + 66, 662), (CX + 40, 686), (CX + 8, 690)])), 2)
    # the mouth: closed, carved
    add(spline([(362, 772), (405, 760), (CX, 768), (500, 760), (544, 772)]), 3)
    add(spline([(380, 784), (CX, 806), (526, 784)]), 2)
    # ridges flowing down the cheeks to the chin, three a side
    for side in (1, -1):
        def s(pts):
            return pts if side == 1 else mx(pts)
        add(spline(s([(612, 540), (600, 640), (566, 760), (510, 878)])), 3)
        add(spline(s([(660, 560), (650, 660), (616, 770), (556, 872)])), 3)
        add(spline(s([(706, 584), (690, 676), (652, 772), (600, 846)])), 3)
    # the line from the gem up to the tip of the V
    add([(CX, 348), (CX, 341)], 2)

    # cracks: three through the left side, one small on the right
    add(jag([(305, 300), (296, 360), (318, 420), (300, 470)], 6, 10, 21), 3)
    add(jag([(236, 478), (214, 540), (236, 610), (210, 700), (230, 760)], 6, 10, 22), 3)
    add(jag([(318, 528), (330, 600), (300, 700), (352, 790), (330, 880)], 6, 10, 23), 3)
    add(jag([(214, 540), (180, 560)], 4, 8, 24), 2)
    add(jag([(668, 482), (676, 540), (660, 600)], 5, 10, 25), 2)
    return L


def draw(path, on_face=False):
    if on_face:
        im = Image.open(FACE).convert("RGB").resize((W, H))
        col = (255, 80, 40)
    else:
        im = Image.new("RGB", (W, H), (0, 0, 0))
        col = (255, 255, 255)
    d = ImageDraw.Draw(im)
    for pts, w in lines():
        d.line([tuple(map(float, p)) for p in pts], fill=col, width=w, joint="curve")
    im.save(path)


def cutout(path):
    """White where the mask is, black elsewhere (eye holes black): for cutting the result."""
    im = Image.new("L", (W, H), 0)
    d = ImageDraw.Draw(im)
    for g in getattr(OUTLINE, "geoms", [OUTLINE]):
        d.polygon([tuple(map(float, p)) for p in g.exterior.coords], fill=255)
    for e in (EYE_L, EYE_R):
        d.polygon([tuple(map(float, p)) for p in e.exterior.coords], fill=0)
    im.filter(ImageFilter.GaussianBlur(1.0)).save(path)


if __name__ == "__main__":
    out = Path(sys.argv[1] if len(sys.argv) > 1 else "/tmp/iron-design")
    out.mkdir(parents=True, exist_ok=True)
    draw(out / "iron-lines.png")
    draw(out / "iron-lines-on-face.png", on_face=True)
    cutout(out / "iron-cutout.png")
    json.dump({"outline": [list(map(float, p)) for p in OUTLINE.exterior.coords]
               if OUTLINE.geom_type == "Polygon" else None,
               "eyes": [[list(map(float, p)) for p in e.exterior.coords] for e in (EYE_L, EYE_R)]},
              open(out / "iron-shape.json", "w"))
    print("wrote", out)
