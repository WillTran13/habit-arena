"""Rank masks: a sculpted porcelain face per tier, rimmed and inlaid in metal, with the Ember
(the reward currency's cut flame-crystal) burning inside every one.

Ranks one to seven are half faces, split down the middle. Laughing halves keep the viewer's
left, crying halves the right (comedy sits on the left in the classic pair). They alternate the
way building a habit does, struggle then reward:
  Iron      cries   starting hurts         raw stoneware; the missing half is a bare iron frame
  Bronze    laughs  the first wins         matte bisque; the missing half is a bronze hex lattice
  Silver    cries   the plateau            qingbai porcelain; the missing half is the moon's dark side
  Gold      laughs  the breakthrough       ivory glaze, gold-thread crackle; the missing half is a sunrise
  Platinum  cries   what mastery costs     celadon; the missing half has broken into shards held by gold
  Emerald   laughs  growth
  Diamond   cries   pressure makes diamonds
Master, Grandmaster and Challenger are full faces: hard earned, the finale.

The missing half's eye is always the tier's element (a coal, a hex ember, the moon, the sun, a gem).

Each emblem is planned in layers, back to front: aura and dust, the back ornament (the tier's
silhouette), the missing half, the ember behind the holes, the sculpted face, the metal work,
gems and glints.

Run: python3 apple/Art/masks.py OUT_DIR [Tier ...]   (writes one SVG per tier)
"""

import math
import os
import sys

from shapely.geometry import Point, Polygon

from kit import circle, group, linear, path, poly, radial, rng, svg
from metal import (GOLDM, Metal, bez, darken, edge_normal_out, area, feather, frame, gem_colors, mix,
                   offset, resample, sparkle, spine_shape, tone, densify, reflect, rivet, bevel_band, meander_along)
from porcelain import Material, Sculpt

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
    """Where a laughing or a crying half puts its features (the right side's numbers)."""
    if mood == "laugh":
        g = dict(ex=86, ey=446, ew=56, up=50, lo=-12, idy=8, ody=2, tip=532, my=600, mw=94, mup=-4, mlo=80, mcd=-28)
    else:
        g = dict(ex=86, ey=458, ew=54, up=24, lo=22, idy=-14, ody=17, tip=540, my=636, mw=82, mup=42, mlo=-10, mcd=24)
    g.update(open=True, top=282, chin=724, dy=0.0)
    g.update(kw)
    for k in ("ey", "tip", "my"):
        g[k] += g["dy"]
    return g


def features(mood, sd, g):
    """The eye, brow and mouth curves for one side."""
    eye, up, lo = eye_shape(g["ex"], g["ey"], g["ew"], g["up"], g["lo"], g["idy"], g["ody"], side=sd)
    ey = g["ey"]
    if mood == "laugh":
        brow = [(CX + sd * 24, ey - 44), (CX + sd * 60, ey - 76), (CX + sd * 104, ey - 90), (CX + sd * 150, ey - 76), (CX + sd * 172, ey - 54)]
    else:
        brow = [(CX + sd * 18, ey - 92), (CX + sd * 56, ey - 82), (CX + sd * 102, ey - 62), (CX + sd * 146, ey - 42), (CX + sd * 168, ey - 30)]
    brow = spline(brow, False, 6)
    f = dict(eye=eye, up=up, lo=lo, eye_c=centroid(eye), brow=brow,
             outer=(CX + sd * (g["ex"] + g["ew"]), ey + g["ody"]), inner=(CX + sd * (g["ex"] - g["ew"]), ey + g["idy"]))
    if g["open"]:
        mouth, mu, ml = mouth_shape(g["my"], g["mw"], g["mup"], g["mlo"], g["mcd"])
        f.update(mouth=mouth, mu=mu, ml=ml, mouth_c=centroid(mouth))
    else:
        if mood == "laugh":
            mid = bez((CX - g["mw"], g["my"] - 16), (CX - g["mw"] * 0.4, g["my"] + 8), (CX + g["mw"] * 0.4, g["my"] + 8), (CX + g["mw"], g["my"] - 16), 30)
        else:
            mid = bez((CX - g["mw"], g["my"] + 18), (CX - g["mw"] * 0.4, g["my"] - 6), (CX + g["mw"] * 0.4, g["my"] - 6), (CX + g["mw"], g["my"] + 18), 30)
        f.update(mid=mid, mouth_c=(CX, g["my"]))
    return f


def sculpt_half(s, mood, sd, g, f, holes=True, fold=1.0):
    """Model one side's expression into the height map."""
    ey, tip, top, chin = g["ey"], g["tip"], g["top"], g["chin"]
    s.blob((CX + sd * 70, top + 62), 74, 46, 8)
    s.ridge(f["brow"], r=15 if mood == "laugh" else 14, a=lambda t: 11 * math.sin(math.pi * t) ** 0.6 + 3)
    if mood == "laugh":
        s.blob((CX + sd * g["ex"], ey), 70, 46, -16)                          # eye socket
        s.ridge(push(f["lo"], f["eye_c"], 9), r=11, a=9)                     # lower lid, pushed up
        s.blob((CX + sd * (g["ex"] + 8), ey + 82), 60, 46, 28)               # apple of the cheek
        s.blob((CX + sd * 150, ey + 24), 38, 70, 10)                         # cheekbone
        s.blob((CX + sd * 176, ey - 46), 26, 60, -9)                         # temple
        fl = bez((CX + sd * 36, tip + 16), (CX + sd * 62, tip + 28), (CX + sd * 96, tip + 48), (CX + sd * 118, tip + 86), 20)
        s.ridge(fl, r=8, a=-10 * fold)                                       # smile fold
    else:
        s.blob((CX + sd * 26, ey - 104), 18, 26, 9)                          # the knot of grief
        s.ridge([(CX + sd * 4, top + 74), (CX + sd * 50, top + 64), (CX + sd * 98, top + 78)], r=6, a=-3.5)
        s.blob((CX + sd * g["ex"], ey + 4), 70, 50, -18)                     # eye socket
        s.ridge(push(f["up"], f["eye_c"], 9), r=10, a=8)                     # heavy upper lid
        s.ridge(push(f["lo"], f["eye_c"], 10), r=10, a=5)                    # swelling under the eye
        s.blob((CX + sd * 100, ey + 112), 56, 50, 15)                        # cheek, fallen
        s.blob((CX + sd * 140, ey + 152), 30, 50, -8)
        fl = bez((CX + sd * 34, tip + 14), (CX + sd * 52, tip + 40), (CX + sd * 72, tip + 70), (CX + sd * 92, tip + 102), 20)
        s.ridge(fl, r=8, a=-7 * fold)
        s.blob((CX + sd * 10, chin - 46), 26, 18, 6)                         # the trembling chin
    s.blob((CX, ey - 52), 24, 18, 5)
    nose(s, ey - 40, tip)
    if g["open"]:
        s.ridge(push(f["mu"], f["mouth_c"], 8), r=9, a=7)
        s.ridge(push(f["ml"], f["mouth_c"], 9), r=11, a=9)
    else:
        s.ridge(shift(f["mid"], 9), r=9, a=6)
        s.ridge(shift(f["mid"], -10), r=11, a=8)
        s.groove_line(f["mid"], 2.4, 5, soft=0.8)
    s.blob((CX, chin - 24), 42, 22, 9)
    if holes:
        s.hole(f["eye"], 9, 11)
        if g["open"]:
            s.hole(f["mouth"], 10, 12)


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


# --- Iron: tears at the start ---------------------------------------------------------------------

IRON = Metal("#AEB5BF", "#565C65", "#1E2227")


def iron_tier(A):
    sd = 1
    right = [(CX, 286), (CX + 92, 282), (CX + 160, 298), (CX + 190, 356), (CX + 194, 456), (CX + 180, 560),
             (CX + 144, 642), (CX + 88, 702), (CX, 724)]
    out = face_outline(right)
    g = mood_geo("cry", open=False, top=282, chin=724, mw=70)
    f = features("cry", sd, g)
    seam = broken_seam(19, 282, 724)
    left, kept = split_face(out, seam)
    s = Sculpt(out, S=2.5)
    s.cut(half_plane(seam, -1))
    base_form(s, CX, 282, 724, 194, depth=118, edge=18)
    sculpt_half(s, "cry", sd, g, f)
    ec = f["eye_c"]
    trail = bez((ec[0] + 22, ec[1] + 20), (ec[0] + 34, ec[1] + 60), (ec[0] + 22, ec[1] + 100), (ec[0] + 32, ec[1] + 138), 26)
    s.groove_line(trail, 3.0, 4.5, soft=0.6)
    for k, (st, hd) in enumerate((((CX + 120, 296), 104), ((CX + 184, 524), 166))):
        crack = walk(st, hd, 9, 12, 26, 40 + k)
        s.groove_line(crack, 1.5, 3.0, soft=0.4)
    def stone(sc):
        sc.z += sc.noise(0.9, 3) * 0.14 + sc.noise(16, 4) * 1.8 + sc.noise(5, 5) * 0.16
        sc.mult = 1 - 0.55 * sc.speckle(620, 0.3, 1.15, 5)
        sc.paint(sc.speckle(120, 0.7, 2.4, 6), "#7E4020", 0.55)
    stone(s)
    mat = Material("#101215", "#50555D", "#A3A9B2", spec=0.22, spec_p=36, sheen=0.06, sheen_p=6, wrap=0.32, ambient=0.12,
                   rim="#93A7BE", rim_k=0.32, rim_p=2.6, bounce="#FF6A1E", bounce_k=0.22, ao_r=8, ao_k=0.11)
    face = s.image(mat)
    s2 = Sculpt(out, S=2.5)
    s2.cut(half_plane(seam, 1))
    base_form(s2, CX, 282, 724, 194, depth=118, edge=18)
    stone(s2)
    A.defs.append(s2.image(mat, id="ironshell"))

    C0 = (CX, 502)
    back = aura(A, C0, 470, "#56657A", 0.3) + aura(A, (CX, 790), 330, "#FF6A1E", 0.16)
    back += dust(C0, 300, 470, 60, "#9FB0C4", 8)
    g2 = rng(29)
    # the broken ring: forged, cracked open, its ends still hot
    for a0, a1 in ((-150, -40), (-28, 62), (80, 194)):
        arc = circle_pts(C0, 300, 80, a0, a1)
        back += gild(A, arc, 21, IRON)
        for k in range(int((a1 - a0) / 7)):
            a = a0 + 3 + k * 7 + g2.uniform(-1.5, 1.5)
            w = g2.uniform(3, 6)
            q = [(C0[0] + rr * math.cos(math.radians(aa)), C0[1] + rr * math.sin(math.radians(aa)))
                 for rr, aa in ((291, a), (291, a + w), (309, a + w), (309, a))]
            back.append(path(poly(q), fill=IRON.ink if k % 2 else IRON.light, opacity=f"{g2.uniform(0.08, 0.2):.2f}"))
        back.append(path(poly(circle_pts(C0, 292, 80, a0 + 1, a1 - 1), close=False), fill="none", stroke=IRON.ink, stroke_width="1.2", opacity="0.7"))
        for a in range(int(a0) + 9, int(a1) - 4, 22):
            back += rivet((C0[0] + 300 * math.cos(math.radians(a)), C0[1] + 300 * math.sin(math.radians(a))), 3.6, IRON)
        for a in (a0, a1):
            p = (C0[0] + 300 * math.cos(math.radians(a)), C0[1] + 300 * math.sin(math.radians(a)))
            back += [circle(p, 24, fill="#FF5A14", opacity="0.5", filter="url(#bloom)"),
                     circle(p, 10, fill="#FF8A2A", opacity="0.9", filter="url(#haze)"), circle(p, 4.5, fill="#FFD28A"), circle(p, 2, fill="#FFF6DC")]
    # the missing half: the face's wire frame, not yet built
    larc = half_arc(out, -1)
    wire = []
    wire += gild(A, larc, 8, IRON)
    xs330, xs = x_at(seam, 334), x_at(larc, 356)
    forehead = bez((xs330 - 4, 334), (CX - 60, 312), (CX - 130, 314), (xs + 2, 356), 30)
    contour = [p for p in shift(larc, 58) if 350 < p[1] < 664]
    cheek = bez((CX - 104, f["eye_c"][1] + 58), (CX - 78, 560), (CX - 52, 584), (CX - 64, 640), 24)
    wire += gild(A, forehead, 4.6, IRON)
    wire += gild(A, contour, 4.6, IRON)
    wire += gild(A, mir(f["brow"]), 5.2, IRON)
    eye_m = mir(f["eye"])
    em = centroid(eye_m)
    wire += gild(A, eye_m, 5.2, IRON, closed=True)
    wire += gild(A, cheek, 4.2, IRON)
    wire += gild(A, mir([p for p in f["mid"] if p[0] >= CX - 2]), 4.6, IRON)
    jaw = bez((x_at(larc, 610) + 4, 610), (CX - 120, 660), (CX - 60, 700), (x_at(seam, 712) - 6, 712), 24)
    wire += gild(A, jaw, 4.2, IRON)
    for p in (forehead[0], forehead[-1], contour[0], contour[-1], mir(f["brow"])[0], mir(f["brow"])[-1], cheek[0], jaw[0], jaw[-1]):
        wire += rivet(p, 4.6, IRON)
    coal = [(em[0] + (x - em[0]) * 0.74, em[1] + (y - em[1]) * 0.62) for x, y in resample(eye_m + [eye_m[0]], 9)[:-1]]
    wire += [circle(em, 44, fill="#FF5A14", opacity="0.55", filter="url(#bloom)")]
    wire += crystal(coal, (em[0] - 6, em[1] - 3), EMBER, core=0.8, A=A)
    # bits of stone falling away from the break
    chips = []
    gc = rng(77)
    for k, (y, sz, dx, dy, rot) in enumerate(((360, 17, -20, 10, -14), (452, 12, -34, 16, 22), (520, 21, -18, 12, -9),
                                              (598, 11, -40, 22, 30), (664, 15, -26, 16, -20), (420, 7, -52, 30, 40))):
        x = x_at(seam, y) - sz * 0.45
        pts = [(x + sz * gc.uniform(0.6, 1.0) * math.cos(math.radians(a + gc.uniform(-14, 14))),
                y + sz * gc.uniform(0.6, 1.0) * math.sin(math.radians(a + gc.uniform(-14, 14)))) for a in range(0, 360, 60)]
        tr = f"translate({dx},{dy}) rotate({rot} {x:.1f} {y:.1f})"
        chips.append(group([group(['<use href="#ironshell"/>'], clip_path=clip(A, pts)),
                            group([path(poly(pts), fill="none", stroke="#08090B", stroke_width="1.2", opacity="0.6")], clip_path=clip(A, half_plane(seam, -1)))],
                           transform=tr))
    # the tear: an ember running down the stone
    tear = [group([path(poly(trail, close=False), fill="none", stroke="#FF6A14", stroke_width="5", stroke_linecap="round")], filter="url(#glow)"),
            path(poly(trail, close=False), fill="none", stroke="#FFC46A", stroke_width="2.2", stroke_linecap="round"),
            path(poly(trail, close=False), fill="none", stroke="#FFF4D6", stroke_width="0.9", stroke_linecap="round")]
    dp = (trail[-1][0] + 1, trail[-1][1] + 23)
    tear += [circle(dp, 32, fill="#FF5A14", opacity="0.55", filter="url(#bloom)")]
    tear += crystal(drop(dp, 11.5, 27, 6), (dp[0] - 3, dp[1] - 4), EMBER, core=0.9, A=A)
    holes = group(ember_hole(A, f["eye"], "#FF8A2A", 0.9), clip_path=clip(A, kept))
    sparks = []
    for _ in range(30):
        x, y = g2.uniform(CX - 270, CX + 230), g2.uniform(160, 470)
        rr = g2.uniform(0.8, 2.4)
        sparks += [circle((x, y), rr * 2.8, fill="#FF6A1E", opacity="0.3", filter="url(#haze)"), circle((x, y), rr, fill="#FFD08A", opacity=f"{g2.uniform(0.5, 1):.2f}")]
    body = [group(wire, filter="url(#lift)"), holes, face, group(chips, filter="url(#lift)"), group(tear)]
    return back, body + sparks


# --- Bronze: the first wins --------------------------------------------------------------------------

BRONZE = Metal("#EDC59A", "#A9713F", "#56341B")


def bronze_tier(A):
    sd = -1
    right = [(CX, 282), (CX + 100, 280), (CX + 168, 306), (CX + 192, 392), (CX + 188, 496), (CX + 160, 596),
             (CX + 108, 676), (CX + 44, 716), (CX, 724)]
    out = face_outline(right)
    g = mood_geo("laugh", top=280, chin=724, ew=54, up=44, lo=-10, mw=86, mlo=62, mcd=-22)
    f = features("laugh", sd, g)
    seam = [(CX, 236), (CX, 776)]
    kept, other = split_face(out, seam)
    s = Sculpt(out, S=2.5)
    s.cut(half_plane(seam, 1))
    base_form(s, CX, 280, 724, 192, depth=124, edge=22)
    sculpt_half(s, "laugh", sd, g, f)
    s.paint(s.speckle(900, 0.2, 0.5, 9), "#B8957A", 0.16)
    mat = Material("#2E1F14", "#C4A080", "#FCEEDD", spec=0.18, spec_p=46, sheen=0.1, sheen_p=7, wrap=0.28, ambient=0.1,
                   rim="#FFB070", rim_k=0.42, rim_p=2.4, bounce="#FF8A3A", bounce_k=0.1, ao_r=9, ao_k=0.09)
    face = s.image(mat, relief=1.15)

    C0 = (CX, 502)
    back = aura(A, C0, 470, "#B5733A", 0.32)
    back += dust(C0, 300, 470, 80, "#F2C89A", 12)
    back += ring(C0, 300, BRONZE, widths=(6, 13, 5))
    back.append(path(poly(circle_pts(C0, 287.5)), fill="none", stroke="#1A0F08", stroke_width="11"))
    back += meander_along(circle_pts(C0, 293, 360), BRONZE, height=11, unit=20)
    for k in range(6):
        a = math.radians(-90 + k * 60)
        p = (C0[0] + 287.5 * math.cos(a), C0[1] + 287.5 * math.sin(a))
        if k == 3:
            continue
        back += hex_stud(p, 11, BRONZE)
    for k in range(6):
        a = math.radians(-60 + k * 60 + 30)
        for da in (-9, 9):
            p = (C0[0] + 287.5 * math.cos(a + math.radians(da)), C0[1] + 287.5 * math.sin(a + math.radians(da)))
            back += rivet(p, 2.8, BRONZE)
    bot = (CX, C0[1] + 287.5)
    back += [circle(bot, 40, fill="#FF6A1E", opacity="0.5", filter="url(#bloom)")]
    back += gild(A, hex_pts(bot, 24, 30), 6, BRONZE, closed=True)
    back += crystal(hex_pts(bot, 19, 30), (bot[0] - 3, bot[1] - 4), EMBER, core=0.8, A=A)
    # the missing half: a bronze lattice of hexes, an ember at its eye
    eye_m = mir(f["eye"])
    eye_c = centroid(eye_m)
    mouth_m = mir(f["mouth"])
    region = Polygon(other).buffer(-10)
    avoid = Polygon(hex_pts(eye_c, 42, 30)).union(Polygon(mouth_m).buffer(7))
    reg = [tuple(p) for p in region.exterior.coords[:-1]]
    plate = [path(poly(reg), fill=f"url(#{A.band(BRONZE)})"), path(poly(reg), fill=BRONZE.lo, opacity="0.4")]
    cells = []
    R = 16.5
    gx = rng(31)
    for col in range(-2, 18):
        for row in range(-2, 34):
            c = (CX + 6 + col * 1.5 * R, 268 + row * math.sqrt(3) * R + (col % 2) * math.sqrt(3) / 2 * R)
            hp = Polygon(hex_pts(c, R - 2.6)).intersection(region)
            if hp.is_empty or hp.geom_type != "Polygon" or hp.area < 0.42 * (2.6 * (R - 2.6) ** 2) or hp.intersects(avoid):
                continue
            pts = densify([tuple(p) for p in hp.exterior.coords[:-1]], 2.5)
            cells += bevel_band(offset(pts, -2.4), pts, BRONZE, facing="in")
            d = math.dist(c, eye_c)
            if d < 100 and gx.random() < 0.9 - d / 140:
                gid = A.uid("hx")
                A.defs.append(radial(gid, [(0, "#FFE9A8", 1), (0.5, "#F28A12", 0.95), (1, "#8F2108", 0.95)], cx=0.45, cy=0.4, r=0.7))
                cells += [path(poly(pts), fill=f"url(#{gid})", opacity=f"{max(0.3, 1 - d / 125):.2f}"),
                          path(poly(pts), fill="none", stroke="#FFF3CF", stroke_width="0.6", opacity="0.4")]
            else:
                cells += [path(poly(pts), fill="#0B0807"), path(poly(offset(pts, 1.2)), fill="none", stroke="#000000", stroke_width="1.6", opacity="0.4")]
    patina = []
    for _ in range(80):
        x, y = gx.uniform(CX, CX + 200), gx.uniform(280, 720)
        if region.contains(Point(x, y)):
            patina.append(circle((x, y), gx.uniform(0.7, 2.0), fill="#5FB39C", opacity=f"{gx.uniform(0.22, 0.5):.2f}"))
    lattice = plate + cells + patina
    lattice += ember_hole(A, mouth_m, "#FF9A2E", 0.85)
    lattice += gild(A, kept_run(mouth_m, other) or mouth_m, 5.5, BRONZE)
    lattice += [circle(eye_c, 48, fill="#FF6A1E", opacity="0.5", filter="url(#bloom)")]
    lattice += gild(A, hex_pts(eye_c, 35, 30), 6, BRONZE, closed=True)
    lattice += crystal(hex_pts(eye_c, 30, 30), (eye_c[0] - 4, eye_c[1] - 5), EMBER, core=0.8, A=A)
    lattice += brow_inlay(A, mir(f["brow"]), 9, BRONZE)
    holes = []
    holes += ember_hole(A, f["eye"], "#FFB03A", 0.9)
    holes += ember_hole(A, f["mouth"], "#FF9A2E", 0.85)
    holes = group(holes, clip_path=clip(A, kept))
    front = []
    rim, _ = frame(out, BRONZE, widths=(5, 10, 4), step=3)
    front += rim
    front += gild(A, [(CX, 288), (CX, 718)], 9, BRONZE)
    for yy in range(312, 712, 50):
        front += rivet((CX, yy), 3.4, BRONZE)
    front += gild(A, f["eye"], 5, BRONZE, closed=True)
    front += gild(A, kept_run(f["mouth"], kept), 5.5, BRONZE)
    front += brow_inlay(A, f["brow"], 9, BRONZE)
    sparks = glints([(CX - 214, 318, 10, 0.85), (CX + 4, 290, 7, 0.7), (CX - 296, 430, 8, 0.6), (eye_c[0] - 18, eye_c[1] - 22, 9, 0.9),
                     (bot[0] - 8, bot[1] - 10, 8, 0.85)])
    body = [group(lattice, filter="url(#lift)"), holes, face, group(front)]
    return back, body + sparks


# --- Silver: the plateau, the Moon -------------------------------------------------------------------

SILVER = Metal("#F6F8FA", "#AAB5C2", "#56606E")


def silver_tier(A):
    sd = 1
    right = [(CX, 284), (CX + 104, 290), (CX + 168, 338), (CX + 194, 428), (CX + 188, 528), (CX + 154, 618),
             (CX + 96, 684), (CX, 712)]
    out = face_outline(right)
    g = mood_geo("cry", open=False, top=284, chin=712, up=12, lo=24, idy=-8, ody=12, mw=52, my=628, dy=-4)
    f = features("cry", sd, g)
    seam = bez((CX, 236), (CX - 46, 400), (CX - 46, 600), (CX, 760), 48)
    night, kept = split_face(out, seam)
    s = Sculpt(out, S=2.5)
    s.cut(half_plane(seam, -1))
    base_form(s, CX, 284, 712, 194, depth=126, edge=22)
    sculpt_half(s, "cry", sd, g, f, fold=0.7)
    ec = f["eye_c"]
    trail = bez((ec[0] + 30, ec[1] + 14), (ec[0] + 36, ec[1] + 50), (ec[0] + 28, ec[1] + 84), (ec[0] + 34, ec[1] + 116), 24)
    s.groove_line(trail, 3.0, 3.0, soft=0.7)
    mat = Material("#1B2333", "#C9D3DF", "#FFFFFF", spec=1.0, spec_p=320, sheen=0.08, sheen_p=10, wrap=0.24, ambient=0.1,
                   rim="#B9D3FF", rim_k=0.38, rim_p=2.4, bounce="#5E7FB8", bounce_k=0.08, ao_r=9, ao_k=0.08,
                   pool="#7FAEE0", pool_k=0.42, pool_lo=0.8, pool_hi=4.2)
    face = s.image(mat)

    C0 = (CX, 500)
    back = aura(A, C0, 480, "#6E86B8", 0.3)
    back += dust(C0, 290, 480, 130, "#DCE8FF", 14)
    back += gild(A, circle_pts(C0, 318), 4.5, SILVER, closed=True)
    back += gild(A, circle_pts(C0, 288), 3.2, SILVER, closed=True)
    for k in range(72):
        a = math.radians(k * 5)
        L = 22 if k % 9 == 0 else (14 if k % 3 == 0 else 8)
        p0 = (C0[0] + 292 * math.cos(a), C0[1] + 292 * math.sin(a))
        p1 = (C0[0] + (292 + L) * math.cos(a), C0[1] + (292 + L) * math.sin(a))
        back.append(path(poly([p0, p1], close=False), stroke=SILVER.light if k % 3 == 0 else SILVER.mid, stroke_width="1.6" if k % 9 == 0 else "1.0"))
    for k in range(8):
        a = math.radians(-90 + k * 45)
        p = (C0[0] + 342 * math.cos(a), C0[1] + 342 * math.sin(a))
        ph = (0.5 + k / 8) % 1.0
        back += [circle(p, 13.5, fill="none", stroke=SILVER.mid, stroke_width="1.4")]
        back += moon_phase(p, 10, ph, "#EEF4FF", "#1A2646")
    orbit = [(C0[0] + 382 * math.cos(math.radians(a)), C0[1] + 112 * math.sin(math.radians(a))) for a in range(0, 361, 3)]
    back.append(group([path(poly(orbit), fill="none", stroke=SILVER.light, stroke_width="1.4", opacity="0.55")], transform=f"rotate(-22 {C0[0]} {C0[1]})"))
    back.append(group(moon_phase((C0[0] + 382 * math.cos(math.radians(200)), C0[1] + 112 * math.sin(math.radians(200))), 7, 0.5, "#FFFFFF", "#1A2646"),
                      transform=f"rotate(-22 {C0[0]} {C0[1]})"))
    gid = A.uid("night")
    eye_m = mir(f["eye"])
    em = centroid(eye_m)
    A.defs.append(radial(gid, [(0, "#22386C", 1), (0.5, "#13204A", 1), (1, "#0A1230", 1)], cx=em[0], cy=em[1] + 30, r=260, units="userSpaceOnUse"))
    tgid = A.uid("term")
    A.defs.append(linear(tgid, [(0, "#4A6BB0", 0), (0.8, "#4A6BB0", 0.0), (1, "#7FA0E0", 0.5)], x1=CX - 200, y1=0, x2=CX - 30, y2=0, units="userSpaceOnUse"))
    sky = [path(poly(night), fill=f"url(#{gid})"), path(poly(night), fill=f"url(#{tgid})")]
    NP = Polygon(night).buffer(-8)
    g3 = rng(41)
    for _ in range(150):
        x, y = g3.uniform(CX - 200, CX), g3.uniform(280, 716)
        if NP.contains(Point(x, y)):
            rr = g3.uniform(0.4, 1.5)
            sky.append(circle((x, y), rr, fill="#EAF1FF", opacity=f"{g3.uniform(0.3, 0.95):.2f}"))

    def constellation(pts, closed=False, r=1.9):
        o = [path(poly(pts, close=closed), fill="none", stroke="#CFE0FF", stroke_width="0.9", opacity="0.55")]
        for p in pts:
            o += [circle(p, r * 2.6, fill="#BFD6FF", opacity="0.25", filter="url(#haze)"), circle(p, r, fill="#FFFFFF")]
        return o
    sky += constellation(resample(eye_m + [eye_m[0]], 9)[:-1], closed=True)
    sky += constellation(resample(mir(f["brow"]), 5), r=2.1)
    sky += constellation(resample(mir([p for p in f["mid"] if p[0] >= CX - 30]), 4))
    sky += constellation([(CX - 160, 500), (CX - 140, 560), (CX - 104, 604)], r=1.6)
    sky += [circle(em, 34, fill="#BFD6FF", opacity="0.45", filter="url(#bloom)")]
    mg = A.uid("moon")
    A.defs.append(radial(mg, [(0, "#FFFFFF", 1), (0.6, "#DDE8FF", 1), (1, "#9FB6E2", 1)], cx=0.4, cy=0.38, r=0.7))
    sky += [circle(em, 15, fill=f"url(#{mg})"), circle((em[0] + 4, em[1] - 3), 3.2, fill="#AFC2E6", opacity="0.6"),
            circle((em[0] - 5, em[1] + 5), 2.2, fill="#AFC2E6", opacity="0.55"), circle((em[0] + 6, em[1] + 6), 1.6, fill="#AFC2E6", opacity="0.5")]
    fall = bez((em[0] - 8, em[1] + 22), (em[0] - 14, em[1] + 60), (em[0] - 10, em[1] + 100), (em[0] - 18, em[1] + 140), 24)
    fg = A.uid("fall")
    A.defs.append(linear(fg, [(0, "#FFFFFF", 0), (1, "#FFFFFF", 0.95)], x1=fall[0][0], y1=fall[0][1], x2=fall[-1][0], y2=fall[-1][1], units="userSpaceOnUse"))
    sky += [path(poly(fall, close=False), fill="none", stroke=f"url(#{fg})", stroke_width="2.2", stroke_linecap="round"),
            circle(fall[-1], 7, fill="#BFD6FF", opacity="0.6", filter="url(#haze)"), sparkle(fall[-1], 7, "#FFFFFF", 1.0)]
    sky = [group(sky, clip_path=clip(A, night))]
    larc = half_arc(out, -1)
    sky += gild(A, larc, 3.2, SILVER)
    for p in resample(larc, 22)[1:-1]:
        sky += [circle(p, 1.7, fill="#FFFFFF", opacity="0.85")]
    holes = group(ember_hole(A, f["eye"], "#FFB03A", 0.8), clip_path=clip(A, kept))
    front = []
    rarc = half_arc(out, 1)
    front += arc_frame(rarc, SILVER, widths=(3.5, 7, 3), inward=-1)
    front += [group([path(poly(seam, close=False), fill="none", stroke="#BFD6FF", stroke_width="5", opacity="0.5")], filter="url(#haze)", clip_path=clip(A, out))]
    front += [group(gild(A, seam, 2.2, SILVER), clip_path=clip(A, out))]
    front += gild(A, f["eye"], 4.2, SILVER, closed=True)
    front += brow_inlay(A, f["brow"], 5.5, SILVER)
    front += inlay(trail, 6, SILVER, prof=lambda t: 1.5 + 4 * t)
    tp = (trail[-1][0] + 1, trail[-1][1] + 18)
    front += [circle(tp, 18, fill="#BFD6FF", opacity="0.55", filter="url(#bloom)")]
    front += crystal(drop(tp, 9.5, 22, 6), (tp[0] - 2, tp[1] - 3), ["#1A2646", "#2E4478", "#4F6FB0", "#7E9CD6", "#A9C1EC", "#CFE0FF", "#EDF4FF", "#FFFFFF"], core=0.9, A=A,
                     line="#FFFFFF")
    sparks = glints([(CX + 150, 318, 11, 0.9), (CX - 330, 300, 7, 0.7), (CX + 338, 560, 6, 0.6), (CX - 120, 360, 6, 0.8)])
    body = [group(sky, filter="url(#lift)"), holes, face, group(front)]
    return back, body + sparks


# --- Gold: the breakthrough, the sunrise -------------------------------------------------------------

def laurel(A, c, r, a_start, a_end, m, pairs=13, size=1.0, skip=0.1):
    """A laurel branch along an arc: a gilt stem, close leaf pairs Ember-cut, gold berries."""
    stem = circle_pts(c, r, 120, a_start, a_end)
    out = gild(A, stem, 5 * size, m)
    pal = ramp_of(m)
    berries = []
    for k in range(pairs):
        f_ = skip + (1 - skip) * k / pairs
        i = int(f_ * (len(stem) - 2))
        p, q = stem[i], stem[i + 1]
        h = math.degrees(math.atan2(q[1] - p[1], q[0] - p[0]))
        L = (56 - k * 1.5) * size
        W = (23 - k * 0.55) * size
        out += leaf_cut(p, h - 27, L, W, pal, bend=0.1)
        out += leaf_cut(p, h + 27, L * 0.94, W * 0.96, pal, bend=-0.1)
        if k % 3 == 1:
            for sgn in (1, -1):
                bp = (p[0] + math.cos(math.radians(h + sgn * 90)) * 13 * size, p[1] + math.sin(math.radians(h + sgn * 90)) * 13 * size)
                berries += [circle((bp[0] + 0.7, bp[1] + 1.1), 4.4 * size, fill=m.ink, opacity="0.8"),
                            circle(bp, 3.9 * size, fill=m.mid), circle((bp[0] - 1, bp[1] - 1.1), 2 * size, fill=m.hi),
                            circle((bp[0] - 1.4, bp[1] - 1.6), 0.9 * size, fill=m.spark)]
    tip = stem[-1]
    h = math.degrees(math.atan2(stem[-1][1] - stem[-2][1], stem[-1][0] - stem[-2][0]))
    out += leaf_cut(tip, h, 50 * size, 19 * size, pal)
    return out + berries


def gold_tier(A):
    m = GOLDM
    sd = -1
    right = [(CX, 304), (CX + 62, 274), (CX + 138, 278), (CX + 182, 318), (CX + 196, 404), (CX + 188, 496),
             (CX + 160, 590), (CX + 110, 664), (CX + 50, 708), (CX, 718)]
    out = face_outline(right)
    g = mood_geo("laugh", top=274, chin=718)
    f = features("laugh", sd, g)
    seam = [(CX, 236), (CX, 776)]
    kept, other = split_face(out, seam)
    s = Sculpt(out, S=2.5)
    s.cut(half_plane(seam, 1))
    base_form(s, CX, 274, 718, 196, depth=130, edge=24)
    sculpt_half(s, "laugh", sd, g, f)
    big = s.crackle(34, 0.7, 11)
    small = s.crackle(13, 0.45, 12)
    s.mult = 1 - 0.16 * big
    s.paint(small, "#D2A24A", 0.22)
    mat = Material("#4E3E2C", "#D9C7AA", "#FFFBF0", spec=0.95, spec_p=260, sheen=0.07, sheen_p=9, wrap=0.22,
                   ambient=0.1, rim="#FFCF7A", rim_k=0.5, rim_p=2.2, bounce="#FF9F3A", bounce_k=0.12,
                   ao_r=10, ao_k=0.08, pool="#B08850", pool_k=0.35, pool_lo=0.8, pool_hi=5)
    face = s.image(mat, relief=1.25)

    C0 = (CX, 500)
    back = aura(A, C0, 480, "#E8A33A", 0.34)
    back += dust(C0, 330, 480, 100, "#FFE3A1", 5)
    back += ring(C0, 318, m, widths=(7, 15, 6), beads_n=84)
    wreath = []
    wreath += laurel(A, C0, 336, 98, -36, m)
    wreath += laurel(A, C0, 336, 82, 216, m)
    knot = gild(A, [(CX - 26, 838), (CX + 26, 838)], 11, m)
    knot += setting(A, (CX, 838), 12, m, "#FFE9A8", "#E2541A", prongs=4)
    eye_m = mir(f["eye"])
    sun = centroid(eye_m)
    sg = A.uid("dawn")
    A.defs.append(radial(sg, [(0, "#6A3E0A", 1), (0.45, "#2E1A05", 1), (1, "#160D03", 1)], cx=sun[0], cy=sun[1], r=300, units="userSpaceOnUse"))
    rays = [path(poly(other), fill=f"url(#{sg})")]
    for k in range(36):
        a = k * 10 + 5
        wide = k % 2 == 0
        hw = 3.2 if wide else 1.4
        r0, r1 = 26, (420 if wide else 330)
        ca = math.radians(a)
        b1 = (sun[0] + r0 * math.cos(math.radians(a - hw)), sun[1] + r0 * math.sin(math.radians(a - hw)))
        b2 = (sun[0] + r0 * math.cos(math.radians(a + hw)), sun[1] + r0 * math.sin(math.radians(a + hw)))
        ax = (sun[0] + r0 * math.cos(ca), sun[1] + r0 * math.sin(ca))
        tip = (sun[0] + r1 * math.cos(ca), sun[1] + r1 * math.sin(ca))
        rays += [path(poly([b1, tip, ax]), fill=m.at(tone(a - 90, 0.25, 0.98))), path(poly([ax, tip, b2]), fill=m.at(tone(a + 90, 0.25, 0.98)))]
    fade = A.uid("fade")
    A.defs.append(radial(fade, [(0, "#000000", 0), (0.3, "#000000", 0.05), (1, "#120A02", 0.8)], cx=sun[0], cy=sun[1], r=260, units="userSpaceOnUse"))
    rays.append(path(poly(other), fill=f"url(#{fade})"))
    mouth_m = mir(f["mouth"])
    rays += ember_hole(A, mouth_m, "#FF9A2E", 0.85)
    rays += gild(A, kept_run(mouth_m, other) or mouth_m, 6, m)
    rays += brow_inlay(A, mir(f["brow"]), 10, m)
    rays = [group(rays, clip_path=clip(A, other))]
    rays += [circle(sun, 58, fill="#FF9A2E", opacity="0.6", filter="url(#bloom)")]
    for p in circle_pts(sun, 27, 16)[:-1]:
        rays += [circle((p[0] + 0.6, p[1] + 0.9), 3.2, fill=m.ink, opacity="0.7"), circle(p, 2.8, fill=m.mid), circle((p[0] - 0.8, p[1] - 0.9), 1.2, fill=m.spark)]
    rays += setting(A, sun, 15, m, "#FFE9A8", "#E2541A", prongs=6, rot=30)
    holes = []
    holes += ember_hole(A, f["eye"], "#FFB627", 1.0)
    holes += ember_hole(A, f["mouth"], "#FF9A2E", 0.9)
    holes = group(holes, clip_path=clip(A, kept))
    front = []
    rim, _ = frame(out, m, widths=(5, 10, 4), step=3)
    front += rim
    front += gild(A, [(CX, 300), (CX, 714)], 8, m)
    front += beads([(CX, 316), (CX, 700)], 18, m, 2.6)
    front += gild(A, f["eye"], 5.2, m, closed=True)
    front += gild(A, kept_run(f["mouth"], kept), 6, m)
    front += brow_inlay(A, f["brow"], 10, m)
    front += laugh_rays(f["outer"], -1, m)
    crest = [circle((CX, 262), 60, fill="#FF8A1F", opacity="0.5", filter="url(#bloom)")]
    cup = bez((CX - 30, 286), (CX - 20, 310), (CX + 20, 310), (CX + 30, 286), 24)
    crest += gild(A, cup, 6, m)
    for sdd in (1, -1):
        crest += leaf_cut((CX + sdd * 26, 292), -90 + sdd * 62, 40, 15, ramp_of(m))
    crest.append(ember_mark(A, (CX, 250), 96))
    sparks = glints([(CX - 228, 300, 13, 0.9), (CX - 150, 286, 7, 0.8), (CX + 8, 196, 10, 0.95), (CX - 300, 470, 8, 0.7),
                     (CX + 286, 360, 7, 0.6), (sun[0] - 20, sun[1] - 24, 10, 0.9)])
    body = [group(rays, filter="url(#lift)"), holes, face, group(front), group(crest), group(knot)]
    return back + [group(wreath, filter="url(#lift)")], body + sparks


# --- Platinum: what mastery costs ----------------------------------------------------------------------

PLAT = Metal("#E6FBF6", "#8CCFC3", "#2C6862")
CELADON = ["#0B2E29", "#12473F", "#1E7F70", "#2FA894", "#62CDB9", "#9DEBDB", "#D2FFF6", "#FFFFFF"]


def fin(A, root, a_out, L, w, m, side, curl=0.6, enamel="#1E7F70", jewel=False):
    """A swept fin: out from the ring, curling up; teal enamel along it, a gold edge."""
    a = math.radians(a_out)
    mid = (root[0] + L * 0.5 * math.cos(a), root[1] + L * 0.5 * math.sin(a))
    tip = (root[0] + L * math.cos(a - side * curl * 0.9), root[1] + L * math.sin(a - side * curl * 0.9) - L * 0.18)
    sp = bez(root, (mid[0], mid[1] + L * 0.06), (tip[0] - side * L * 0.12, tip[1] + L * 0.2), tip, 30)
    prof = lambda t: w * math.sin(math.pi * min(1.0, 0.12 + 0.88 * t)) ** 0.6 * (1 - t) ** 0.35 + 0.6
    p, (lft, rgt, spn) = spine_shape(sp, prof, m, n=30, band=0.2)
    upper = lft if sum(q[1] for q in lft) < sum(q[1] for q in rgt) else rgt
    inner = [(u[0] * 0.5 + s_[0] * 0.5, u[1] * 0.5 + s_[1] * 0.5) for u, s_ in zip(upper, spn)][3:-5]
    inner2 = [(u[0] * 0.18 + s_[0] * 0.82, u[1] * 0.18 + s_[1] * 0.82) for u, s_ in zip(upper, spn)][3:-5]
    p += [path(poly(inner + list(reversed(inner2))), fill=enamel, opacity="0.9"),
          path(poly(inner + list(reversed(inner2))), fill="none", stroke=GOLDM.mid, stroke_width="1.1")]
    p += gild(A, upper[2:-2], 2.0, GOLDM)
    if jewel:
        q = spn[int(len(spn) * 0.42)]
        p += [circle(q, 14, fill="#5FE0C8", opacity="0.45", filter="url(#haze)")] + gem(q, 6.5, "#D2FFF6", "#3DA595")
    return p


def platinum_tier(A):
    sd = 1
    right = [(CX, 262), (CX + 96, 268), (CX + 150, 318), (CX + 172, 418), (CX + 166, 528), (CX + 140, 628),
             (CX + 92, 702), (CX + 38, 736), (CX, 742)]
    out = face_outline(right)
    g = mood_geo("cry", top=262, chin=742, dy=4, ew=52, mw=70, mup=38, mlo=-8, mcd=22, my=652)
    f = features("cry", sd, g)
    r = rng(5)
    seam, y = [(CX + 4, 224)], 262.0
    while y < 748:
        seam.append((CX + r.uniform(-16, 12), y))
        y += r.uniform(34, 52)
    seam.append((CX, 790))
    seam = spline(seam, False, 4)
    shards_poly, kept = split_face(out, seam)
    s = Sculpt(out, S=2.5)
    s.cut(half_plane(seam, -1))
    base_form(s, CX, 262, 742, 172, depth=126, edge=22)
    sculpt_half(s, "cry", sd, g, f)
    veins = []
    KP = Polygon(kept).buffer(-14)
    for k, (st, hd) in enumerate((((x_at(seam, 330) + 4, 330), -12), ((x_at(seam, 560) + 4, 560), 20), ((CX + 150, 640), 200))):
        v = walk(st, hd, 14, 12, 30, 60 + k, KP)
        if len(v) > 3:
            veins.append(v)
            s.groove_line(v, 2.0, 2.0, soft=0.5)
            br = walk(v[len(v) // 2], hd + (50 if k % 2 else -50), 5, 10, 25, 70 + k, KP)
            if len(br) > 2:
                veins.append(br)
                s.groove_line(br, 1.6, 1.6, soft=0.5)
    ec = f["eye_c"]
    trail = bez((ec[0] + 26, ec[1] + 18), (ec[0] + 34, ec[1] + 54), (ec[0] + 24, ec[1] + 92), (ec[0] + 30, ec[1] + 124), 24)
    s.groove_line(trail, 3.0, 2.6, soft=0.7)
    mat = Material("#11261F", "#C4D9D0", "#FFFFFF", spec=1.0, spec_p=300, sheen=0.08, sheen_p=10, wrap=0.26, ambient=0.1,
                   rim="#8FF0E0", rim_k=0.45, rim_p=2.3, bounce="#2FA894", bounce_k=0.12, ao_r=9, ao_k=0.08,
                   pool="#3E9E7C", pool_k=0.85, pool_lo=0.35, pool_hi=2.8)
    face = s.image(mat)
    s2 = Sculpt(out, S=2.0)
    s2.cut(half_plane(seam, 1))
    base_form(s2, CX, 262, 742, 172, depth=126, edge=22)
    f2 = features("cry", -1, g)
    s2.blob((CX - 84, f2["eye_c"][1] + 4), 70, 50, -14)
    s2.ridge(f2["brow"], r=14, a=lambda t: 10 * math.sin(math.pi * t) ** 0.6 + 3)
    s2.blob((CX - 100, g["ey"] + 110), 56, 50, 14)
    nose(s2, g["ey"] - 40, g["tip"])
    A.defs.append(s2.image(mat, id="plshell"))

    C0 = (CX, 500)
    back = aura(A, C0, 500, "#2FA894", 0.3)
    back += dust(C0, 300, 500, 120, "#BFFFF0", 21)
    fins = []
    for sdd in (1, -1):
        for k, (a_out, L, w) in enumerate(((-34, 250, 52), (-18, 218, 44), (-3, 182, 36), (12, 144, 28))):
            ang = a_out if sdd > 0 else 180 - a_out
            root = (C0[0] + 286 * math.cos(math.radians(ang)), C0[1] + 286 * math.sin(math.radians(ang)))
            fins.append(fin(A, root, ang, L, w, PLAT, sdd, curl=0.42 - k * 0.06, jewel=(k == 0)))
    fins = [x for fl in reversed(fins) for x in fl]
    back += [group(fins, filter="url(#lift)")]
    back += ring(C0, 304, PLAT, widths=(6, 12, 5), beads_n=72)
    crest = []
    p, _ = spine_shape([(CX, 290), (CX, 136)], feather(40, "spear"), PLAT, n=30, band=0.2)
    crest += [circle((CX, 226), 48, fill="#5FE0C8", opacity="0.4", filter="url(#bloom)")] + p
    crest += gild(A, [(CX + 15 * math.cos(math.radians(a)), 262 + 5 * math.sin(math.radians(a))) for a in range(0, 361, 10)], 3.4, GOLDM, closed=True)
    crest += setting(A, (CX, 226), 11, GOLDM, "#D2FFF6", "#3DA595", prongs=4)
    # the missing half: broken away, drifting, held by gold
    from shapely import voronoi_polygons, MultiPoint
    SP = Polygon(shards_poly)
    g4 = rng(9)
    seeds = []
    minx, miny, maxx, maxy = SP.bounds
    while len(seeds) < 10:
        q = (g4.uniform(minx, maxx), g4.uniform(miny, maxy))
        if SP.contains(Point(q)) and all(math.dist(q, s_) > 48 for s_ in seeds):
            seeds.append(q)
    cells = voronoi_polygons(MultiPoint(seeds), extend_to=SP.buffer(300))
    em = centroid(mir(f["eye"]))
    shards, flecks = [], []
    origin = (CX + 40, 500)
    gem_shift = (0.0, 0.0)
    for cell in cells.geoms:
        pc = cell.intersection(SP)
        if pc.is_empty or pc.geom_type != "Polygon" or pc.area < 80:
            continue
        pts = densify([tuple(p) for p in pc.buffer(-1.6, join_style="mitre").exterior.coords[:-1]], 9)
        pts = [(x + g4.uniform(-1.6, 1.6), y + g4.uniform(-1.6, 1.6)) for x, y in pts]
        c = (pc.centroid.x, pc.centroid.y)
        vx, vy = c[0] - origin[0], c[1] - origin[1]
        Lv = math.hypot(vx, vy) or 1
        dist_seam = abs(c[0] - x_at(seam, c[1]))
        k = 4 + dist_seam * 0.16
        dx, dy = vx / Lv * k, vy / Lv * k - 3
        rot = g4.uniform(-5, 5) * dist_seam / 120
        tr = f"translate({dx:.1f},{dy:.1f}) rotate({rot:.1f} {c[0]:.1f} {c[1]:.1f})"
        shards.append(group([group(['<use href="#plshell"/>'], clip_path=clip(A, pts))] + gild(A, pts + [pts[0]], 2.3, GOLDM), transform=tr))
        if pc.contains(Point(em)):
            gem_shift = (dx, dy)
    for _ in range(26):
        q = (g4.uniform(minx - 30, maxx), g4.uniform(miny, maxy))
        if SP.buffer(18).contains(Point(q)):
            flecks += [circle(q, g4.uniform(0.8, 2.0), fill=GOLDM.hi, opacity=f"{g4.uniform(0.5, 1):.2f}")]
    eg = (em[0] + gem_shift[0], em[1] + gem_shift[1])
    eye_gem = [circle(eg, 42, fill="#4FE0C8", opacity="0.5", filter="url(#bloom)")] + setting(A, eg, 14, GOLDM, "#D2FFF6", "#3DA595", prongs=6, rot=30)
    holes = []
    holes += ember_hole(A, f["eye"], "#FFB03A", 0.85)
    holes += ember_hole(A, f["mouth"], "#FF9A2E", 0.85)
    holes = group(holes, clip_path=clip(A, kept))
    front = []
    rarc = half_arc(out, 1)
    front += arc_frame(rarc, PLAT, widths=(4, 8, 3), inward=-1)
    for v in veins:
        front += inlay(v, 3.6, GOLDM, prof=lambda t: 3.2 * (1 - t) ** 0.4 + 0.8)
    front += [group(gild(A, seam, 3.2, GOLDM), clip_path=clip(A, out))]
    front += gild(A, f["eye"], 4.6, PLAT, closed=True)
    front += gild(A, kept_run(f["mouth"], kept), 5.2, PLAT)
    front += brow_inlay(A, f["brow"], 8, PLAT)
    front += inlay(trail, 6, GOLDM, prof=lambda t: 1.4 + 4 * t)
    tp = (trail[-1][0] + 1, trail[-1][1] + 20)
    front += [circle(tp, 20, fill="#4FE0C8", opacity="0.55", filter="url(#bloom)")]
    front += crystal(drop(tp, 10, 24, 6), (tp[0] - 2, tp[1] - 3), CELADON, core=0.9, A=A, line="#FFFFFF")
    sparks = glints([(CX + 140, 300, 11, 0.9), (CX, 132, 12, 0.95), (CX - 360, 300, 8, 0.7), (CX + 372, 330, 8, 0.7), (eg[0] - 26, eg[1] - 30, 9, 0.9)])
    body = [group(shards + flecks, filter="url(#lift)"), group(eye_gem), holes, face, group(front), group(crest)]
    return back, body + sparks


TIERS = {"Iron": iron_tier, "Bronze": bronze_tier, "Silver": silver_tier, "Gold": gold_tier, "Platinum": platinum_tier}


def build(tier):
    A = Art()
    back, body = TIERS[tier](A)
    layers = [group(back, filter="url(#drop)"), group(body, filter="url(#drop)")]
    return svg(SIZE, A.defs, layers)


if __name__ == "__main__":
    out = sys.argv[1] if len(sys.argv) > 1 else "/tmp/masks"
    os.makedirs(out, exist_ok=True)
    for t in (sys.argv[2:] or list(TIERS)):
        with open(os.path.join(out, f"{t.lower()}.svg"), "w") as f_:
            f_.write(build(t))
    print("ok")
