"""Rank masks: ten abstract masks, sculpted in 3D and lit like polished things, each a different
idea, simpler at Iron and far more intricate by Challenger.

  Iron        Monolith    faceless hammered iron, a keel down the middle, one ember crack
  Bronze      Pillars     a tall mask of bronze slats, a visor slit glowing for eyes
  Silver      Stillwater  white marble, ridges flowing to a sharp chin, hollow eyes, a moonstone
  Gold        Kintsugi    black lacquer laced with raised gold
  Platinum    Owl         owl discs, feathered relief, ear tufts and a beak in platinum
  Emerald     Oracle      smooth jade with one eye in the centre and flowing vine lines
  Diamond     Facet       cut planes and a crystal crown
  Master      Cathedral   gothic spires, tracery and amethysts before a rose window
  Grandmaster Grim        a horned bird skull before a black eclipse
  Challenger  Sovereign   a baroque sun: carved swirls, a halo of eyes, flame rays, a crown

Every surface is a height map relit each frame (motion.py): the key light drifts and a sheen
sweeps across, an ember glows inside, glints twinkle.

Run: python3 apple/Art/masks.py OUT_DIR [--movie] [Tier ...]
"""

import math
import os
import sys

import numpy as np
from shapely.geometry import Point, Polygon

from kit import circle, group, path, poly, radial, rng
from maskkit import (CX, EMBER, Art, aura, base_form, centroid, circle_pts, crystal, dust, ember_mark, gem, gild,
                     pointed_outline, ring, spline, walk, x_at, face_outline, mir, eye_shape)
from maskkit import shift as shift_
from metal import GOLDM, Metal, bez, darken, resample
from motion import Emblem, movie, still
from porcelain import Material, Sculpt, metal


def spiral(c, r0, r1, turns, a0=0.0, side=1, n=60):
    out = []
    for i in range(n):
        t = i / (n - 1)
        a = math.radians(a0) + side * t * turns * 2 * math.pi
        r = r0 + (r1 - r0) * t
        out.append((c[0] + r * math.cos(a), c[1] + r * math.sin(a)))
    return out


def inside(poly_pts):
    P = Polygon(poly_pts)
    return lambda x, y: P.contains(Point(x, y))


def hammer(s, outline, count, seed, rmin=5, rmax=9, depth=(0.25, 0.7)):
    """Shallow dimples left by a hammer."""
    g = rng(seed)
    ins = inside(outline)
    xs, ys = [p[0] for p in outline], [p[1] for p in outline]
    n = 0
    while n < count:
        x, y = g.uniform(min(xs), max(xs)), g.uniform(min(ys), max(ys))
        if ins(x, y):
            r = g.uniform(rmin, rmax)
            s.blob((x, y), r, r * g.uniform(0.8, 1.2), -g.uniform(*depth))
            n += 1


def glow_line(pts, color, width, core="#FFF4D6"):
    return [group([path(poly(pts, close=False), fill="none", stroke=color, stroke_width=f"{width}", stroke_linecap="round", stroke_linejoin="round")], filter="url(#glow)"),
            path(poly(pts, close=False), fill="none", stroke=core, stroke_width=f"{max(0.8, width * 0.3):.1f}", stroke_linecap="round", stroke_linejoin="round")]


# --- 1 Iron: Monolith ------------------------------------------------------------------------------

IRON = metal("#090B0E", "#3E444C", "#A7B0BB", spark="#EEF3F8", rim="#93A7BE", rim_k=0.3)
IRONV = Metal("#AEB5BF", "#565C65", "#1E2227")


def iron(S):
    A = Art()
    E = Emblem(A, S)
    right = [(CX, 226), (CX + 70, 244), (CX + 136, 298), (CX + 168, 388), (CX + 172, 480), (CX + 152, 580),
             (CX + 112, 668), (CX + 58, 736), (CX, 778)]
    out = pointed_outline(right)
    s = Sculpt(out, S=S)
    base_form(s, CX, 226, 778, 172, depth=124, edge=18)
    s.ridge([(CX, 232), (CX, 772)], r=lambda t: 5 + 3 * math.sin(math.pi * t), a=lambda t: 6 + 6 * math.sin(math.pi * t))
    s.ridge(bez((CX - 162, 456), (CX - 80, 418), (CX + 80, 418), (CX + 162, 456), 30), r=24, a=8)
    for sd in (1, -1):
        s.blob((CX + sd * 84, 490), 72, 34, -5)
        s.ridge(bez((CX + sd * 26, 506), (CX + sd * 58, 584), (CX + sd * 84, 662), (CX + sd * 66, 734), 24), r=9, a=-3.5)
        s.blob((CX + sd * 150, 404), 7, 7, 7)
        s.blob((CX + sd * 150, 404), 3, 3, 2)
    hammer(s, out, 260, 5, rmin=9, rmax=15, depth=(0.12, 0.3))
    crack = walk((CX + 24, 372), 76, 20, 13, 24, 11)
    s.groove_line(crack, 2.6, 5.5, soft=0.5)
    s.mult = 1 - 0.18 * s.speckle(300, 0.3, 0.9, 7)

    C0 = (CX, 502)
    back = aura(A, C0, 470, "#56657A", 0.3) + aura(A, (CX, 800), 320, "#FF6A1E", 0.14)
    back += dust(C0, 300, 470, 60, "#9FB0C4", 8)
    for a0, a1 in ((-160, -30), (-14, 74), (96, 196)):
        back += gild(A, circle_pts(C0, 306, 80, a0, a1), 9, IRONV)
    E.svg(back)
    E.sculpt(s, IRON)
    E.glow(glow_line(crack, "#FF6A14", 7), pulse=0.35, speed=1.0)
    ends = [circle(crack[-1], 26, fill="#FF5A14", opacity="0.5", filter="url(#bloom)")]
    E.glow(ends, pulse=0.5, speed=1.0, phase=0.25)
    E.sparkles([(CX - 120, 270, 14, 0.0), (CX + 20, 236, 10, 0.4), (CX + 150, 420, 9, 0.7)])
    return E


# --- 2 Bronze: Pillars -----------------------------------------------------------------------------

BRONZE = metal("#1E1208", "#8A5A2E", "#E8B47E", spark="#FFE8C8", rim="#FFB070", rim_k=0.3)
PATINA = Material("#0B2520", "#3E8C78", "#9ADCC6", spec=0.15, spec_p=30, sheen=0.05, wrap=0.4, ambient=0.2)
BRONZEV = Metal("#EDC59A", "#A9713F", "#56341B")


def bronze(S):
    A = Art()
    E = Emblem(A, S)
    right = [(CX, 214), (CX + 80, 220), (CX + 136, 262), (CX + 158, 340), (CX + 160, 450), (CX + 150, 560), (CX + 122, 660),
             (CX + 78, 738), (CX + 30, 784), (CX, 792)]
    out = face_outline(right)
    FP = Polygon(out)
    n, w, gap = 9, 27.0, 5.0
    pitch = w + gap
    g = rng(12)
    crown = Polygon([(CX - 150, 120), (CX + 150, 120), (CX + 150, 330), (CX - 150, 330)])
    sil = FP.union(crown.intersection(Polygon([(CX - 140, 120), (CX + 140, 120), (CX + 158, 340), (CX - 158, 340)])))
    slats = []
    for i in range(n):
        x = CX + (i - (n - 1) / 2) * pitch
        u = abs(i - (n - 1) / 2) / ((n - 1) / 2)
        top = 172 + 70 * u ** 1.4 + g.uniform(-6, 6)
        cut = g.choice((-1, 1)) * g.uniform(8, 14)
        strip = Polygon([(x - w / 2, top + max(0, cut)), (x, top), (x + w / 2, top + max(0, -cut)), (x + w / 2, 900), (x - w / 2, 900)])
        piece = strip.intersection(sil)
        if not piece.is_empty:
            slats.append(piece)
    from shapely.ops import unary_union
    env = unary_union(slats).buffer(3.6, join_style="mitre").buffer(-3.6, join_style="mitre")
    env_pts = [tuple(p) for p in env.exterior.coords[:-1]]
    s = Sculpt(env_pts, S=S)
    for i in range(n - 1):
        x0 = CX + (i - (n - 1) / 2) * pitch + w / 2
        s.cut([(x0, 100), (x0 + gap, 100), (x0 + gap, 860), (x0, 860)])
    eyes = []
    for sd in (1, -1):
        e = [(CX + sd * 30, 436), (CX + sd * 136, 430), (CX + sd * 132, 446), (CX + sd * 34, 452)]
        s.cut(e)
        eyes.append(e)
    s.cylinder(CX, 205, 112)
    s.dome((CX, 500), 300, 420, 32)
    s.round_edge(7, 6)
    xx = ((s.X - (CX - (n - 1) / 2 * pitch)) / pitch + 0.5)
    fr = xx - np.floor(xx) - 0.5
    s.z += 7 * np.sqrt(np.clip(1 - (fr * pitch / (w / 2)) ** 2, 0, 1))
    s.blob((CX, 520), 20, 120, 6)
    pat = np.clip((s.noise(9, 21) * 0.5 + 0.5) - 0.72, 0, 1) * 2.4
    s.material(pat * np.clip(1 - s.edge / 6, 0.0, 1), PATINA)
    bands = []
    for y, h in ((300, 22), (676, 18)):
        band = spline([(CX - 158, y + 10), (CX - 70, y), (CX, y - 2), (CX + 70, y), (CX + 158, y + 10)], False, 8)
        band = [p for p in band if FP.buffer(4).contains(Point(p[0], p[1] + h / 2))] or band
        poly_ = band + [(x, yy + h) for x, yy in reversed(band)]
        b = Sculpt(poly_, S=S, pad=6)
        b.cylinder(CX, 240, 60)
        b.pillow(h / 2, 6)
        for k in range(-4, 5):
            p = band[int((k + 4) / 8 * (len(band) - 1))]
            b.blob((p[0], p[1] + h / 2), 3.4, 3.4, 3.2)
        bands.append(b)

    C0 = (CX, 500)
    back = aura(A, C0, 480, "#B5733A", 0.3)
    back += dust(C0, 300, 480, 70, "#F2C89A", 12)
    d_ = ((354) ** 2 - 236 ** 2) / (2 * 236)
    R = 236 + d_
    am = math.degrees(math.atan2(354, d_))
    rarc = [(CX - d_ + R * math.cos(math.radians(t)), 500 + R * math.sin(math.radians(t))) for t in np.linspace(-am, am, 90)]
    mo = rarc + [(2 * CX - x, y) for x, y in reversed(rarc[1:-1])]
    back += gild(A, mo + [mo[0]], 7, BRONZEV)
    back += gild(A, [(CX, 140), (CX, 104)], 5, BRONZEV)
    glowid = A.uid("bg")
    A.defs.append(radial(glowid, [(0, "#FFE7A8", 1), (0.12, "#FF9A2E", 0.95), (0.45, "#C2380C", 0.7), (1, "#1A0703", 0)],
                         cx=CX, cy=442, r=330, units="userSpaceOnUse"))
    E.svg(back)
    E.glow([path(poly(env_pts), fill=f"url(#{glowid})")], pulse=0.3, speed=1.0)
    E.sculpt(s, BRONZE)
    for b in bands:
        E.sculpt(b, BRONZE)
    E.glow([group([path(poly(e), fill="#FFB04A", opacity="0.6")], filter="url(#glow)") for e in eyes], pulse=0.4, speed=2.0)
    E.sparkles([(CX - 60, 176, 12, 0.1), (CX + 110, 300, 9, 0.5), (CX - 130, 680, 8, 0.8)])
    return E


# --- 3 Silver: Stillwater ---------------------------------------------------------------------------

MARBLE = Material("#232A36", "#C9D1DC", "#FFFFFF", spec=0.95, spec_p=260, sheen=0.08, sheen_p=10, wrap=0.3, ambient=0.12,
                  rim="#B9D3FF", rim_k=0.35, rim_p=2.4, bounce="#5E7FB8", bounce_k=0.08, ao_r=8, ao_k=0.09,
                  pool="#8FB2DA", pool_k=0.35, pool_lo=0.6, pool_hi=3.5, refl=0.22)
SILVERV = Metal("#F6F8FA", "#AAB5C2", "#56606E")


SILVER = metal("#1A1F26", "#8C97A3", "#EEF3F8", spark="#FFFFFF", rim="#B9D3FF", rim_k=0.25)


def silver(S):
    A = Art()
    E = Emblem(A, S)
    right = [(CX, 250), (CX + 62, 256), (CX + 126, 292), (CX + 170, 370), (CX + 180, 464), (CX + 162, 566), (CX + 120, 662),
             (CX + 62, 736), (CX, 778)]
    out = face_outline(right)
    s = Sculpt(out, S=S)
    base_form(s, CX, 250, 778, 180, depth=128, edge=20)
    inlay = np.zeros_like(s.z)
    eyes = []
    for sd in (1, -1):
        X = lambda dx: CX + sd * dx
        e, up, lo = eye_shape(80, 452, 46, 20, 14, 8, -10, side=sd)
        ec = centroid(e)
        s.blob(ec, 62, 40, -14)
        s.ridge(bez((X(14), 352), (X(70), 330), (X(140), 352), (X(170), 430), 40), r=10, a=11)
        for j in range(3):
            arc = bez((X(18 + 8 * j), 366 + 10 * j), (X(96 + 22 * j), 350 + 14 * j), (X(158 + 6 * j), 450 + 30 * j), (X(120 + 4 * j), 700 - 30 * j), 50)
            s.ridge(arc, r=lambda t: 7 - 2 * t, a=lambda t: 8 + 2 * math.sin(math.pi * t))
            if j == 1:
                inlay = np.maximum(inlay, s.line(shift_(arc, -9), 2.6))
                s.ridge(shift_(arc, -9), r=2.4, a=-3)
        for j in range(3):
            arc = bez((X(34 + 10 * j), 512 + 16 * j), (X(84 + 20 * j), 548 + 14 * j), (X(126 + 12 * j), 600 + 10 * j), (X(136 + 4 * j), 664 + 6 * j), 40)
            s.ridge(arc, r=lambda t: 6 - 2 * t, a=lambda t: 7 * math.sin(math.pi * min(1.0, 0.15 + t)))
        s.hole(e, 9, 12)
        eyes.append(e)
    s.ridge([(CX, 360), (CX, 560)], r=lambda t: 12 - 4 * t, a=lambda t: 6 + 6 * t)
    s.blob((CX, 566), 14, 10, 6)
    s.paint(s.veins(0.045, 31, angle=64, width=0.06), "#8E9AAB", 0.35)
    s.paint(s.veins(0.11, 33, angle=-30, width=0.05), "#A8B3C2", 0.2)
    s.material(inlay, SILVER)

    C0 = (CX, 506)
    back = aura(A, C0, 480, "#6E86B8", 0.3)
    back += dust(C0, 290, 480, 120, "#DCE8FF", 14)
    back += gild(A, circle_pts(C0, 318), 3.6, SILVERV, closed=True)
    for k in range(72):
        a_ = math.radians(k * 5)
        L = 16 if k % 9 == 0 else (10 if k % 3 == 0 else 6)
        back.append(path(poly([(C0[0] + 304 * math.cos(a_), C0[1] + 304 * math.sin(a_)), (C0[0] + (304 - L) * math.cos(a_), C0[1] + (304 - L) * math.sin(a_))], close=False),
                         stroke=SILVERV.light, stroke_width="1.2", opacity="0.8"))
    holes = []
    for e in eyes:
        c = centroid(e)
        holes += [path(poly(e), fill="#06070C"), circle((c[0], c[1] + 6), 22, fill="#FF9A2E", opacity="0.55", filter="url(#haze)")]
    E.svg(back)
    E.glow(holes, pulse=0.35)
    E.sculpt(s, MARBLE)
    stone = (CX, 318)
    gemv = [circle(stone, 30, fill="#BFD6FF", opacity="0.6", filter="url(#bloom)")]
    gemv += gild(A, [(stone[0], stone[1] - 30), (stone[0] + 15, stone[1]), (stone[0], stone[1] + 30), (stone[0] - 15, stone[1])], 3.6, SILVERV, closed=True)
    gemv += crystal([(stone[0], stone[1] - 25), (stone[0] + 11, stone[1]), (stone[0], stone[1] + 25), (stone[0] - 11, stone[1])], (stone[0] - 2, stone[1] - 5),
                    ["#1A2646", "#2E4478", "#4F6FB0", "#7E9CD6", "#A9C1EC", "#CFE0FF", "#EDF4FF", "#FFFFFF"], core=0.9, A=A, line="#FFFFFF")
    E.svg(gemv)
    E.sparkles([(CX - 10, 296, 13, 0.2), (CX - 150, 330, 9, 0.55), (CX + 130, 640, 8, 0.85)])
    return E


# --- 4 Gold: Kintsugi ------------------------------------------------------------------------------

LACQUER = Material("#000000", "#08090B", "#262A30", spec=1.2, spec_p=420, sheen=0.1, sheen_p=14, wrap=0.12, ambient=0.05,
                   rim="#FFD98A", rim_k=0.18, rim_p=2.6, ao_r=8, ao_k=0.06, refl=0.2)
GOLD = metal("#3A2708", "#B8872E", "#F7D98C", spark="#FFF6D8", rim="#FFE2A0", rim_k=0.2)


def gold(S):
    from maskkit import features, mood_geo, sculpt_half, carve_details
    from shapely import MultiPoint, voronoi_polygons
    A = Art()
    E = Emblem(A, S)
    right = [(CX, 262), (CX + 92, 270), (CX + 156, 320), (CX + 180, 410), (CX + 176, 510), (CX + 150, 610), (CX + 104, 690),
             (CX + 50, 736), (CX, 750)]
    out = face_outline(right)
    g = mood_geo("serene", mouth="closed", top=262, chin=750, k=0.96, ex=80, ey=458, ew=48, up=22, lo=16, tip=556, my=650, mw=46)
    fR, fL = features("serene", 1, g), features("serene", -1, g)
    s = Sculpt(out, S=S)
    base_form(s, CX, 262, 750, 180, depth=130, edge=20)
    sculpt_half(s, "serene", 1, g, fR, center=True)
    sculpt_half(s, "serene", -1, g, fL, center=False)
    carve_details(s, g, fR)
    FP = Polygon(out)
    gr = rng(17)
    seeds = []
    minx, miny, maxx, maxy = FP.bounds
    while len(seeds) < 16:
        q = (gr.uniform(minx, maxx), gr.uniform(miny, maxy))
        if FP.contains(Point(q)) and all(math.dist(q, p) > 70 for p in seeds):
            seeds.append(q)
    cells = voronoi_polygons(MultiPoint(seeds), extend_to=FP.buffer(200))
    gold_cov = np.zeros_like(s.z)
    seen = set()
    for cell in cells.geoms:
        ring_ = list(cell.exterior.coords)
        for i in range(len(ring_) - 1):
            a, b = ring_[i], ring_[i + 1]
            key = tuple(sorted((tuple(round(v, 1) for v in a), tuple(round(v, 1) for v in b))))
            if key in seen or gr.random() < 0.18:
                continue
            seen.add(key)
            L = math.dist(a, b)
            m = max(3, int(L / 9))
            pts = []
            for k in range(m + 1):
                t = k / m
                j = gr.uniform(-4, 4) if 0 < k < m else 0
                nx, ny = -(b[1] - a[1]) / L, (b[0] - a[0]) / L
                pts.append((a[0] + (b[0] - a[0]) * t + nx * j, a[1] + (b[1] - a[1]) * t + ny * j))
            s.ridge(pts, r=2.6, a=2.6)
            gold_cov = np.maximum(gold_cov, s.line(pts, 5.0))
    for _ in range(7):
        c = seeds[gr.randrange(len(seeds))]
        flake = [(c[0] + gr.uniform(10, 26) * math.cos(t), c[1] + gr.uniform(10, 26) * math.sin(t)) for t in np.linspace(0, 2 * math.pi, 9)[:-1]]
        gold_cov = np.maximum(gold_cov, s.fill(flake) * 0.85)
    from scipy import ndimage
    s.material(ndimage.gaussian_filter(gold_cov, 0.5 * S) * np.clip(s.alpha * 2, 0, 1), GOLD)

    C0 = (CX, 500)
    back = aura(A, C0, 480, "#E8A33A", 0.3)
    back += dust(C0, 320, 480, 100, "#FFE3A1", 5)
    rays = []
    for k in range(48):
        a = math.radians(k * 7.5)
        L = 380 if k % 2 == 0 else 330
        rays.append(path(poly([(C0[0] + 240 * math.cos(a), C0[1] + 240 * math.sin(a)), (C0[0] + L * math.cos(a), C0[1] + L * math.sin(a))], close=False),
                         stroke=GOLDM.hi, stroke_width="1.6" if k % 2 == 0 else "0.9", opacity="0.5"))
    holes = []
    for f_ in (fR, fL):
        c = f_["eye_c"]
        holes += [path(poly(f_["eye"]), fill="#06070C"), circle((c[0], c[1] + 6), 24, fill="#FF9A2E", opacity="0.7", filter="url(#haze)")]
    E.svg(back)
    E.spin(rays, C0, step_deg=7.5)
    E.svg(gild(A, circle_pts(C0, 300), 4, GOLDM, closed=True) + gild(A, circle_pts(C0, 290), 2, GOLDM, closed=True))
    E.glow(holes, pulse=0.35)
    E.sculpt(s, LACQUER)
    E.sparkles([(CX - 110, 330, 13, 0.1), (CX + 60, 560, 9, 0.45), (CX - 30, 700, 8, 0.75), (CX + 140, 380, 10, 0.3)])
    return E


# --- 5 Platinum: Owl -------------------------------------------------------------------------------

PLAT = metal("#0B1414", "#5E7C78", "#D9F1EC", spark="#FFFFFF", rim="#8FF0E0", rim_k=0.3)
SMOKE = metal("#040707", "#253634", "#7FA19B", spark="#E6FFF8", rim="#8FF0E0", rim_k=0.2)


def owl_outline():
    top = spline([(CX, 318), (CX + 40, 302), (CX + 96, 278), (CX + 140, 238), (CX + 168, 178)], False, 8)
    side = spline([(CX + 168, 178), (CX + 180, 254), (CX + 200, 342), (CX + 206, 440), (CX + 192, 540), (CX + 158, 622), (CX + 106, 684),
                   (CX + 52, 722), (CX, 742)], False, 10)
    right = top + side[1:]
    return right + [(2 * CX - x, y) for x, y in reversed(right[1:-1])]


def feather_sculpt(S, root, ang, L, w, curl=0.25, side=1):
    a = math.radians(ang)
    tip = (root[0] + L * math.cos(a - side * curl), root[1] + L * math.sin(a - side * curl))
    mid = (root[0] + L * 0.5 * math.cos(a), root[1] + L * 0.5 * math.sin(a))
    spine = bez(root, mid, (tip[0] - L * 0.1 * math.cos(a), tip[1] - L * 0.1 * math.sin(a)), tip, 30)
    from maskkit import shift as shift_
    lft = shift_(spine, w / 2)
    rgt = shift_(spine, -w / 2)
    prof = [math.sin(math.pi * min(1.0, 0.08 + t * 0.92)) ** 0.7 for t in np.linspace(0, 1, len(spine))]
    lft = [(sp[0] + (q[0] - sp[0]) * k, sp[1] + (q[1] - sp[1]) * k) for sp, q, k in zip(spine, lft, prof)]
    rgt = [(sp[0] + (q[0] - sp[0]) * k, sp[1] + (q[1] - sp[1]) * k) for sp, q, k in zip(spine, rgt, prof)]
    outl = lft + list(reversed(rgt))
    f = Sculpt(outl, S=S, pad=6)
    f.pillow(w * 0.35, w * 0.16)
    f.ridge(spine[1:-2], r=2.2, a=3)
    for i in range(3, len(spine) - 3, 2):
        for q in (lft[i], rgt[i]):
            sp = spine[i]
            f.ridge([(sp[0] + (q[0] - sp[0]) * 0.2, sp[1] + (q[1] - sp[1]) * 0.2 - 2), (q[0], q[1] - 6)], r=1.1, a=-1.2)
    return f


def platinum(S):
    A = Art()
    E = Emblem(A, S)
    out = owl_outline()
    s = Sculpt(out, S=S)
    base_form(s, CX, 178, 742, 206, depth=120, edge=18)
    discs = [(CX + sd * 86, 452) for sd in (1, -1)]
    R = 98.0
    for c in discs:
        r = np.hypot(s.X - c[0], s.Y - c[1])
        th = np.arctan2(s.Y - c[1], s.X - c[0])
        inside_ = np.clip(1 - r / R, 0, 1)
        s.z -= 22 * (inside_ ** 0.8)
        s.z += np.where(r < R, 1.6 * np.cos(th * 40) * np.clip((r - 34) / 40, 0, 1) * np.clip((R - r) / 14, 0, 1), 0)
        s.z += np.where(r < R, 0.7 * np.sin(r * 2 * math.pi / 8.5) * np.clip((r - 34) / 30, 0, 1), 0)
        s.ridge(circle_pts(c, R, 120), r=6, a=9)
        s.ridge(circle_pts(c, 36, 60), r=3.5, a=5)
        s.hole(circle_pts(c, 25, 48), 6, 8)
    s.ridge([(CX, 398), (CX, 604)], r=lambda t: 15 * (1 - t) + 5, a=lambda t: 16 + 6 * t)
    s.blob((CX, 612), 8, 9, 8)
    for sd in (1, -1):
        brow = bez((CX + sd * 6, 392), (CX + sd * 60, 360), (CX + sd * 120, 300), (CX + sd * 166, 190), 40)
        s.ridge(brow, r=lambda t: 10 - 5 * t, a=9)
    for row in range(14):
        y = 250 + row * 15
        for col in range(-12, 13):
            x = CX + col * 18 + (9 if row % 2 else 0)
            if not Polygon(out).buffer(-14).contains(Point(x, y)):
                continue
            if any(math.hypot(x - c[0], y - c[1]) < R + 14 for c in discs):
                continue
            arc = [(x + 9 * math.cos(t), y + 6 * math.sin(t)) for t in np.linspace(0.15, math.pi - 0.15, 10)]
            s.ridge(arc, r=2.2, a=1.8)
    for row in range(8):
        y = 560 + row * 18
        for col in range(-10, 11):
            x = CX + col * 20 + (10 if row % 2 else 0)
            if not Polygon(out).buffer(-14).contains(Point(x, y)) or any(math.hypot(x - c[0], y - c[1]) < R + 12 for c in discs) or abs(x - CX) < 22:
                continue
            arc = [(x + 10 * math.cos(t), y + 7 * math.sin(t)) for t in np.linspace(0.15, math.pi - 0.15, 10)]
            s.ridge(arc, r=2.4, a=2)
    smoke = np.zeros_like(s.z)
    for c in discs:
        r = np.hypot(s.X - c[0], s.Y - c[1])
        smoke = np.maximum(smoke, np.clip((R - 8 - r) / 10, 0, 1))
    s.material(smoke, SMOKE)
    feathers = []
    for sd in (1, -1):
        for k, (ang, L, w) in enumerate(((-38, 230, 46), (-16, 214, 44), (6, 192, 40), (28, 162, 34), (50, 128, 28))):
            a_ = ang if sd > 0 else 180 - ang
            root = (CX + sd * 150, 440 + k * 22)
            feathers.append(feather_sculpt(S, root, a_, L, w, curl=0.22, side=sd))

    C0 = (CX, 470)
    back = aura(A, C0, 500, "#2FA894", 0.3)
    back += dust(C0, 300, 500, 110, "#BFFFF0", 21)
    holes = []
    for c in discs:
        holes += [circle(c, 27, fill="#06070C"), circle((c[0], c[1] + 4), 22, fill="#FFB03A", opacity="0.85", filter="url(#haze)"),
                  circle((c[0], c[1] + 2), 7, fill="#FFF0C0", opacity="0.9")]
    E.svg(back)
    for f_ in feathers[::-1]:
        E.sculpt(f_, PLAT)
    E.glow(holes, pulse=0.35)
    E.sculpt(s, PLAT)
    E.sparkles([(CX - 168, 182, 14, 0.15), (CX + 168, 182, 12, 0.6), (CX - 40, 380, 9, 0.4), (CX + 300, 420, 9, 0.85)])
    return E


GLASS = ["#170A2E", "#2A1260", "#45208E", "#6A36C0", "#9563E6", "#C6A4FF", "#F0E4FF"]


def lancet(c, r0, r1, th, half):
    """A pointed-arch pane of a rose window, between radius r0 and r1, centred on angle th."""
    pts = []
    for i in range(7):
        a = th - half + 2 * half * i / 6
        pts.append((c[0] + r0 * math.cos(a), c[1] + r0 * math.sin(a)))
    side = r1 - (r1 - r0) * 0.28
    pR = (c[0] + side * math.cos(th + half * 0.92), c[1] + side * math.sin(th + half * 0.92))
    pL = (c[0] + side * math.cos(th - half * 0.92), c[1] + side * math.sin(th - half * 0.92))
    tip = (c[0] + r1 * math.cos(th), c[1] + r1 * math.sin(th))
    kR = (c[0] + (side + (r1 - side) * 0.7) * math.cos(th + half * 0.62), c[1] + (side + (r1 - side) * 0.7) * math.sin(th + half * 0.62))
    kL = (c[0] + (side + (r1 - side) * 0.7) * math.cos(th - half * 0.62), c[1] + (side + (r1 - side) * 0.7) * math.sin(th - half * 0.62))
    pts = list(reversed(pts))
    pts += [pL] + bez(pL, kL, (tip[0] + (kL[0] - tip[0]) * 0.3, tip[1] + (kL[1] - tip[1]) * 0.3), tip, 10)[1:]
    pts += bez(tip, (tip[0] + (kR[0] - tip[0]) * 0.3, tip[1] + (kR[1] - tip[1]) * 0.3), kR, pR, 10)[1:]
    return pts


def rose_window(A, c, R, seed=3):
    g = rng(seed)
    out = []
    glow = A.uid("rose")
    A.defs.append(radial(glow, [(0, "#FFD9A0", 0.9), (0.25, "#FF9A5A", 0.55), (0.6, "#8A4BD8", 0.2), (1, "#2A1260", 0)], cx=c[0], cy=c[1], r=R, units="userSpaceOnUse"))
    out.append(circle(c, R, fill="#0C0618"))
    n = 16
    hues = [GLASS[2], GLASS[3], "#3B2C9E", "#7A2C9E", GLASS[4], "#2E4AAE"]
    for k in range(n):
        th = 2 * math.pi * k / n - math.pi / 2
        pane = lancet(c, R * 0.47, R * 0.93, th, math.pi / n * 0.82)
        col = hues[k % len(hues)]
        gid = A.uid("pane")
        A.defs.append(radial(gid, [(0, "#F0E4FF", 0.95), (0.35, col, 0.95), (1, darken(col, 0.45), 0.95)], cx=0.5, cy=0.3, r=0.8))
        out.append(path(poly(pane), fill=f"url(#{gid})"))
        cut = []
        mid_r = R * (0.6 + 0.12 * g.random())
        cut.append(poly([(c[0] + R * 0.47 * math.cos(th), c[1] + R * 0.47 * math.sin(th)), (c[0] + R * 0.86 * math.cos(th), c[1] + R * 0.86 * math.sin(th))], close=False))
        for rr in (mid_r, mid_r + R * 0.12):
            cut.append(poly([(c[0] + rr * math.cos(th - math.pi / n * 0.75), c[1] + rr * math.sin(th - math.pi / n * 0.75)),
                             (c[0] + rr * math.cos(th + math.pi / n * 0.75), c[1] + rr * math.sin(th + math.pi / n * 0.75))], close=False))
        out.append(path(" ".join(cut), fill="none", stroke="#0C0618", stroke_width="1.3", opacity="0.85"))
        out += gild(A, pane + [pane[0]], 3.2, GOLDM)
        oc = (c[0] + R * 0.97 * math.cos(th + math.pi / n), c[1] + R * 0.97 * math.sin(th + math.pi / n))
        out += [circle(oc, 10, fill=GLASS[5], opacity="0.9")]
        out += gild(A, circle_pts(oc, 10, 24), 2.2, GOLDM, closed=True)
    inner = R * 0.44
    for k in range(8):
        th = 2 * math.pi * k / 8
        lc = (c[0] + inner * 0.55 * math.cos(th), c[1] + inner * 0.55 * math.sin(th))
        out += [circle(lc, inner * 0.42, fill=GLASS[3 + k % 3], opacity="0.9")]
        out += gild(A, circle_pts(lc, inner * 0.42, 40), 2.4, GOLDM, closed=True)
    out.append(circle(c, R, fill=f"url(#{glow})"))
    out += gild(A, circle_pts(c, inner, 120), 5, GOLDM, closed=True)
    out += ring(c, R + 8, GOLDM, widths=(5, 10, 4), beads_n=96)
    return out


# --- Shared 3D pieces -----------------------------------------------------------------------------

def taper_poly(spine, width):
    from metal import spine_shape
    _, (lft, rgt, sp) = spine_shape(spine, width, IRONV, n=len(spine))
    return lft + list(reversed(rgt)), sp


def tube(S, spine, width, h=0.45, rib=True, rings=0):
    """A rounded tapering form along a spine: a horn, a flame, a spike."""
    pts, sp = taper_poly(spine, width)
    t = Sculpt(pts, S=S, pad=6)
    w0 = width(0)
    t.pillow(w0 * 0.5, w0 * h, power=0.55)
    if rib:
        t.ridge(sp[1:-2], r=max(1.4, w0 * 0.07), a=max(1.2, w0 * 0.07))
    for i in range(rings):
        k = int((i + 1) / (rings + 1) * (len(sp) - 2))
        p, q = sp[k], sp[k + 1]
        dx, dy = q[0] - p[0], q[1] - p[1]
        L = math.hypot(dx, dy) or 1
        ww = width(k / (len(sp) - 1)) * 0.55
        t.ridge([(p[0] - dy / L * ww, p[1] + dx / L * ww), (p[0] + dy / L * ww, p[1] - dx / L * ww)], r=2.2, a=-2.4)
    return t


def leaf_sculpt(S, base, ang, L, w, bend=0.12):
    a = math.radians(ang)
    ux, uy, nx, ny = math.cos(a), math.sin(a), -math.sin(a), math.cos(a)
    spine = [(base[0] + ux * L * t + nx * w * bend * t * t, base[1] + uy * L * t + ny * w * bend * t * t) for t in np.linspace(0, 1, 30)]
    width = lambda t: w * math.sin(math.pi * min(1.0, 0.04 + 0.96 * t)) ** 0.8 + 0.6
    pts, sp = taper_poly(spine, width)
    f = Sculpt(pts, S=S, pad=6)
    f.pillow(w * 0.38, w * 0.2)
    f.ridge(sp[1:-3], r=1.8, a=2.6)
    for i in range(4, len(sp) - 4, 3):
        p = sp[i]
        for sgn in (1, -1):
            q = (p[0] + ux * w * 0.35 + sgn * nx * w * 0.36, p[1] + uy * w * 0.35 + sgn * ny * w * 0.36)
            f.ridge([p, q], r=1.0, a=-1.1)
    return f


def spire_sculpt(S, base, h, w, seed=1):
    """A gothic pinnacle: straight sides, a pointed top, crockets climbing its edges."""
    g = rng(seed)
    x, y = base
    right = [(x + w / 2, y)]
    for k in range(1, 8):
        yy = y - h * 0.62 * k / 7
        xx = x + w / 2 * (1 - 0.18 * k / 7)
        right += [(xx, yy + 6), (xx + 7 + g.uniform(-1, 1), yy - 3), (xx, yy)]
    right += bez((x + w * 0.41, y - h * 0.62), (x + w * 0.4, y - h * 0.8), (x + w * 0.12, y - h * 0.94), (x, y - h), 12)[1:]
    pts = right + [(2 * x - px, py) for px, py in reversed(right[:-1])]
    sp = Sculpt(pts, S=S, pad=8)
    sp.pillow(w * 0.4, w * 0.3)
    sp.ridge([(x, y - 6), (x, y - h + 10)], r=2.4, a=3)
    return sp, pts


# --- 6 Emerald: Oracle ------------------------------------------------------------------------------

JADE = Material("#000402", "#07402A", "#3FAE74", spec=1.0, spec_p=260, sheen=0.1, sheen_p=10, wrap=0.35, ambient=0.08,
                rim="#7CFFB8", rim_k=0.3, rim_p=2.4, bounce="#1FB070", bounce_k=0.08, ao_r=9, ao_k=0.1,
                pool="#021C10", pool_k=0.55, pool_lo=0.5, pool_hi=3.2, sss="#1FA864", sss_k=0.2, refl=0.16)


def emerald(S):
    A = Art()
    E = Emblem(A, S)
    right = [(CX, 222), (CX + 48, 258), (CX + 114, 320), (CX + 160, 408), (CX + 170, 502), (CX + 150, 604), (CX + 110, 686),
             (CX + 58, 744), (CX, 766)]
    out = pointed_outline(right)
    s = Sculpt(out, S=S)
    base_form(s, CX, 222, 766, 170, depth=128, edge=20)
    ec = (CX, 470)
    eye, up, lo = eye_shape(0, ec[1], 82, 44, 38, 0, 0, side=1)
    s.blob(ec, 112, 74, -16)
    s.ridge(up[2:-2], r=10, a=10)
    s.ridge(lo[2:-2], r=9, a=7)
    for k, gr in enumerate((1.32, 1.62, 1.95, 2.32)):
        ring_ = [(ec[0] + (x - ec[0]) * gr, ec[1] + (y - ec[1]) * gr * 1.08) for x, y in eye]
        ring_ = [p for p in ring_ if Polygon(out).buffer(-14).contains(Point(p))]
        if len(ring_) > 8:
            s.ridge(ring_ + [ring_[0]] if k < 2 else ring_, r=4.2 - k * 0.5, a=4.5 - k * 0.6)
    s.ridge([(CX, ec[1] - 52), (CX, 238)], r=lambda t: 7 - 3 * t, a=lambda t: 7 - 2 * t)
    gold = np.zeros_like(s.z)
    for sd in (1, -1):
        X = lambda dx: CX + sd * dx
        upper = bez((X(76), ec[1] - 16), (X(110), ec[1] - 60), (X(128), ec[1] - 110), (X(112), ec[1] - 140), 30)
        upper += spiral((X(98), ec[1] - 130), 14, 3, 1.25, 0 if sd > 0 else 180, -sd, 40)[1:]
        lower = bez((X(74), ec[1] + 18), (X(104), ec[1] + 70), (X(118), ec[1] + 130), (X(98), ec[1] + 168), 30)
        lower += spiral((X(84), ec[1] + 158), 14, 3, 1.25, 0 if sd > 0 else 180, sd, 40)[1:]
        for c in (upper, lower):
            s.ridge(c, r=3.4, a=4.4)
            gold = np.maximum(gold, s.line(c, 5.5))
    s.hole(eye, 10, 14)
    s.paint(np.clip(s.noise(14, 61) * 0.5 + 0.5, 0, 1) ** 2.2, "#C8FFE0", 0.14)
    s.paint(s.speckle(160, 0.4, 1.2, 62), "#021A0E", 0.5)
    from scipy import ndimage
    s.material(ndimage.gaussian_filter(gold, 0.4 * S), GOLD)
    petals = []
    for k, (da, L, w) in enumerate(((0, 250, 40), (-20, 236, 36), (20, 236, 36), (-40, 214, 32), (40, 214, 32), (-60, 186, 28), (60, 186, 28))):
        a = -90 + da
        base = (CX + 96 * math.cos(math.radians(a)), 400 + 96 * math.sin(math.radians(a)))
        lf = leaf_sculpt(S, base, a, L, w, bend=0.0)
        edgeg = np.clip(1 - lf.edge / 3.0, 0, 1) * (lf.alpha > 0.5)
        lf.material(edgeg, GOLD)
        petals.append(lf)
    blades = []
    for sd in (1, -1):
        for k, (ang, L, w) in enumerate(((10, 236, 34), (32, 196, 28))):
            a_ = ang if sd > 0 else 180 - ang
            lf = leaf_sculpt(S, (CX + sd * 120, 560 + k * 40), a_, L, w, bend=-0.12 * sd)
            edgeg = np.clip(1 - lf.edge / 3.0, 0, 1) * (lf.alpha > 0.5)
            lf.material(edgeg, GOLD)
            blades.append(lf)

    C0 = (CX, 480)
    back = aura(A, C0, 500, "#1FA060", 0.32)
    back += dust(C0, 300, 500, 120, "#B8FFD8", 33)
    for ph in (0, math.pi):
        strand = [(C0[0] + (300 + 5 * math.sin(14 * th + ph)) * math.cos(th), C0[1] + (300 + 5 * math.sin(14 * th + ph)) * math.sin(th))
                  for th in np.linspace(0, 2 * math.pi, 721)]
        back += gild(A, strand, 3.6, GOLDM)
    E.svg(back)
    for lf in blades + sorted(petals, key=lambda p: -abs(p.x0 + p.x1 - 2 * CX)):
        E.sculpt(lf, JADE)
    iris = [path(poly(eye), fill="#030806")]
    iris += [circle(ec, 36, fill="#10A060", opacity="0.6", filter="url(#haze)")]
    iris += gem(ec, 25, "#A6F8CB", "#118657", facets=12)
    iris += [circle(ec, 8.5, fill="#1A0A02"), circle(ec, 5.5, fill="#FF9A2E", filter="url(#haze)"), circle((ec[0] - 1.8, ec[1] - 1.8), 2.0, fill="#FFF4D0")]
    E.glow(iris, pulse=0.25, speed=1.0)
    E.sculpt(s, JADE)
    E.sparkles([(CX, 96, 14, 0.15), (CX - 150, 330, 9, 0.5), (CX + 140, 600, 9, 0.8), (ec[0] - 14, ec[1] - 16, 9, 0.35)])
    return E


# --- 7 Diamond: Facet ------------------------------------------------------------------------------

ICEGLAZE = Material("#0E1A33", "#BFD0EA", "#FFFFFF", spec=1.2, spec_p=380, sheen=0.1, sheen_p=12, wrap=0.22, ambient=0.1,
                    rim="#9CC2FF", rim_k=0.5, rim_p=2.3, bounce="#5B8DE6", bounce_k=0.12, ao_r=8, ao_k=0.08, refl=0.38)
CRYSTALM = Material("#071531", "#4F7FD8", "#E6F0FF", spec=1.4, spec_p=500, sheen=0.2, sheen_p=14, wrap=0.2, ambient=0.15,
                    rim="#CFE4FF", rim_k=0.7, rim_p=2.0, ao_r=6, ao_k=0.05, refl=0.6, sss="#5B8DE6", sss_k=0.3)
SILVER2 = metal("#1A2030", "#8C9AB3", "#EEF3FF", spark="#FFFFFF", rim="#9CC2FF", rim_k=0.25)


def block_outline(right, step=4):
    from metal import densify
    return densify(right + [(2 * CX - x, y) for x, y in reversed(right[1:-1])], step)


def diamond(S):
    from maskkit import features, mood_geo, sculpt_half
    A = Art()
    E = Emblem(A, S)
    right = [(CX, 302), (CX + 56, 262), (CX + 118, 226), (CX + 156, 290), (CX + 176, 388), (CX + 172, 496), (CX + 150, 600),
             (CX + 112, 684), (CX + 60, 736), (CX, 752)]
    out = block_outline(right, 3)
    g = mood_geo("serene", mouth="closed", top=262, chin=752, k=0.95, ex=82, ey=456, ew=50, up=18, lo=12, idy=6, ody=-12, tip=556, my=654, mw=44)
    fR, fL = features("serene", 1, g), features("serene", -1, g)
    s = Sculpt(out, S=S)
    base_form(s, CX, 226, 752, 176, depth=130, edge=16)
    sculpt_half(s, "serene", 1, g, fR, center=True, holes=False, nose_k=1.4)
    sculpt_half(s, "serene", -1, g, fL, center=False, holes=False)
    marks = list(resample(out + [out[0]], 60))
    for f_ in (fR, fL):
        marks += resample(f_["eye"] + [f_["eye"][0]], 9)[:-1] + resample(f_["brow"], 5) + [(x, y - 26) for x, y in resample(f_["brow"], 4)]
        sd = 1 if f_ is fR else -1
        marks += [(CX + sd * 100, 540), (CX + sd * 150, 470), (CX + sd * 130, 620), (CX + sd * 60, 700), (CX + sd * 36, 560), (CX + sd * 70, 330)]
    marks += [(CX, 330), (CX, 404), (CX, 500), (CX, 556), (CX, 610), (CX, 654), (CX, 700)]
    s.facet(44, 9, jitter=0.25, extra=marks)
    for f_ in (fR, fL):
        s.hole(f_["eye"], 6, 8)
    silver = np.zeros_like(s.z)
    for sd in (1, -1):
        X = lambda dx: CX + sd * dx
        curl = bez((X(8), 306), (X(40), 330), (X(84), 350), (X(116), 340), 20) + spiral((X(116), 328), 12, 3, 1.2, 90, -sd, 30)[1:]
        tear = [(X(70), 478), (X(66), 520), (X(72), 560)]
        tear2 = [(X(84), 480), (X(82), 516)]
        for c in (curl, tear, tear2):
            s.ridge(c, r=2.2, a=2.4)
            silver = np.maximum(silver, s.line(c, 4.0))
    s.material(silver, SILVER2)
    crowns = []
    for k, (dx, h, w) in enumerate(((0, 230, 46), (-56, 170, 34), (56, 170, 34), (-104, 120, 26), (104, 120, 26))):
        base = (CX + dx, 300 if k == 0 else 290)
        tipx = CX + dx * 1.25
        kite = [(base[0] - w / 2, base[1]), (base[0] - w * 0.38, base[1] - h * 0.55), (tipx, base[1] - h), (base[0] + w * 0.38, base[1] - h * 0.55),
                (base[0] + w / 2, base[1])]
        c = Sculpt(kite, S=S, pad=6)
        c.pillow(w * 0.4, w * 0.5, power=0.9)
        c.facet(18, 3 + k, jitter=0.2, extra=[(tipx, base[1] - h), ((base[0] + tipx) / 2, base[1] - h * 0.5)])
        crowns.append(c)

    C0 = (CX, 490)
    back = aura(A, C0, 500, "#3A66B4", 0.34)
    back += dust(C0, 300, 500, 140, "#DDEBFF", 44)
    ICE = ["#081631", "#122A57", "#1F4486", "#3A66B4", "#6A95DC", "#A6C4F2", "#DDEBFF", "#FFFFFF"]
    shards = []
    for sd in (1, -1):
        for k, (ang, L, w) in enumerate(((-58, 300, 54), (-34, 320, 58), (-10, 290, 52), (14, 240, 44), (38, 180, 34))):
            a_ = ang if sd > 0 else 180 - ang
            root = (CX + sd * 120, 470 + k * 10)
            aa = math.radians(a_)
            ux, uy, nx, ny = math.cos(aa), math.sin(aa), -math.sin(aa), math.cos(aa)
            m = (root[0] + ux * L * 0.4, root[1] + uy * L * 0.4)
            kite = [root, (m[0] + nx * w / 2, m[1] + ny * w / 2), (root[0] + ux * L, root[1] + uy * L), (m[0] - nx * w / 2, m[1] - ny * w / 2)]
            shards += crystal(kite, None, ICE, core=0.5, A=A, line="#E6F0FF", lift=0.1)
    back += [group(shards, filter="url(#lift)")]
    back += gild(A, circle_pts(C0, 286), 2.4, Metal("#F3F8FF", "#A9BEDC", "#4A5F80"), closed=True)
    holes = []
    for f_ in (fR, fL):
        c = f_["eye_c"]
        holes += [path(poly(f_["eye"]), fill="#05070D"), circle((c[0], c[1] + 4), 22, fill="#7FB0FF", opacity="0.8", filter="url(#haze)"),
                  circle((c[0], c[1] + 3), 6, fill="#FFB03A", opacity="0.9", filter="url(#haze)")]
    E.svg(back)
    for c in crowns[::-1]:
        E.sculpt(c, CRYSTALM)
    E.glow(holes, pulse=0.35)
    E.sculpt(s, ICEGLAZE)
    E.sparkles([(CX, 70, 16, 0.1), (CX - 70, 140, 10, 0.45), (CX + 70, 140, 10, 0.7), (CX + 150, 300, 9, 0.9), (CX - 140, 520, 8, 0.3)])
    return E


# --- 8 Master: Cathedral --------------------------------------------------------------------------

CRACKLE = Material("#1E1428", "#C8BED4", "#FFFFFF", spec=0.95, spec_p=280, sheen=0.08, sheen_p=10, wrap=0.22, ambient=0.1,
                   rim="#C9A6FF", rim_k=0.5, rim_p=2.3, bounce="#9C62E8", bounce_k=0.12, ao_r=9, ao_k=0.09,
                   pool="#7E58B8", pool_k=0.45, pool_lo=0.6, pool_hi=3.4, refl=0.15)
AMETHYST = ("#F5EAFF", "#9C62E8")


def gem_ramp(light, deep):
    from metal import gem_colors
    gc = gem_colors(light, deep)
    return [gc["ink"], gc["abyss"], gc["deep"], gc["mid"], gc["light"], gc["spark"], "#FFFFFF"]


def pendant(A, top, length, gem_c, sway=0.0):
    m = GOLDM
    out = []
    y, x, k = top[1], top[0], 0
    while y < top[1] + length:
        if k in (6, 14):
            out += crystal([(x, y - 2), (x + 6, y + 10), (x, y + 22), (x - 6, y + 10)], (x - 1, y + 7), gem_ramp(*gem_c), core=0.8, A=A, line="#FFFFFF")
            y += 26
        else:
            out += [circle((x + 0.5, y + 0.8), 3.3, fill=m.ink), circle((x, y), 2.9, fill=m.mid), circle((x - 0.8, y - 0.9), 1.2, fill=m.spark)]
            y += 7.5
        x += sway
        k += 1
    out += crystal([(x, y - 2), (x + 5, y + 14), (x, y + 44), (x - 5, y + 14)], (x - 1, y + 10), gem_ramp(*gem_c), core=0.8, A=A, line="#FFFFFF")
    return out


def master(S):
    from maskkit import features, mood_geo, sculpt_half, carve_details
    A = Art()
    E = Emblem(A, S)
    right = [(CX, 272), (CX + 78, 274), (CX + 146, 306), (CX + 174, 384), (CX + 176, 478), (CX + 160, 580), (CX + 122, 672),
             (CX + 66, 740), (CX, 782)]
    out = pointed_outline(right)
    g = mood_geo("serene", mouth="closed", top=272, chin=782, k=0.93, ex=80, ey=460, ew=48, up=24, lo=16, tip=558, my=654, mw=44)
    fR, fL = features("serene", 1, g), features("serene", -1, g)
    s = Sculpt(out, S=S)
    base_form(s, CX, 272, 782, 176, depth=128, edge=22)
    sculpt_half(s, "serene", 1, g, fR, center=True)
    sculpt_half(s, "serene", -1, g, fL, center=False)
    carve_details(s, g, fR)
    s.mult = 1 - 0.12 * s.crackle(30, 0.6, 91)
    s.paint(s.crackle(15, 0.45, 92), "#C9A04A", 0.3)
    gold = np.zeros_like(s.z)
    lines = []
    for f_, sd in ((fR, 1), (fL, -1)):
        I, O, ec = f_["inner"], f_["outer"], f_["eye_c"]
        X = lambda dx: CX + sd * dx
        lines.append(spline([(X(16), 356), (X(50), 372), (ec[0], ec[1] - 76), (O[0] + sd * 16, ec[1] - 22), (O[0] + sd * 8, ec[1] + 64),
                             (X(104), 646), (X(42), 734), (X(3), 772)], False, 10))
        lines.append(spline([(X(26), ec[1] + 6), (ec[0] - sd * 20, ec[1] - 40), (ec[0] + sd * 4, ec[1] - 52), (O[0] + sd * 4, O[1] - 2),
                             (ec[0] + sd * 10, ec[1] + 30), (X(40), ec[1] + 26), (X(26), ec[1] + 6)], False, 8))
        lines.append(bez((I[0] + sd * 2, I[1] + 22), (I[0] + sd * 4, I[1] + 90), (X(40), 600), (X(46), 646), 24))
        apex = (ec[0] + sd * 2, ec[1] - 52)
        for dxy in ((0, -14), (-7, -6), (7, -6)):
            lines.append(circle_pts((apex[0] + dxy[0], apex[1] + dxy[1]), 4.4, 20))
    lines.append(spline([(CX, 300), (CX - 16, 330), (CX, 372), (CX + 16, 330), (CX, 300)], False, 8))
    for ln in lines:
        s.ridge(ln, r=2.4, a=3.2)
        gold = np.maximum(gold, s.line(ln, 4.6))
    from scipy import ndimage
    s.material(ndimage.gaussian_filter(gold, 0.4 * S), GOLD)
    spires = []
    for dx, h, w in ((-150, 150, 30), (150, 150, 30), (-84, 230, 38), (84, 230, 38), (0, 320, 50)):
        x = CX + dx
        ytop = min(p[1] for p in out if abs(p[0] - x) < 6)
        sp, pts = spire_sculpt(S, (x, ytop + 34), h + 34, w, seed=int(dx) + 300)
        edgeg = np.clip(1 - sp.edge / 3.5, 0, 1) * (sp.alpha > 0.5)
        sp.material(edgeg, GOLD)
        spires.append((sp, (x, ytop + 34 - (h + 34) * 0.4)))

    C0 = (CX, 470)
    back = aura(A, C0, 520, "#7A3FD0", 0.34)
    back += dust(C0, 330, 520, 140, "#E6D6FF", 55)
    E.svg(back)
    E.glow(rose_window(A, C0, 300), pulse=0.12, speed=1.0)
    for sp, gp in spires:
        E.sculpt(sp, CRACKLE)
    gems = []
    for sp, gp in spires:
        gems += [circle(gp, 10, fill="#9C62E8", opacity="0.5", filter="url(#haze)")]
        gems += crystal([(gp[0], gp[1] - 12), (gp[0] + 6, gp[1]), (gp[0], gp[1] + 12), (gp[0] - 6, gp[1])], (gp[0] - 1, gp[1] - 2), gem_ramp(*AMETHYST), core=0.8, A=A, line="#FFFFFF")
    E.svg(gems)
    holes = []
    for f_ in (fR, fL):
        c = f_["eye_c"]
        holes += [path(poly(f_["eye"]), fill="#06070C"), circle((c[0], c[1] + 6), 22, fill="#FF9A2E", opacity="0.7", filter="url(#haze)")]
    E.glow(holes, pulse=0.35)
    E.sculpt(s, CRACKLE)
    front = []
    fore = (CX, 336)
    front += [circle(fore, 30, fill="#9C62E8", opacity="0.55", filter="url(#bloom)")]
    front += crystal([(fore[0], fore[1] - 25), (fore[0] + 11, fore[1]), (fore[0], fore[1] + 25), (fore[0] - 11, fore[1])],
                     (fore[0] - 2, fore[1] - 5), gem_ramp(*AMETHYST), core=0.9, A=A, line="#FFFFFF")
    for sd in (1, -1):
        front += pendant(A, (CX + sd * 172, 432), 300, AMETHYST, sway=sd * 0.25)
    E.svg(front)
    E.sparkles([(CX, 120, 16, 0.1), (fore[0] - 8, fore[1] - 14, 10, 0.4), (CX - 330, 380, 9, 0.65), (CX + 300, 300, 9, 0.85)])
    return E


# --- 9 Grandmaster: Grim --------------------------------------------------------------------------

BONE = Material("#1A120B", "#B3A184", "#F3EAD8", spec=0.45, spec_p=60, sheen=0.1, sheen_p=8, wrap=0.3, ambient=0.1,
                rim="#FF6A5A", rim_k=0.45, rim_p=2.4, bounce="#B8323A", bounce_k=0.12, ao_r=7, ao_k=0.11, refl=0.06)
HORN = Material("#0A0606", "#4A3A30", "#D8C6A8", spec=0.8, spec_p=120, sheen=0.12, sheen_p=10, wrap=0.25, ambient=0.08,
                rim="#FF6A5A", rim_k=0.5, rim_p=2.2, ao_r=6, ao_k=0.1, refl=0.12)
DARKIRON = metal("#050607", "#2A2E35", "#8A929D", spark="#E4E9EF", rim="#FF6A5A", rim_k=0.35)
LEATHER = Material("#0A0503", "#3A2216", "#7A5040", spec=0.2, spec_p=20, sheen=0.05, wrap=0.3, ambient=0.1)


def grandmaster(S):
    A = Art()
    E = Emblem(A, S)
    right = [(CX, 252), (CX + 70, 258), (CX + 134, 300), (CX + 164, 380), (CX + 154, 470), (CX + 118, 556), (CX + 76, 650),
             (CX + 36, 748), (CX, 836)]
    out = pointed_outline(right)
    s = Sculpt(out, S=S)
    base_form(s, CX, 252, 836, 164, depth=128, edge=18)
    s.ridge([(CX, 262), (CX, 828)], r=lambda t: 10 - 6 * t, a=lambda t: 10 + 14 * math.sin(math.pi * min(1.0, t * 1.3)))
    for sd in (1, -1):
        X = lambda dx: CX + sd * dx
        s.ridge(bez((X(10), 372), (X(60), 350), (X(112), 352), (X(156), 380), 30), r=16, a=14)
        s.blob((X(80), 438), 62, 52, -26)
        s.blob((X(130), 520), 30, 46, 10)
        s.blob((X(92), 566), 34, 40, -12)
        s.ridge([(X(20), 600), (X(30), 640)], r=3, a=-6)
    sockets = [circle_pts((CX + sd * 80, 440), 34, 48) for sd in (1, -1)]
    for so in sockets:
        s.hole(so, 12, 16)
    for k, (st, hd) in enumerate((((CX - 70, 280), 100), ((CX + 120, 320), 150), ((CX + 40, 600), 70), ((CX - 110, 520), 60))):
        s.groove_line(walk(st, hd, 9, 12, 28, 90 + k), 1.5, 3.0, soft=0.4)
    s.z += s.noise(2.0, 5) * 0.4
    s.mult = 1 - 0.25 * s.speckle(260, 0.4, 1.4, 7)
    horns = []
    for sd in (1, -1):
        X = lambda dx: CX + sd * dx
        sp = bez((X(140), 330), (X(226), 250), (X(196), 116), (X(76), 70), 50)
        horns.append(tube(S, sp, lambda t: 50 * (1 - t) ** 0.85 + 1.5, h=0.5, rib=False, rings=9))
    spikes = []
    for sd in (1, -1):
        X = lambda dx: CX + sd * dx
        sp = [(X(150), 430), (X(310), 196)]
        sp = [(sp[0][0] + (sp[1][0] - sp[0][0]) * t, sp[0][1] + (sp[1][1] - sp[0][1]) * t) for t in np.linspace(0, 1, 30)]
        t_ = tube(S, sp, lambda t: 26 * (1 - t) ** 1.0 + 1, h=0.5, rib=True)
        wraps = np.zeros_like(t_.z)
        for tt in (0.12, 0.2, 0.28):
            p = sp[int(tt * 29)]
            band = [(p[0] - 18, p[1] - 8), (p[0] + 18, p[1] + 8)]
            t_.ridge(band, r=4, a=3)
            wraps = np.maximum(wraps, t_.line(band, 9))
        t_.material(wraps * (t_.alpha > 0.5), LEATHER)
        spikes.append(t_)

    C0 = (CX, 480)
    back = aura(A, C0, 520, "#B8323A", 0.34)
    back += dust(C0, 320, 520, 120, "#FFC9BC", 66)
    Ec = (CX, 214)
    cor = A.uid("cor")
    A.defs.append(radial(cor, [(0, "#000000", 1), (0.46, "#000000", 1), (0.5, "#FFE2B0", 1), (0.56, "#FF6A2A", 0.85), (0.75, "#B8323A", 0.35), (1, "#B8323A", 0)],
                         cx=Ec[0], cy=Ec[1], r=220, units="userSpaceOnUse"))
    g8 = rng(88)
    streamers = []
    for k in range(48):
        a = g8.uniform(0, 2 * math.pi)
        r0, r1 = 104, 104 + g8.uniform(40, 140)
        pts = [(Ec[0] + (r0 + (r1 - r0) * t) * math.cos(a + 0.15 * math.sin(t * 5 + k)), Ec[1] + (r0 + (r1 - r0) * t) * math.sin(a + 0.15 * math.sin(t * 5 + k))) for t in np.linspace(0, 1, 13)]
        streamers.append(path(poly(pts, close=False), fill="none", stroke="#FF8A4A", stroke_width=f"{g8.uniform(0.6, 1.8):.1f}", opacity=f"{g8.uniform(0.2, 0.55):.2f}"))
    E.svg(back + [circle(Ec, 220, fill=f"url(#{cor})")])
    E.spin(streamers, Ec, turns=0.08)
    E.svg([circle(Ec, 102, fill="#040305"), circle(Ec, 103, fill="none", stroke="#FFD9A0", stroke_width="1.6", opacity="0.8")])
    bead = (Ec[0] - 72, Ec[1] - 72)
    E.glow([circle(bead, 18, fill="#FFE2B0", opacity="0.8", filter="url(#haze)"), circle(bead, 3.6, fill="#FFFFFF")], pulse=0.5, speed=1.0)
    for sp in spikes:
        E.sculpt(sp, DARKIRON)
    for h in horns:
        E.sculpt(h, HORN)
    holes = []
    for so in sockets:
        c = centroid(so)
        holes += [path(poly(so), fill="#030203"), circle((c[0], c[1] + 4), 10, fill="#FF3A1A", opacity="0.9", filter="url(#haze)"),
                  circle((c[0], c[1] + 4), 3.2, fill="#FFD0A0")]
    E.glow(holes, pulse=0.45, speed=1.0)
    E.sculpt(s, BONE)
    E.sparkles([(CX - 76, 70, 14, 0.2), (CX + 76, 70, 12, 0.6), (bead[0], bead[1], 16, 0.0), (CX + 300, 200, 9, 0.85)])
    return E


# --- 10 Challenger: Sovereign ---------------------------------------------------------------------

PORCELAIN = Material("#2A2318", "#D8CDBC", "#FFFFFF", spec=1.0, spec_p=300, sheen=0.08, sheen_p=10, wrap=0.24, ambient=0.11,
                     rim="#8FEFFF", rim_k=0.45, rim_p=2.3, bounce="#FFB03A", bounce_k=0.1, ao_r=6, ao_k=0.14,
                     pool="#D9A23A", pool_k=0.95, pool_lo=0.3, pool_hi=1.6, refl=0.15)
CYAN = ("#EBFDFF", "#56CBE4")


def sovereign_face(S):
    from maskkit import features, mood_geo, sculpt_half, carve_details
    right = [(CX, 300), (CX + 84, 304), (CX + 146, 340), (CX + 172, 414), (CX + 170, 504), (CX + 150, 594), (CX + 112, 668),
             (CX + 58, 720), (CX, 740)]
    out = face_outline(right)
    g = mood_geo("serene", mouth="closed", top=300, chin=740, k=0.92, ex=78, ey=476, ew=46, up=12, lo=9, idy=4, ody=-4, tip=566, my=662, mw=40)
    fR, fL = features("serene", 1, g), features("serene", -1, g)
    s = Sculpt(out, S=S)
    base_form(s, CX, 300, 740, 172, depth=130, edge=20)
    sculpt_half(s, "serene", 1, g, fR, center=True)
    sculpt_half(s, "serene", -1, g, fL, center=False)
    carve_details(s, g, fR)
    for sd in (1, -1):
        X = lambda dx: CX + sd * dx
        for c_, r0, r1, turns, a0, sp_ in (((X(60), 370), 22, 4, 1.2, 200, 1), ((X(128), 390), 20, 3, 1.15, 300, -1), ((X(146), 560), 22, 3, 1.15, 90, 1),
                                           ((X(96), 640), 14, 2, 1.1, 160, -1), ((X(150), 470), 12, 2, 1.0, 30, 1)):
            spr = spiral(c_, r0, r1, turns, a0 if sd > 0 else 180 - a0, sp_ * sd, 70)
            s.ridge(spr, r=4.0, a=5)
            s.ridge([(c_[0] + (x - c_[0]) * 0.82, c_[1] + (y - c_[1]) * 0.82) for x, y in spr], r=2.4, a=-3)
        s.ridge(bez((X(30), 404), (X(70), 396), (X(110), 404), (X(140), 420), 20), r=3, a=-2.5)
        for k in range(6):
            c = (X(20 + k * 24), 330 + 6 * math.sin(k * 1.3))
            s.ridge(spiral(c, 8, 2, 0.9, 200 if k % 2 else 20, 1 if k % 2 else -1, 30), r=2.2, a=2.6)
        for k in range(8):
            th = k * math.pi / 4
            c = (X(126), 612)
            s.ridge([c, (c[0] + 13 * math.cos(th), c[1] + 13 * math.sin(th))], r=2.6, a=2.4)
        s.blob((X(126), 612), 5, 5, 4)
        for k in range(5):
            th = math.radians(-60 + k * 30)
            c = (X(42), 690)
            s.ridge([c, (c[0] + sd * 22 * math.cos(th), c[1] + 22 * math.sin(th))], r=2.2, a=2.4)
    return s, fR, fL


def sovereign(S):
    A = Art()
    E = Emblem(A, S)
    s, fR, fL = sovereign_face(S)
    sun = (CX, 352)
    medal = circle_pts(sun, 30, 60)
    md = Sculpt(medal, S=S, pad=40)
    md.pillow(16, 10)
    md.ridge(circle_pts(sun, 22, 60), r=2, a=-2)
    flames = []
    for k in range(12):
        a = math.radians(k * 30 - 90)
        sp = []
        for t in np.linspace(0, 1, 24):
            rr = 28 + 34 * t
            aa = a + 0.2 * math.sin(t * math.pi * 1.6)
            sp.append((sun[0] + rr * math.cos(aa), sun[1] + rr * math.sin(aa)))
        flames.append(tube(S, sp, lambda t: 9 * (1 - t) ** 0.9 + 0.8, h=0.45, rib=False))
    C0 = (CX, 500)
    ring_o, ring_i = circle_pts(C0, 330, 240), circle_pts(C0, 300, 240)
    rg = Sculpt(ring_o, S=S, pad=6)
    rg.hole(ring_i, 4, 4)
    rg.pillow(15, 9)
    for k in range(12):
        a = math.radians(-90 + 15 + k * 30)
        p = (C0[0] + 315 * math.cos(a), C0[1] + 315 * math.sin(a))
        rot = a + math.pi / 2
        lid = []
        for i in range(28):
            t = i * 2 * math.pi / 28
            u, v = 13 * math.cos(t), 6.2 * math.sin(t) * abs(math.sin(t)) ** 0.2
            lid.append((p[0] + u * math.cos(rot) - v * math.sin(rot), p[1] + u * math.sin(rot) + v * math.cos(rot)))
        rg.ridge(lid + [lid[0]], r=1.6, a=2.4)
        rg.blob(p, 3.6, 3.6, 2.4)
    tongues = []
    fo = Polygon(face_outline([(CX, 300), (CX + 84, 304), (CX + 146, 340), (CX + 172, 414), (CX + 170, 504), (CX + 150, 594), (CX + 112, 668),
                               (CX + 58, 720), (CX, 740)]))
    for k in range(12):
        a = -90 + k * 30
        if 60 <= (a % 360) <= 120:
            continue
        ca = math.radians(a)
        r0 = 120
        while fo.contains(Point(C0[0] + r0 * math.cos(ca), C0[1] + r0 * math.sin(ca))):
            r0 += 4
        r0 -= 30
        sp = []
        for t in np.linspace(0, 1, 30):
            rr = r0 + (304 - r0) * t
            aa = math.radians(a + 6 * math.sin(t * math.pi * 2.0 + k))
            sp.append((C0[0] + rr * math.cos(aa), C0[1] + rr * math.sin(aa)))
        tongues.append(tube(S, sp, lambda t: 46 * (1 - t) ** 1.35 * (0.8 + 0.2 * math.cos(t * 7)) + 1.5, h=0.32, rib=True))
    spikes = []
    for k, (da, L, w) in enumerate(((0, 330, 40), (-12, 280, 32), (12, 280, 32), (-24, 236, 28), (24, 236, 28), (-36, 196, 24), (36, 196, 24),
                                    (-48, 160, 20), (48, 160, 20))):
        a = math.radians(-90 + da)
        root = (C0[0] + 200 * math.cos(a), C0[1] + 200 * math.sin(a))
        sp = [(root[0] + (L + 130) * t * math.cos(a), root[1] + (L + 130) * t * math.sin(a)) for t in np.linspace(0, 1, 30)]
        spikes.append(tube(S, sp, lambda t, w=w: w * (1 - t) ** 1.0 + 1, h=0.55, rib=True))

    back = aura(A, C0, 520, "#2AA6C8", 0.28) + aura(A, C0, 380, "#FFC35A", 0.24)
    back += dust(C0, 300, 520, 170, "#E9FBFF", 77)
    rays = []
    for k in range(90):
        a = math.radians(k * 4)
        L = 500 if k % 5 == 0 else (450 if k % 2 == 0 else 400)
        rays.append(path(poly([(C0[0] + 230 * math.cos(a), C0[1] + 230 * math.sin(a)), (C0[0] + L * math.cos(a), C0[1] + L * math.sin(a))], close=False),
                         stroke=GOLDM.hi, stroke_width="1.6" if k % 5 == 0 else "0.8", opacity="0.4" if k % 5 == 0 else "0.22"))
    E.svg(back)
    E.spin(rays, C0, step_deg=4)
    for sp in spikes[::-1]:
        E.sculpt(sp, GOLD)
    E.sculpt(rg, GOLD)
    for t_ in tongues:
        E.sculpt(t_, GOLD)
    gems = []
    for k in range(9):
        da = (0, -12, 12, -24, 24, -36, 36, -48, 48)[k]
        a = math.radians(-90 + da)
        p = (C0[0] + 360 * math.cos(a), C0[1] + 360 * math.sin(a))
        gems += [circle(p, 12, fill=CYAN[1], opacity="0.5", filter="url(#haze)")] + gem(p, 7 if k else 9, *CYAN)
    E.svg(gems)
    holes = []
    for f_ in (fR, fL):
        c = f_["eye_c"]
        holes += [path(poly(f_["eye"]), fill="#06070C"), circle((c[0], c[1] + 3), 20, fill="#FFB03A", opacity="0.85", filter="url(#haze)")]
    E.glow(holes, pulse=0.35)
    E.sculpt(s, PORCELAIN)
    for fl in flames:
        E.sculpt(fl, GOLD)
    E.sculpt(md, GOLD)
    E.glow([circle(sun, 18, fill="#FF9A2E", opacity="0.9", filter="url(#haze)"), circle(sun, 9, fill="#FFE9A8"), circle(sun, 4, fill="#FFFFFF")], pulse=0.4, speed=2.0)
    E.sparkles([(CX, 40, 18, 0.1), (CX - 140, 330, 11, 0.4), (CX + 300, 240, 10, 0.65), (CX - 300, 240, 10, 0.9), (sun[0] - 10, sun[1] - 12, 10, 0.25)])
    return E


TIERS = {"Iron": iron, "Bronze": bronze, "Silver": silver, "Gold": gold, "Platinum": platinum,
         "Emerald": emerald, "Diamond": diamond, "Master": master, "Grandmaster": grandmaster, "Challenger": sovereign}


if __name__ == "__main__":
    args = [a for a in sys.argv[1:] if not a.startswith("--")]
    out_dir = args[0] if args else "/tmp/masks"
    names = args[1:] or list(TIERS)
    os.makedirs(out_dir, exist_ok=True)
    for t in names:
        still(TIERS[t], os.path.join(out_dir, f"{t.lower()}.png"))
        if "--movie" in sys.argv:
            movie(TIERS[t], os.path.join(out_dir, f"{t.lower()}.mp4"))
        print(t, "ok")
