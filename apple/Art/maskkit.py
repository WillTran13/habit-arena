"""Shared pieces for the rank masks: curves, metal work (gilt beads, inlays, rims, gems,
settings), the Ember (crystals, the flame mark, the glow behind openings), atmosphere, and the
half-face machinery (seams, halves, expressions sculpted into a porcelain height map).

Light comes from the upper left everywhere. See masks.py for the tiers.
"""

import math

from shapely.geometry import Point, Polygon

from kit import circle, group, linear, path, poly, radial, rng
from metal import (GOLDM, bez, darken, edge_normal_out, area, frame, gem_colors, mix,
                   offset, resample, sparkle, spine_shape, tone, densify, reflect)

SIZE = 1024
CX = 512.0
EMBER = ["#5E1606", "#8F2108", "#C2380C", "#E2541A", "#F28A12", "#FFB627", "#FFD166", "#FFE9A8", "#FFF8E1"]


# --- Curves -------------------------------------------------------------------------------------

def mir(pts):
    return [(2 * CX - x, y) for x, y in pts]


def spline(P, closed=True, n=10):
    """Catmull-Rom through the points."""
    out = []
    m = len(P)
    for i in (range(m) if closed else range(m - 1)):
        p0 = P[(i - 1) % m] if closed else P[max(i - 1, 0)]
        p1, p2 = P[i], P[(i + 1) % m]
        p3 = P[(i + 2) % m] if closed else P[min(i + 2, m - 1)]
        for k in range(n):
            t = k / n
            t2, t3 = t * t, t * t * t
            out.append(tuple(0.5 * (2 * p1[j] + (-p0[j] + p2[j]) * t + (2 * p0[j] - 5 * p1[j] + 4 * p2[j] - p3[j]) * t2
                                    + (-p0[j] + 3 * p1[j] - 3 * p2[j] + p3[j]) * t3) for j in (0, 1)))
    if not closed:
        out.append(P[-1])
    return out


def face_outline(right, n=12):
    """right: points from the top centre, down the right side, to the chin centre."""
    full = right + [(2 * CX - x, y) for x, y in reversed(right[1:-1])]
    return spline(full, True, n)


def pointed_outline(right, n=10):
    """A face whose top and chin come to points: each side smoothed, the two meeting at an angle."""
    side = spline(right, False, n)
    return side + [(2 * CX - x, y) for x, y in reversed(side[1:-1])]


def shift(pts, d):
    """An open curve moved sideways by d (positive: to its left as it runs)."""
    out = []
    for i, p in enumerate(pts):
        a, b = pts[max(i - 1, 0)], pts[min(i + 1, len(pts) - 1)]
        dx, dy = b[0] - a[0], b[1] - a[1]
        L = math.hypot(dx, dy) or 1
        out.append((p[0] + dy / L * d, p[1] - dx / L * d))
    return out


def eye_shape(ex, ey, w, up, lo, inner_dy=0.0, outer_dy=0.0, side=1, n=22):
    """An eye opening: inner corner at ex - w, outer at ex + w (side -1 mirrors it). up: how
    far the upper lid rises; lo: how far the lower lid drops (negative arches it up, a smile).
    Returns (outline, upper lid, lower lid)."""
    I = (CX + side * (ex - w), ey + inner_dy)
    O = (CX + side * (ex + w), ey + outer_dy)
    upper = bez(I, (I[0] + side * w * 0.45, I[1] - up), (O[0] - side * w * 0.55, O[1] - up), O, n)
    lower = bez(O, (O[0] - side * w * 0.5, O[1] + lo), (I[0] + side * w * 0.45, I[1] + lo), I, n)
    return upper + lower[1:-1], upper, lower


def mouth_shape(my, w, up, lo, corner_dy=0.0, bow=0.0, n=26):
    """A mouth opening between corners at CX -/+ w. up lifts the upper lip's middle, lo drops the
    lower lip's middle; bow dips the centre of the upper lip (a Cupid's bow)."""
    L, R = (CX - w, my + corner_dy), (CX + w, my + corner_dy)
    upper = bez(L, (CX - w * 0.55, my - up), (CX + w * 0.55, my - up), R, n)
    if bow:
        upper = [(x, y + bow * math.exp(-((x - CX) / (w * 0.16)) ** 2)) for x, y in upper]
    lower = bez(R, (CX + w * 0.55, my + lo), (CX - w * 0.55, my + lo), L, n)
    return upper + lower[1:-1], upper, lower


def centroid(pts):
    return (sum(p[0] for p in pts) / len(pts), sum(p[1] for p in pts) / len(pts))


# --- The drawing context ----------------------------------------------------------------------

class Art:
    """Collects the SVG defs: shared filters and one banded gradient per metal."""

    def __init__(self):
        self.defs = [
            '<filter id="drop" x="-30%" y="-30%" width="160%" height="160%"><feGaussianBlur in="SourceAlpha" stdDeviation="9"/>'
            '<feOffset dy="11" result="o"/><feComponentTransfer><feFuncA type="linear" slope="0.7"/></feComponentTransfer>'
            '<feMerge><feMergeNode/><feMergeNode in="SourceGraphic"/></feMerge></filter>',
            '<filter id="lift" x="-30%" y="-30%" width="160%" height="160%"><feGaussianBlur in="SourceAlpha" stdDeviation="2.2"/>'
            '<feOffset dx="1.2" dy="2.6" result="o"/><feComponentTransfer><feFuncA type="linear" slope="0.65"/></feComponentTransfer>'
            '<feMerge><feMergeNode/><feMergeNode in="SourceGraphic"/></feMerge></filter>',
            '<filter id="glow" x="-80%" y="-80%" width="260%" height="260%"><feGaussianBlur stdDeviation="6" result="b"/>'
            '<feMerge><feMergeNode in="b"/><feMergeNode in="b"/><feMergeNode in="SourceGraphic"/></feMerge></filter>',
            '<filter id="bloom" x="-80%" y="-80%" width="260%" height="260%"><feGaussianBlur stdDeviation="14"/></filter>',
            '<filter id="haze" x="-50%" y="-50%" width="200%" height="200%"><feGaussianBlur stdDeviation="3"/></filter>',
        ]
        self.n = 0
        self.metals = {}

    def uid(self, p="u"):
        self.n += 1
        return f"{p}{self.n}"

    def bar(self, m):
        """A raised bar's gradient: bright along its top edge, dark along its bottom."""
        key = ("bar", m.hi, m.mid, m.lo)
        if key not in self.metals:
            gid = self.uid("b")
            self.defs.append(linear(gid, [(0, m.spark, 1), (0.22, m.hi, 1), (0.55, m.mid, 1), (0.85, m.lo, 1), (1, m.dark, 1)],
                                    x1=0, y1=0, x2=0.25, y2=1))
            self.metals[key] = gid
        return self.metals[key]

    def band(self, m):
        """A diagonal banded gradient: polished metal along a stroke."""
        key = (m.hi, m.mid, m.lo)
        if key not in self.metals:
            gid = self.uid("m")
            seq = [m.spark, m.hi, m.mid, m.lo, m.mid, m.light, m.hi, m.mid, m.dark, m.lo, m.mid, m.hi, m.light, m.lo]
            stops = [(i / (len(seq) - 1), c, 1) for i, c in enumerate(seq)]
            self.defs.append(linear(gid, stops, x1=0, y1=0, x2=SIZE, y2=SIZE, units="userSpaceOnUse"))
            self.metals[key] = gid
        return self.metals[key]


# --- Metal work ----------------------------------------------------------------------------------

def gild(A, pts, w, m=GOLDM, closed=False):
    """A raised metal bead along a curve: a dark bed, the banded metal, a glint on its upper left."""
    d = poly(pts, close=closed)
    g = A.band(m)
    return [path(d, fill="none", stroke=m.ink, stroke_width=f"{w + 2.6:.1f}", stroke_linejoin="round", stroke_linecap="round"),
            path(d, fill="none", stroke=f"url(#{g})", stroke_width=f"{w:.1f}", stroke_linejoin="round", stroke_linecap="round"),
            path(d, fill="none", stroke=m.spark, stroke_width=f"{max(0.7, w * 0.2):.1f}", opacity="0.8",
                 stroke_linecap="round", transform="translate(-0.7,-1.0)")]


def inlay(pts, w, m=GOLDM, prof=None, engrave=0):
    """A tapered metal inlay (brows, tears): faceted along its spine, optionally hatched."""
    prof = prof or (lambda t: w * math.sin(math.pi * min(1.0, 0.03 + t * 0.97)) ** 0.7 + 0.6)
    p, (left, right, sp) = spine_shape(pts, prof, m, n=max(18, len(pts)))
    if engrave:
        for i in range(2, len(sp) - 2, max(1, len(sp) // engrave)):
            a, b = left[i], right[i]
            p.append(path(poly([(a[0] * 0.75 + b[0] * 0.25, a[1] * 0.75 + b[1] * 0.25),
                                (a[0] * 0.25 + b[0] * 0.75, a[1] * 0.25 + b[1] * 0.75)], close=False),
                          stroke=m.ink, stroke_width="0.8", opacity="0.55"))
    return p


def beads(curve, count, m, r, start=0.0, end=1.0):
    pts = resample(curve, 200)
    out = []
    for k in range(count):
        t = start + (end - start) * (k + 0.5) / count
        p = pts[min(int(t * 199), 199)]
        out += [circle((p[0] + 0.9, p[1] + 1.3), r + 0.7, fill=m.ink, opacity="0.75"),
                circle(p, r, fill=m.lo),
                circle((p[0] - r * 0.14, p[1] - r * 0.16), r * 0.76, fill=m.mid),
                circle((p[0] - r * 0.34, p[1] - r * 0.36), r * 0.34, fill=m.spark, opacity="0.9")]
    return out


def gem(p, r, light, deep, rot=0.0, facets=8):
    """A small brilliant: a dark girdle, kite facets lit by their facing, a table and a glint."""
    g = gem_colors(light, deep)
    out = [circle((p[0] + 1, p[1] + 1.6), r + 2.2, fill=g["ink"], opacity="0.8"), circle(p, r + 1.2, fill=g["ink"])]
    O = [(p[0] + r * math.cos(math.radians(rot + 360 / facets * k - 90)), p[1] + r * math.sin(math.radians(rot + 360 / facets * k - 90))) for k in range(facets)]
    T = [(p[0] + r * 0.52 * math.cos(math.radians(rot + 360 / facets * (k + 0.5) - 90)), p[1] + r * 0.52 * math.sin(math.radians(rot + 360 / facets * (k + 0.5) - 90))) for k in range(facets)]
    for k in range(facets):
        a, b = O[k], O[(k + 1) % facets]
        ang = math.degrees(math.atan2((a[1] + b[1]) / 2 - p[1], (a[0] + b[0]) / 2 - p[0]))
        t = tone(ang + 180, 0.05, 1.0)
        out.append(path(poly([a, b, T[k]]), fill=mix(g["abyss"], g["spark"], t)))
        out.append(path(poly([a, T[k], T[(k - 1) % facets]]), fill=mix(g["deep"], g["light"], tone(ang, 0.1, 0.9))))
    out.append(path(poly(T), fill=mix(g["mid"], g["light"], 0.55)))
    out.append(path(poly(T), fill="none", stroke=g["spark"], stroke_width="0.7", opacity="0.6"))
    out.append(sparkle((p[0] - r * 0.3, p[1] - r * 0.32), r * 0.5, "#FFFFFF", 0.9))
    return out


def setting(A, p, r, m, light, deep, prongs=4, rot=45):
    """A gem in a metal bezel with prongs."""
    ring = [(p[0] + (r + 4.5) * math.cos(math.radians(a)), p[1] + (r + 4.5) * math.sin(math.radians(a))) for a in range(0, 360, 6)]
    out = gild(A, ring, 4.2, m, closed=True)
    out += gem(p, r, light, deep)
    for k in range(prongs):
        a = math.radians(rot + k * 360 / prongs)
        q = (p[0] + (r + 2) * math.cos(a), p[1] + (r + 2) * math.sin(a))
        out += [circle((q[0] + 0.6, q[1] + 0.9), 2.6, fill=m.ink), circle(q, 2.2, fill=m.light), circle((q[0] - 0.6, q[1] - 0.7), 0.9, fill=m.spark)]
    return out


# --- The Ember ----------------------------------------------------------------------------------

def crystal(outline, apex=None, pal=EMBER, core=0.6, A=None, line="#FFF3CF", glow=True, lift=0.0):
    """A cut crystal in the Ember's language: facets from each edge to an apex, lit by the way
    they face; a glowing core low in the stone; a bright sliver on its upper left; thin light
    facet lines; a dark outline."""
    c = centroid(outline)
    apex = apex or (c[0] - 0.08 * (max(p[0] for p in outline) - min(p[0] for p in outline)),
                    c[1] - 0.12 * (max(p[1] for p in outline) - min(p[1] for p in outline)))
    ccw = area(outline) > 0
    out = []
    n = len(outline)
    for i in range(n):
        a, b = outline[i], outline[(i + 1) % n]
        ang = edge_normal_out(a, b, ccw)
        t = max(0.0, min(0.999, tone(ang, 0.0, 1.0) * 0.86 + 0.08 + lift))
        k = t * (len(pal) - 1)
        col = mix(pal[int(k)], pal[min(int(k) + 1, len(pal) - 1)], k - int(k))
        out.append(path(poly([a, b, apex]), fill=col, stroke=col, stroke_width="0.5"))
    if core and A is not None:
        gid = A.uid("core")
        xs, ys = [p[0] for p in outline], [p[1] for p in outline]
        rr = max(max(xs) - min(xs), max(ys) - min(ys)) * 0.42 * core
        A.defs.append(radial(gid, [(0, pal[-1], 0.95), (0.35, pal[-2], 0.75), (0.7, pal[-4], 0.25), (1, pal[-4], 0)],
                             cx=c[0], cy=c[1] + rr * 0.25, r=rr, units="userSpaceOnUse"))
        out.append(path(poly(outline), fill=f"url(#{gid})"))
    for i in range(n):
        out.append(path(poly([outline[i], apex], close=False), stroke=line, stroke_width="0.7", opacity="0.45"))
    out.append(path(poly(outline), fill="none", stroke=darken(pal[0], 0.3), stroke_width="1.6", stroke_linejoin="round"))
    return out


def ember_hole(A, pts, glow="#FFB627", depth=1.0):
    """What shows through an eye or mouth: the dark inside of the mask and an ember burning low."""
    c = centroid(pts)
    xs, ys = [p[0] for p in pts], [p[1] for p in pts]
    w, h = max(xs) - min(xs), max(ys) - min(ys)
    gid = A.uid("eh")
    r = h * 0.75 + w * 0.12
    A.defs.append(radial(gid, [(0, "#FFF4D0", 0.9 * depth), (0.16, glow, 0.85 * depth), (0.42, darken(glow, 0.55), 0.45 * depth),
                               (1, "#07070C", 0)], cx=c[0], cy=c[1] + h * 0.42, r=r, units="userSpaceOnUse"))
    big = offset(densify(pts, 4), -7)
    return [path(poly(big), fill="#07070C"), path(poly(big), fill=f"url(#{gid})")]


# --- Atmosphere -----------------------------------------------------------------------------------

def aura(A, c, r, color, k=0.4):
    gid = A.uid("aura")
    A.defs.append(radial(gid, [(0, color, k), (0.45, color, k * 0.45), (1, color, 0)], cx=c[0], cy=c[1], r=r, units="userSpaceOnUse"))
    return [circle(c, r, fill=f"url(#{gid})")]


def dust(c, r_in, r_out, count, color, seed, size=(0.6, 1.8), op=(0.15, 0.7)):
    g = rng(seed)
    out = []
    for _ in range(count):
        a = g.uniform(0, 2 * math.pi)
        rr = math.sqrt(g.uniform(r_in * r_in, r_out * r_out))
        out.append(circle((c[0] + rr * math.cos(a), c[1] + rr * math.sin(a)), g.uniform(*size), fill=color,
                          opacity=f"{g.uniform(*op):.2f}"))
    return out


# --- Sculpting helpers ------------------------------------------------------------------------------

def base_form(s, cx, top, chin, half_w, depth=120.0, edge=24.0):
    """The shell: curved across like a face, a little front to back, rounded at its rim."""
    s.cylinder(cx, half_w * 1.09, depth, power=0.5)
    s.dome((cx, (top + chin) / 2), half_w * 1.6, (chin - top) * 0.75, depth * 0.35, power=0.5)
    s.round_edge(edge, edge * 0.95)


def nose(s, top_y, tip_y, width=1.0, bridge=1.0):
    s.ridge([(CX, top_y), (CX, tip_y - 14)], r=lambda t: (11 + 7 * t) * width, a=lambda t: (7 + 16 * t) * bridge)
    s.blob((CX, tip_y), 20 * width, 16, 13 * bridge)
    for sd in (1, -1):
        s.blob((CX + sd * 27 * width, tip_y + 12), 13 * width, 11, 9 * bridge)
        s.blob((CX + sd * 14 * width, tip_y + 20), 7, 4, -6)
    s.blob((CX, tip_y + 28), 10, 7, -2.5)


# --- Ornaments -------------------------------------------------------------------------------------

def ramp_of(m):
    return [m.ink, m.dark, m.lo, m.mid, m.light, m.hi, m.spark]


def circle_pts(c, r, n=240, a0=0.0, a1=360.0):
    return [(c[0] + r * math.cos(math.radians(a0 + (a1 - a0) * k / n)), c[1] + r * math.sin(math.radians(a0 + (a1 - a0) * k / n)))
            for k in range(n + (0 if a1 - a0 >= 360 else 1))]


def ring(c, r, m, widths=(7, 15, 6), beads_n=None):
    parts, _ = frame(circle_pts(c, r), m, widths=widths, beads=beads_n, step=3)
    return parts


def leaf_cut(base, ang, L, w, pal, bend=0.0):
    """A laurel leaf cut like the Ember: six facets round an off-centre apex."""
    a = math.radians(ang)
    ux, uy = math.cos(a), math.sin(a)
    nx, ny = -uy, ux

    def P(s_, o):
        b = bend * s_ * s_
        return (base[0] + ux * L * s_ + nx * w * (o + b), base[1] + uy * L * s_ + ny * w * (o + b))
    out = [P(0, 0), P(0.26, 0.44), P(0.66, 0.38), P(1, 0), P(0.66, -0.36), P(0.26, -0.42)]
    return crystal(out, P(0.44, 0.08), pal, core=0, line=pal[-1])


FLAME = "M33.5 3 C35.5 11 42.5 15.5 46.5 23.5 C50.5 31.5 50 41.5 45 49 C41 55.5 36.5 58.5 32 58.5 C27 58.5 21.5 55.5 18.5 50 C14.5 43 14.5 34 18.5 27 C20.5 31 23 33 26 34 C24 26 26.5 16 33.5 3 Z"
FLAME_CORE = "M32 30 C35 36 39.5 40 39.5 46 C39.5 51.5 36 54.5 32 54.5 C28 54.5 24.5 51.5 24.5 46 C24.5 41 28.5 37 32 30 Z"


def ember_mark(A, c, size):
    """The Ember itself (the currency's mark, as the app draws it), centred on c, size tall."""
    k = size / 64.0
    clip, g1, g2, g3, g4, gc = (A.uid(p) for p in ("fc", "f1", "f2", "f3", "f4", "fk"))
    A.defs += [f'<clipPath id="{clip}"><path d="{FLAME}"/></clipPath>',
               linear(g1, [(0, "#FFD166", 1), (1, "#F28A12", 1)]),
               linear(g2, [(0, "#FFE9A8", 1), (1, "#FFB627", 1)], x1=1, y1=0, x2=0, y2=1),
               linear(g3, [(0, "#E2541A", 1), (1, "#8F2108", 1)], x1=0, y1=0, x2=0, y2=1),
               linear(g4, [(0, "#FFB02E", 1), (1, "#F0620F", 1)]),
               radial(gc, [(0, "#FFFBEA", 1), (0.45, "#FFE17A", 1), (1, "#FFB02E", 0)], cx=0.5, cy=0.62, r=0.55)]
    inner = [path("M33.5 0 L13 22 L32 37 Z", fill=f"url(#{g1})"), path("M33.5 0 L53 22 L32 37 Z", fill=f"url(#{g2})"),
             path("M13 22 L13 62 L32 62 L32 37 Z", fill=f"url(#{g3})"), path("M53 22 L53 62 L32 62 L32 37 Z", fill=f"url(#{g4})"),
             path(FLAME_CORE, fill=f"url(#{gc})"),
             path("M32 37 L33.5 0 M32 37 L13 22 M32 37 L53 22 M32 37 V62", fill="none", stroke="#FFF3CF", stroke_width="0.7", opacity="0.45")]
    body = [group(inner, clip_path=f"url(#{clip})"),
            path(FLAME, fill="none", stroke="#6E1C08", stroke_width="1.8", stroke_linejoin="round"),
            path("M29 12.5 C25.2 18.5 23.6 25 24.6 31.5 C25.6 25.5 26.9 19.5 29 12.5 Z", fill="#FFFDF3", opacity="0.95")]
    return group(body, transform=f"translate({c[0] - 32 * k:.2f},{c[1] - 31 * k:.2f}) scale({k:.4f})")


def glints(points, color="#FFFFFF"):
    out = []
    for (x, y, s_, op) in points:
        out.append(sparkle((x, y), s_, color, op))
        out.append(sparkle((x, y), s_ * 0.45, color, min(1, op + 0.1)))
    return out


# --- Half faces ---------------------------------------------------------------------------------------
#
# Ranks one to seven are half faces, split down the middle. A laughing half keeps the viewer's
# left (comedy sits on the left, as in the classic pair); a crying half keeps the right. The
# missing half is the tier's abstraction, and its eye is the tier's element.

def half_plane(seam, side):
    """The whole canvas on one side of a seam (a curve from above the face to below it)."""
    far = 4000.0
    return list(seam) + [(seam[-1][0] + side * far, seam[-1][1]), (seam[0][0] + side * far, seam[0][1])]


def split_face(outline, seam):
    """The face's two halves either side of the seam: (left, right)."""
    O = Polygon(outline).buffer(0)
    L = Polygon(half_plane(seam, -1)).buffer(0)

    def biggest(g):
        if g.geom_type == "MultiPolygon":
            g = max(g.geoms, key=lambda q: q.area)
        return [tuple(p) for p in g.exterior.coords[:-1]]
    return biggest(O.intersection(L)), biggest(O.difference(L))


def clip(A, pts):
    cid = A.uid("clip")
    A.defs.append(f'<clipPath id="{cid}"><path d="{poly(pts)}"/></clipPath>')
    return f"url(#{cid})"


def half_arc(outline, side):
    """The outline's edge on one side, from the top centre down to the chin."""
    ichin = max(range(len(outline)), key=lambda i: outline[i][1])
    if side > 0:
        return outline[: ichin + 1]
    return list(reversed(outline[ichin:] + [outline[0]]))


def x_at(curve, y):
    for i in range(len(curve) - 1):
        (x0, y0), (x1, y1) = curve[i], curve[i + 1]
        if (y0 - y) * (y1 - y) <= 0 and y0 != y1:
            return x0 + (x1 - x0) * (y - y0) / (y1 - y0)
    return curve[-1][0]


def push(pts, c, d):
    """Points moved away from c by d (a lid pushed off its eye, a lip off its mouth)."""
    out = []
    for p in pts:
        vx, vy = p[0] - c[0], p[1] - c[1]
        L = math.hypot(vx, vy) or 1
        out.append((p[0] + vx / L * d, p[1] + vy / L * d))
    return out


def kept_run(loop, keep):
    """The part of a closed loop inside the kept half, as one open run."""
    K = Polygon(keep)
    flags = [K.contains(Point(p)) for p in loop]
    n = len(loop)
    if all(flags):
        return loop + [loop[0]]
    if not any(flags):
        return []
    start = next(i for i in range(n) if flags[i] and not flags[i - 1])
    run, i = [], start
    while flags[i % n] and len(run) <= n:
        run.append(loop[i % n])
        i += 1
    return run


def drop(c, r, h, n=7):
    """A teardrop: a point at the top, round below, centred on the round part."""
    k = r / h
    py, px = c[1] - r * k, r * math.sqrt(max(0.0, 1 - k * k))
    a0 = math.atan2(py - c[1], px)
    pts = [(c[0], c[1] - h)]
    for i in range(n + 1):
        a = a0 + (math.pi - 2 * a0) * i / n
        pts.append((c[0] + r * math.cos(a), c[1] + r * math.sin(a)))
    return pts


def arc_frame(arc, m, widths=(4, 8, 3), inward=-1):
    """A bevelled metal rim along an open curve (the edge of a half face)."""
    w0, w1, w2 = widths
    o = [arc, shift(arc, inward * w0), shift(arc, inward * (w0 + w1)), shift(arc, inward * (w0 + w1 + w2))]
    out = []
    for k, kind in enumerate(("out", "face", "in")):
        a_, b_ = o[k], o[k + 1]
        for i in range(len(arc) - 1):
            dx, dy = arc[i + 1][0] - arc[i][0], arc[i + 1][1] - arc[i][1]
            ang = math.degrees(math.atan2(inward * dx, -inward * dy))
            if kind == "out":
                t = tone(ang, 0.12, 1.0)
            elif kind == "face":
                t = 0.5 + (reflect(ang) - 0.5) * 0.9
            else:
                t = tone(ang + 180, 0.05, 0.9)
            col = m.at(t)
            out.append(path(poly([a_[i], a_[i + 1], b_[i + 1], b_[i]]), fill=col, stroke=col, stroke_width="0.6"))
    out.append(path(poly(o[0], close=False), fill="none", stroke=m.ink, stroke_width="1.5"))
    out.append(path(poly(o[3], close=False), fill="none", stroke=m.ink, stroke_width="1.6"))
    out.append(path(poly(shift(arc, inward * (w0 + 2.5)), close=False), fill="none", stroke=m.ink, stroke_width="0.9", opacity="0.5"))
    out.append(path(poly(shift(arc, inward * (w0 + 3.6)), close=False), fill="none", stroke=m.spark, stroke_width="0.6", opacity="0.5"))
    return out


def brow_inlay(A, pts, w, m):
    """A thin metal crescent laid along a brow: bright on its upper edge, shadowed below."""
    prof = lambda t: w * math.sin(math.pi * min(1.0, 0.02 + 0.96 * t)) ** 0.85 + 0.5
    _, (left, right, sp) = spine_shape(pts, prof, m, n=40)
    shape = left + list(reversed(right))
    upper = left if sum(p[1] for p in left) < sum(p[1] for p in right) else right
    return [path(poly(shape), fill=m.ink, opacity="0.55", transform="translate(0.9,1.8)"),
            path(poly(shape), fill=f"url(#{A.bar(m)})"),
            path(poly(upper[3:-3], close=False), fill="none", stroke=m.spark, stroke_width="1.0", opacity="0.85"),
            path(poly(shape), fill="none", stroke=m.ink, stroke_width="1.0", stroke_linejoin="round")]


def mood_geo(mood, **kw):
    """Where a laughing or a crying half puts its features. k scales the sideways distances to
    the face's width; eye is "open" or "sealed"; mouth is "open", "closed" or "none"."""
    if mood == "laugh":
        g = dict(ex=86, ey=446, ew=56, up=50, lo=-12, idy=8, ody=2, tip=532, my=600, mw=94, mup=-4, mlo=80, mcd=-28)
    elif mood == "serene":
        g = dict(ex=82, ey=452, ew=50, up=24, lo=16, idy=2, ody=-2, tip=540, my=632, mw=46, mup=6, mlo=14, mcd=2)
    elif mood == "fierce":
        g = dict(ex=84, ey=456, ew=54, up=18, lo=14, idy=12, ody=-16, tip=548, my=646, mw=60, mup=12, mlo=20, mcd=12)
    else:
        g = dict(ex=86, ey=458, ew=54, up=24, lo=22, idy=-14, ody=17, tip=540, my=636, mw=82, mup=42, mlo=-10, mcd=24)
    g.update(mouth="open", eye="open", top=282, chin=724, dy=0.0, k=1.0)
    g.update(kw)
    for key in ("ey", "tip", "my"):
        g[key] += g["dy"]
    return g


def features(mood, sd, g):
    """The eye, brow and mouth curves for one side."""
    k = g["k"]

    def X(dx):
        return CX + sd * dx * k
    eye, up, lo = eye_shape(g["ex"], g["ey"], g["ew"], g["up"], g["lo"], g["idy"], g["ody"], side=sd)
    ey = g["ey"]
    if mood == "laugh":
        brow = [(X(24), ey - 44), (X(60), ey - 76), (X(104), ey - 90), (X(150), ey - 76), (X(172), ey - 54)]
    elif mood == "serene":
        brow = [(X(22), ey - 58), (X(60), ey - 74), (X(104), ey - 79), (X(148), ey - 68), (X(170), ey - 52)]
    elif mood == "fierce":
        brow = [(X(16), ey - 38), (X(58), ey - 56), (X(102), ey - 74), (X(146), ey - 88), (X(172), ey - 96)]
    else:
        brow = [(X(18), ey - 92), (X(56), ey - 82), (X(102), ey - 62), (X(146), ey - 42), (X(168), ey - 30)]
    brow = spline(brow, False, 6)
    ec = centroid(eye)
    f = dict(eye=eye, up=up, lo=lo, eye_c=ec, brow=brow,
             outer=(CX + sd * (g["ex"] + g["ew"]), ey + g["ody"]), inner=(CX + sd * (g["ex"] - g["ew"]), ey + g["idy"]))
    if mood == "laugh":
        f["lash"] = [(p[0], p[1] + (ec[1] - p[1]) * 0.45) for p in up]
    else:
        I, O = f["inner"], f["outer"]
        w = g["ew"]
        f["lash"] = bez((I[0], I[1] + 2), (I[0] + sd * w * 0.55, I[1] + 32), (O[0] - sd * w * 0.5, O[1] + 24), (O[0], O[1] + 4), 24)
    if g["mouth"] == "open":
        mouth, mu, ml = mouth_shape(g["my"], g["mw"], g["mup"], g["mlo"], g["mcd"])
        f.update(mouth=mouth, mu=mu, ml=ml, mouth_c=centroid(mouth))
    elif g["mouth"] == "closed":
        w, y = g["mw"], g["my"]
        if mood == "laugh":
            mid = bez((CX - w, y - 16), (CX - w * 0.4, y + 8), (CX + w * 0.4, y + 8), (CX + w, y - 16), 30)
        elif mood == "serene":
            mid = bez((CX - w, y + 2), (CX - w * 0.4, y + 7), (CX + w * 0.4, y + 7), (CX + w, y + 2), 30)
            mid = [(x, yy - 3.5 * math.exp(-((x - CX) / (w * 0.22)) ** 2)) for x, yy in mid]
        else:
            mid = bez((CX - w, y + 18), (CX - w * 0.4, y - 6), (CX + w * 0.4, y - 6), (CX + w, y + 18), 30)
        f.update(mid=mid, mouth_c=(CX, y))
    else:
        f.update(mouth_c=(CX, g["my"]))
    return f


def sculpt_half(s, mood, sd, g, f, holes=True, fold=1.0, nose_k=1.0, center=True):
    """Model one side's expression into the height map."""
    ey, tip, top, chin, k = g["ey"], g["tip"], g["top"], g["chin"], g["k"]

    def X(dx):
        return CX + sd * dx * k
    ex = CX + sd * g["ex"]
    s.blob((X(70), top + 62), 74 * k, 46, 8)
    s.ridge(f["brow"], r=15 if mood == "laugh" else 14, a=lambda t: 11 * math.sin(math.pi * t) ** 0.6 + 3)
    if mood == "laugh":
        s.blob((ex, ey), 70 * k, 46, -16)                                    # eye socket
        if g["eye"] == "open":
            s.ridge(push(f["lo"], f["eye_c"], 9), r=11, a=9)                 # lower lid, pushed up
        s.blob((ex + sd * 8, ey + 82), 60 * k, 46, 28)                       # apple of the cheek
        s.blob((X(150), ey + 24), 38 * k, 70, 10)                            # cheekbone
        s.blob((X(176), ey - 46), 26 * k, 60, -9)                            # temple
        fl = bez((X(36), tip + 16), (X(62), tip + 28), (X(96), tip + 48), (X(118), tip + 86), 20)
        s.ridge(fl, r=8, a=-10 * fold)                                       # smile fold
    elif mood == "serene":
        s.blob((ex, ey + 2), 66 * k, 44, -14)                                # eye socket
        if g["eye"] == "open":
            s.ridge(push(f["up"], f["eye_c"], 8), r=9, a=5)
            s.ridge(push(f["lo"], f["eye_c"], 8), r=9, a=4)
        s.blob((X(112), ey + 86), 56 * k, 46, 16)                            # cheek
        s.blob((X(152), ey + 22), 36 * k, 66, 10)                            # cheekbone
        s.blob((X(176), ey - 46), 26 * k, 60, -8)                            # temple
        fl = bez((X(34), tip + 14), (X(56), tip + 34), (X(78), tip + 58), (X(96), tip + 86), 20)
        s.ridge(fl, r=10, a=-3 * fold)
    elif mood == "fierce":
        s.ridge([(X(10), ey - 66), (X(12), ey - 112)], r=4, a=-5)          # the furrow between the brows
        s.blob((X(30), ey - 54), 20 * k, 16, 6)                              # brows pulled down and in
        s.blob((ex, ey + 4), 70 * k, 46, -20)                                # eye socket, deep
        if g["eye"] == "open":
            s.ridge(push(f["up"], f["eye_c"], 8), r=10, a=10)                # a hard upper lid
            s.ridge(push(f["lo"], f["eye_c"], 9), r=9, a=4)
        s.blob((X(150), ey + 20), 34 * k, 60, 14)                            # a sharp cheekbone
        s.blob((X(126), ey + 136), 34 * k, 44, -12)                          # the hollow beneath it
        fl = bez((X(30), tip + 6), (X(52), tip + 30), (X(70), tip + 62), (X(80), tip + 100), 20)
        s.ridge(fl, r=7, a=-12 * fold)                                       # a snarl's fold
        s.blob((X(44), tip + 8), 22 * k, 16, 6)
    else:
        s.blob((X(26), ey - 104), 18 * k, 26, 9)                             # the knot of grief
        s.ridge([(X(4), top + 74), (X(50), top + 64), (X(98), top + 78)], r=6, a=-3.5)
        s.blob((ex, ey + 4), 70 * k, 50, -18)                                # eye socket
        if g["eye"] == "open":
            s.ridge(push(f["up"], f["eye_c"], 9), r=10, a=8)                 # heavy upper lid
            s.ridge(push(f["lo"], f["eye_c"], 10), r=10, a=5)                # swelling under the eye
        s.blob((X(100), ey + 112), 56 * k, 50, 15)                           # cheek, fallen
        s.blob((X(140), ey + 152), 30 * k, 50, -8)
        fl = bez((X(34), tip + 14), (X(52), tip + 40), (X(72), tip + 70), (X(92), tip + 102), 20)
        s.ridge(fl, r=8, a=-7 * fold)
        s.blob((X(10), chin - 46), 26 * k, 18, 6)                            # the trembling chin
    if g["eye"] == "sealed":
        s.blob(f["eye_c"], g["ew"] * 0.95, 24, 11)                           # the lid over the eye
        s.ridge(push(f["lash"], f["eye_c"], 7), r=7, a=3)
    if holes and g["eye"] == "open":
        s.hole(f["eye"], 9, 11)
    if not center:
        return
    s.blob((CX, ey - 52), 24 * k, 18, 5)
    nose(s, ey - 40, tip, width=k ** 0.5, bridge=nose_k)
    if g["mouth"] == "open":
        s.ridge(push(f["mu"], f["mouth_c"], 8), r=9, a=7)
        s.ridge(push(f["ml"], f["mouth_c"], 9), r=11, a=9)
    elif g["mouth"] == "closed":
        s.ridge(shift(f["mid"], 9), r=9, a=6)
        s.ridge(shift(f["mid"], -10), r=11, a=8)
    s.blob((CX, chin - 24), 42 * k, 22, 9)
    if holes and g["mouth"] == "open":
        s.hole(f["mouth"], 10, 12)


def carve_details(s, g, f):
    """Fine cuts made after any faceting: the lash line of a sealed eye, the line between closed lips."""
    if g["eye"] == "sealed":
        s.groove_line(f["lash"], 2.6, 6, soft=0.6)
    if g["mouth"] == "closed":
        s.groove_line(f["mid"], 2.4, 5, soft=0.8)


def walk(start, heading, steps, step, wobble, seed, bounds=None):
    """A crack: a jittered walk, as a list of points."""
    g = rng(seed)
    pts = [start]
    h = heading
    for _ in range(steps):
        h += g.uniform(-wobble, wobble)
        p = (pts[-1][0] + step * math.cos(math.radians(h)), pts[-1][1] + step * math.sin(math.radians(h)))
        if bounds is not None and not bounds.contains(Point(p)):
            break
        pts.append(p)
    return pts


def broken_seam(seed, top, bottom, reach=14.0):
    """A broken edge down the middle: uneven steps, a few big bites, fine chipping between."""
    g = rng(seed)
    pts, y, x = [(CX, top - 40)], top - 6.0, CX
    while y < bottom + 6:
        step = g.uniform(10, 34)
        x = CX + (x - CX) * 0.35 + g.uniform(-reach, reach)
        if g.random() < 0.18:
            x += g.choice((-1, 1)) * g.uniform(10, 18)
        pts.append((x, y))
        y += step
    pts.append((CX, bottom + 44))
    fine = [pts[0]]
    for i in range(1, len(pts)):
        a, b = pts[i - 1], pts[i]
        for k in (1, 2):
            t = k / 3
            fine.append((a[0] + (b[0] - a[0]) * t + g.uniform(-2.5, 2.5), a[1] + (b[1] - a[1]) * t + g.uniform(-1.5, 1.5)))
        fine.append(b)
    return fine


def moon_phase(c, r, phase, lit, dark):
    """A moon disc: phase 0 new, 0.5 full (waxing lights the right side)."""
    out = [circle(c, r + 1.2, fill=darken(dark, 0.4)), circle(c, r, fill=dark)]
    if 0.02 < phase < 0.98 and abs(phase - 0.5) > 0.02:
        k = math.cos(phase * 2 * math.pi)
        side = 1 if phase < 0.5 else -1
        pts = []
        for i in range(25):
            a = -math.pi / 2 + math.pi * i / 24
            pts.append((c[0] + side * r * math.cos(a), c[1] + r * math.sin(a)))
        for i in range(25):
            a = math.pi / 2 - math.pi * i / 24
            pts.append((c[0] + side * r * k * math.cos(a), c[1] + r * math.sin(a)))
        out.append(path(poly(pts), fill=lit))
    elif abs(phase - 0.5) <= 0.02:
        out.append(circle(c, r, fill=lit))
    return out


def hex_pts(c, r, rot=0.0):
    return [(c[0] + r * math.cos(math.radians(rot + 60 * k)), c[1] + r * math.sin(math.radians(rot + 60 * k))) for k in range(6)]


def hex_stud(c, r, m):
    out = [path(poly(hex_pts((c[0] + 1, c[1] + 1.6), r + 2, 30)), fill=m.ink, opacity="0.8")]
    out += crystal(hex_pts(c, r, 30), (c[0] - r * 0.12, c[1] - r * 0.16), ramp_of(m), core=0, line=m.spark)
    out.append(circle((c[0] - r * 0.2, c[1] - r * 0.25), r * 0.18, fill=m.spark, opacity="0.9"))
    return out


def laugh_rays(origin, side, m, size=1.0):
    """Three short gold rays at the outer corner of a laughing eye (its crow's feet)."""
    out = []
    for k, (a, L) in enumerate(((-42, 17), (-4, 23), (34, 16))):
        ang = math.radians((180 if side < 0 else 0) + side * a)
        p0 = (origin[0] + math.cos(ang) * 14 * size, origin[1] + math.sin(ang) * 14 * size)
        p1 = (origin[0] + math.cos(ang) * (14 + L) * size, origin[1] + math.sin(ang) * (14 + L) * size)
        out += inlay([p0, p1], 4 * size, m, prof=lambda t: 4 * size * (1 - t) ** 0.9 + 0.5)
    return out
