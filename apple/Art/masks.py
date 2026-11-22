"""Rank masks: a sculpted porcelain face per tier, rimmed and inlaid in metal, with the Ember
(the reward currency's cut flame-crystal) burning inside every one.

Every rank has its own mask shape. Ranks one to seven are half faces, split down the middle:
laughing halves keep the viewer's left, crying halves the right (comedy sits on the left in the
classic pair). They alternate the way building a habit does, struggle then reward:
  Iron       cries   no eyes: a chiseled iron block, its eye sealed; an ember tear leaks out.
                     The missing half is the iron wire frame of a face, its coal the only eye.
  Bronze     laughs  elongated, Greek. The missing half is bronze column flutes, ember light
                     glowing between them; a bronze mandorla behind.
  Silver     cries   elongated marble, a sharp chin, tears carved as flowing grooves, no mouth.
                     The missing half is the night sky; the moon is its eye.
  Gold       laughs  a round sun face with baroque swirls, a halo of flames and carved eyes.
                     The missing half is the sunrise; the sun is its eye.
  Platinum   cries   angular (a notched brow), celadon, kintsugi. The missing half is black
                     stone breaking into shards and dust.
  Emerald    laughs  a leaf of jade; the seam is the leaf's vein; the missing half grows leaves.
  Diamond    cries   one eye: the porcelain eye is shut, the only open eye is a diamond.
Master, Grandmaster and Challenger are full faces: gothic, horned, and three faces in one.

Each emblem is planned in layers, back to front: aura and dust, the back ornament (the tier's
silhouette), the missing half, the ember behind the openings, the sculpted face, the metal work,
gems and glints.

Run: python3 apple/Art/masks.py OUT_DIR [Tier ...]   (writes one SVG per tier)
"""

import math
import os
import sys

import numpy as np

from shapely import MultiPoint, voronoi_polygons
from shapely.geometry import Point, Polygon

from kit import circle, group, linear, path, poly, radial, rng, svg
from maskkit import (CX, EMBER, SIZE, Art, pointed_outline, arc_frame, aura, base_form, beads, broken_seam, carve_details, centroid,
                     circle_pts, clip, crystal, drop, dust, ember_hole, ember_mark, face_outline, features, gem,
                     gild, glints, half_arc, half_plane, hex_pts, hex_stud, inlay, kept_run, laugh_rays, mir,
                     moon_phase, mood_geo, nose, push, ramp_of, ring, sculpt_half, setting, shift, spline, leaf_cut,
                     split_face, walk, x_at, brow_inlay)
from metal import GOLDM, Metal, bez, darken, densify, feather, resample, rivet, spine_shape, tone, meander_along, frame
from porcelain import Material, Sculpt


def block_outline(right, step=4):
    """A face with straight, chiselled edges (no smoothing)."""
    return densify(right + [(2 * CX - x, y) for x, y in reversed(right[1:-1])], step)


def spiral(c, r0, r1, turns, a0=0.0, side=1, n=60):
    out = []
    for i in range(n):
        t = i / (n - 1)
        a = math.radians(a0) + side * t * turns * 2 * math.pi
        r = r0 + (r1 - r0) * t
        out.append((c[0] + r * math.cos(a), c[1] + r * math.sin(a)))
    return out


# --- Iron: tears at the start (no eyes) ----------------------------------------------------------

IRON = Metal("#AEB5BF", "#565C65", "#1E2227")


def iron_tier(A):
    sd = 1
    right = [(CX, 270), (CX + 118, 266), (CX + 178, 294), (CX + 192, 372), (CX + 188, 482), (CX + 172, 590),
             (CX + 134, 672), (CX + 72, 722), (CX, 736)]
    out = block_outline(right)
    g = mood_geo("cry", eye="sealed", mouth="closed", top=266, chin=736, mw=62, my=642)
    f = features("cry", sd, g)
    seam = broken_seam(19, 266, 736)
    left, kept = split_face(out, seam)

    ey = g["ey"]

    def stone(sc):
        """Sand-cast iron: fine pitting that catches the light, and iron-spot freckles."""
        sc.z += sc.noise(0.7, 3) * 0.16 + sc.noise(1.6, 4) * 0.12 + sc.noise(16, 5) * 0.6
        sc.mult = 1 - 0.35 * sc.speckle(420, 0.3, 1.0, 5)
        sc.paint(sc.speckle(70, 0.7, 2.0, 6), "#6E3A1E", 0.35)

    s = Sculpt(out, S=2.5)
    s.cut(half_plane(seam, -1))
    base_form(s, CX, 266, 736, 192, depth=112, edge=16)
    sculpt_half(s, "cry", sd, g, f, nose_k=1.6)
    s.blob((CX + 84, ey - 36), 78, 22, 12)          # a heavy, brooding brow
    s.blob((CX + 92, ey + 4), 64, 40, -10)         # the hollow under it
    s.blob((CX + 150, ey + 40), 34, 70, 9)         # a hard cheekbone
    s.blob((CX + 120, ey + 150), 36, 46, -9)       # the cheek falls in below it
    stone(s)
    carve_details(s, g, f)
    o = f["lash"][-1]
    trail = bez((o[0] - 6, o[1] + 6), (o[0] + 6, o[1] + 48), (o[0] - 8, o[1] + 90), (o[0] + 2, o[1] + 130), 26)
    s.groove_line(trail, 3.0, 4.5, soft=0.6)
    for k, (st, hd) in enumerate((((CX + 120, 290), 104), ((CX + 184, 524), 166))):
        s.groove_line(walk(st, hd, 9, 12, 26, 40 + k), 1.5, 3.0, soft=0.4)
    mat = Material("#040506", "#262A31", "#78808B", spec=0.8, spec_p=80, sheen=0.2, sheen_p=9, wrap=0.22, ambient=0.08,
                   rim="#8FA3BA", rim_k=0.5, rim_p=2.4, bounce="#FF6A1E", bounce_k=0.06, ao_r=7, ao_k=0.12)
    face = s.image(mat, relief=1.2)
    s2 = Sculpt(out, S=2.5)
    s2.cut(half_plane(seam, 1))
    base_form(s2, CX, 266, 736, 192, depth=112, edge=16)
    stone(s2)
    A.defs.append(s2.image(mat, id="ironshell"))

    C0 = (CX, 502)
    back = aura(A, C0, 470, "#56657A", 0.3) + aura(A, (CX, 790), 330, "#FF6A1E", 0.16)
    back += dust(C0, 300, 470, 60, "#9FB0C4", 8)
    g2 = rng(29)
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
    # the missing half: the face's wire frame, not yet built; its coal is the mask's only eye
    larc = half_arc(out, -1)
    wire = gild(A, larc, 8, IRON)
    xs, xo = x_at(seam, 334), x_at(larc, 356)
    forehead = bez((xs - 4, 334), (CX - 60, 312), (CX - 130, 314), (xo + 2, 356), 30)
    contour = [p for p in shift(larc, 58) if 350 < p[1] < 664]
    eye_m = mir(f["eye"])
    em = centroid(eye_m)
    cheek = bez((CX - 104, em[1] + 58), (CX - 78, 560), (CX - 52, 584), (CX - 64, 640), 24)
    jaw = bez((x_at(larc, 610) + 4, 610), (CX - 120, 664), (CX - 60, 704), (x_at(seam, 716) - 6, 716), 24)
    for curve, w in ((forehead, 4.6), (contour, 4.6), (mir(f["brow"]), 5.2), (cheek, 4.2), (jaw, 4.2),
                     (mir([p for p in f["mid"] if p[0] >= CX - 2]), 4.6)):
        wire += gild(A, curve, w, IRON)
    wire += gild(A, eye_m, 5.2, IRON, closed=True)
    for p in (forehead[0], forehead[-1], contour[0], contour[-1], mir(f["brow"])[0], mir(f["brow"])[-1], cheek[0], jaw[0], jaw[-1]):
        wire += rivet(p, 4.6, IRON)
    coal = [(em[0] + (x - em[0]) * 0.74, em[1] + (y - em[1]) * 0.62) for x, y in resample(eye_m + [eye_m[0]], 9)[:-1]]
    wire += [circle(em, 46, fill="#FF5A14", opacity="0.6", filter="url(#bloom)")]
    wire += crystal(coal, (em[0] - 6, em[1] - 3), EMBER, core=0.8, A=A)
    chips = []
    gc = rng(77)
    for k, (y, sz, dx, dy, rot) in enumerate(((360, 17, -20, 10, -14), (452, 12, -34, 16, 22), (520, 21, -18, 12, -9),
                                              (598, 11, -40, 22, 30), (664, 15, -26, 16, -20), (420, 7, -52, 30, 40))):
        x = x_at(seam, y) - sz * 0.45
        pts = [(x + sz * gc.uniform(0.6, 1.0) * math.cos(math.radians(a + gc.uniform(-14, 14))),
                y + sz * gc.uniform(0.6, 1.0) * math.sin(math.radians(a + gc.uniform(-14, 14)))) for a in range(0, 360, 60)]
        chips.append(group([group(['<use href="#ironshell"/>'], clip_path=clip(A, pts)),
                            group([path(poly(pts), fill="none", stroke="#08090B", stroke_width="1.2", opacity="0.6")], clip_path=clip(A, half_plane(seam, -1)))],
                           transform=f"translate({dx},{dy}) rotate({rot} {x:.1f} {y:.1f})"))
    # the shut eye leaks light; the tear is an ember
    leak = [group([path(poly(f["lash"], close=False), fill="none", stroke="#FF6A14", stroke_width="5", stroke_linecap="round", opacity="0.85")], filter="url(#glow)"),
            path(poly(f["lash"], close=False), fill="none", stroke="#FFC46A", stroke_width="1.8", stroke_linecap="round")]
    leak += [group([path(poly(trail, close=False), fill="none", stroke="#FF6A14", stroke_width="5", stroke_linecap="round")], filter="url(#glow)"),
             path(poly(trail, close=False), fill="none", stroke="#FFC46A", stroke_width="2.2", stroke_linecap="round"),
             path(poly(trail, close=False), fill="none", stroke="#FFF4D6", stroke_width="0.9", stroke_linecap="round")]
    dp = (trail[-1][0] + 1, trail[-1][1] + 23)
    leak += [circle(dp, 32, fill="#FF5A14", opacity="0.55", filter="url(#bloom)")]
    leak += crystal(drop(dp, 11.5, 27, 6), (dp[0] - 3, dp[1] - 4), EMBER, core=0.9, A=A)
    sparks = []
    for _ in range(30):
        x, y = g2.uniform(CX - 270, CX + 230), g2.uniform(160, 470)
        rr = g2.uniform(0.8, 2.4)
        sparks += [circle((x, y), rr * 2.8, fill="#FF6A1E", opacity="0.3", filter="url(#haze)"), circle((x, y), rr, fill="#FFD08A", opacity=f"{g2.uniform(0.5, 1):.2f}")]
    body = [group(wire, filter="url(#lift)"), face, group(chips, filter="url(#lift)"), group(leak)]
    return back, body + sparks


# --- Bronze: the first wins (elongated, Greek) ------------------------------------------------------

BRONZE = Metal("#EDC59A", "#A9713F", "#56341B")


def mandorla(c, w, h, n=90):
    """A pointed oval (two circle arcs meeting at the top and the bottom)."""
    d = ((h / 2) ** 2 - w * w) / (2 * w)
    R = w + d
    a = math.degrees(math.atan2(h / 2, d))
    right = [(c[0] - d + R * math.cos(math.radians(t)), c[1] + R * math.sin(math.radians(t))) for t in [-a + 2 * a * i / n for i in range(n + 1)]]
    left = [(2 * c[0] - x, y) for x, y in reversed(right[1:-1])]
    return right + left


def bronze_tier(A):
    sd = -1
    right = [(CX, 240), (CX + 82, 238), (CX + 134, 262), (CX + 156, 330), (CX + 158, 430), (CX + 150, 540),
             (CX + 128, 640), (CX + 90, 716), (CX + 42, 758), (CX, 772)]
    out = face_outline(right)
    g = mood_geo("laugh", top=238, chin=772, k=0.83, ex=72, ey=420, ew=46, up=42, lo=-10, idy=6, ody=0,
                 tip=510, my=586, mw=74, mup=-2, mlo=60, mcd=-22)
    f = features("laugh", sd, g)
    seam = [(CX, 200), (CX, 800)]
    kept, other = split_face(out, seam)
    s = Sculpt(out, S=2.5)
    s.cut(half_plane(seam, 1))
    base_form(s, CX, 238, 772, 158, depth=120, edge=20)
    sculpt_half(s, "laugh", sd, g, f)
    carve_details(s, g, f)
    s.flutes(CX - 160, CX, 12.5, 3.2, cover=np.clip((s.Y - 652) / 26, 0, 1))
    s.paint(s.speckle(900, 0.2, 0.5, 9), "#B8957A", 0.16)
    mat = Material("#2E1F14", "#C4A080", "#FCEEDD", spec=0.2, spec_p=46, sheen=0.1, sheen_p=7, wrap=0.28, ambient=0.1,
                   rim="#FFB070", rim_k=0.42, rim_p=2.4, bounce="#FF8A3A", bounce_k=0.1, ao_r=9, ao_k=0.09)
    face = s.image(mat, relief=1.15)

    C0 = (CX, 500)
    back = aura(A, C0, 480, "#B5733A", 0.32)
    back += dust(C0, 300, 480, 80, "#F2C89A", 12)
    mo = mandorla(C0, 246, 708)
    parts, inner = frame(mo, BRONZE, widths=(6, 13, 5), step=3)
    back += parts
    band = densify(mo, 3)
    back.append(path(poly(shift_closed(band, 12.5)), fill="none", stroke="#1A0F08", stroke_width="11"))
    back += meander_along(shift_closed(band, 7), BRONZE, height=11, unit=20)
    for t in (0.17, 0.33, 0.67, 0.83):
        p = resample(mo + [mo[0]], 400)[int(t * 399)]
        q = shift_closed_point(mo, p, 12.5)
        back += hex_stud(q, 10, BRONZE)
    bot = (CX, C0[1] + 354 - 22)
    back += [circle(bot, 40, fill="#FF6A1E", opacity="0.5", filter="url(#bloom)")]
    back += gild(A, hex_pts(bot, 23, 30), 6, BRONZE, closed=True)
    back += crystal(hex_pts(bot, 18, 30), (bot[0] - 3, bot[1] - 4), EMBER, core=0.8, A=A)
    top = (CX, C0[1] - 354)
    p, _ = spine_shape([(CX, top[1] + 30), (CX, top[1] - 46)], feather(26, "spear"), BRONZE, n=24, band=0.2)
    back += p
    # the missing half: bronze column flutes, the ember glowing between them
    eye_m = mir(f["eye"])
    emc = centroid(eye_m)
    glow_id = A.uid("bg")
    A.defs.append(radial(glow_id, [(0, "#FFD27A", 1), (0.25, "#F28A12", 0.95), (0.6, "#8F2108", 0.85), (1, "#1A0703", 1)],
                         cx=emc[0], cy=emc[1] + 40, r=330, units="userSpaceOnUse"))
    rarc = half_arc(out, 1)
    g5 = rng(51)
    bars, tops = [], []
    xs_ = [CX + 9 + i * 15.2 for i in range(10)]
    for i, x0 in enumerate(xs_):
        ytop = min(p[1] for p in rarc if abs(p[0] - x0) < 8) - g5.uniform(8, 64) * (1 - abs(i - 4.5) / 9)
        ybot = max(p[1] for p in rarc if abs(p[0] - x0) < 8)
        pts = []
        for k in range(60):
            y = ytop + (ybot - ytop) * k / 59
            dxe = x0 - emc[0]
            w = math.exp(-(dxe / 44) ** 2)
            bend = 30 * w * math.exp(-((y - emc[1]) / 38) ** 4) * (1 if dxe >= 0 else -1)
            pts.append((x0 + bend, y))
        tops.append(pts[0])
        prof = lambda t: 11.5 if t > 0.06 else 11.5 * (0.35 + t / 0.06 * 0.65)
        p, (lft, rgt, sp) = spine_shape(pts, prof, BRONZE, n=60, band=0.1)
        bars.append(p)
    lattice = [path(poly(other), fill=f"url(#{glow_id})")]
    lattice += [group([x for b in bars for x in b], clip_path=clip(A, Polygon(other).union(Polygon(
        [(CX, 100), (CX + 220, 100), (CX + 220, 330), (CX, 330)])).exterior.coords[:-1]))]
    eyehole = [(emc[0] + 26 * math.cos(math.radians(a)), emc[1] + 18 * math.sin(math.radians(a))) for a in range(0, 360, 10)]
    lattice += [circle(emc, 44, fill="#FF6A1E", opacity="0.55", filter="url(#bloom)")]
    lattice += gild(A, eyehole, 5, BRONZE, closed=True)
    lattice += crystal(resample(eyehole + [eyehole[0]], 9)[:-1], (emc[0] - 4, emc[1] - 4), EMBER, core=0.8, A=A)
    # a fillet across the brow binds porcelain and flutes; a strap binds the flutes below
    fillet = [(CX - 150, 300), (CX - 60, 292), (CX, 290), (CX + 60, 292), (CX + 152, 300)]
    fillet = spline(fillet, False, 8)
    straps = []
    straps += [group(gild(A, fillet, 15, BRONZE), clip_path=clip(A, Polygon(out).buffer(6).exterior.coords[:-1]))]
    for p in resample(fillet, 9)[1:-1]:
        straps += rivet(p, 2.6, BRONZE)
    strap = spline([(CX + 4, 690), (CX + 60, 694), (CX + 120, 676)], False, 8)
    straps += [group(gild(A, strap, 11, BRONZE), clip_path=clip(A, other))]
    holes = []
    holes += ember_hole(A, f["eye"], "#FFB03A", 0.9)
    holes += ember_hole(A, f["mouth"], "#FF9A2E", 0.85)
    holes = group(holes, clip_path=clip(A, kept))
    front = []
    larc = half_arc(out, -1)
    front += arc_frame(larc, BRONZE, widths=(4, 8, 3), inward=1)
    front += gild(A, [(CX, 244), (CX, 768)], 8, BRONZE)
    front += gild(A, f["eye"], 5, BRONZE, closed=True)
    front += gild(A, kept_run(f["mouth"], kept), 5.5, BRONZE)
    front += brow_inlay(A, f["brow"], 8, BRONZE)
    sparks = glints([(CX - 150, 300, 10, 0.85), (CX - 4, 166, 8, 0.8), (CX - 240, 440, 8, 0.6), (emc[0] - 16, emc[1] - 20, 9, 0.9),
                     (bot[0] - 8, bot[1] - 10, 8, 0.85)])
    body = [group(lattice, filter="url(#lift)"), holes, face, group(straps), group(front)]
    return back, body + sparks


def shift_closed(pts, d):
    """A closed outline moved inward by d (it keeps its points)."""
    from metal import offset
    return offset(pts, d)


def shift_closed_point(pts, p, d):
    from metal import offset
    q = offset(pts, d)
    return min(q, key=lambda r: math.dist(r, p))


# --- Silver: the plateau (elongated marble, no mouth) -----------------------------------------------

SILVER = Metal("#F6F8FA", "#AAB5C2", "#56606E")


def silver_tier(A):
    sd = 1
    right = [(CX, 246), (CX + 58, 262), (CX + 126, 298), (CX + 166, 372), (CX + 172, 462), (CX + 152, 562),
             (CX + 112, 652), (CX + 58, 724), (CX, 772)]
    out = face_outline(right)
    g = mood_geo("cry", mouth="none", top=246, chin=772, k=0.9, ex=76, ey=440, ew=48, up=20, lo=22, idy=-12, ody=14, tip=536)
    f = features("cry", sd, g)
    seam = bez((CX, 200), (CX - 44, 380), (CX - 44, 620), (CX, 810), 48)
    night, kept = split_face(out, seam)
    s = Sculpt(out, S=2.5)
    s.cut(half_plane(seam, -1))
    base_form(s, CX, 246, 772, 172, depth=124, edge=22)
    sculpt_half(s, "cry", sd, g, f, fold=0.5)
    # tears carved as flowing grooves, from the lower lid to the point of the chin
    lo = list(reversed(f["lo"]))
    flows = []
    for j, t in enumerate((0.22, 0.5, 0.8)):
        st = lo[int(t * (len(lo) - 1))]
        st = (st[0], st[1] + 9)
        flows.append(bez(st, (st[0] + 20 + j * 14, st[1] + 64 + j * 6), (CX + 64 + j * 30, 642 + j * 12), (CX + 8 + j * 10, 756 - j * 8), 44))
    for c in flows:
        s.ridge(c, r=lambda t: 4.2 * (1 - 0.45 * t), a=lambda t: -5.5 * (1 - 0.3 * t))
        s.ridge(shift(c, -6.5), r=lambda t: 3.2 * (1 - 0.45 * t), a=2.2)
    for j in range(2):
        c = bez((CX + 30 + j * 12, 384 - j * 16), (CX + 80, 350 - j * 22), (CX + 130, 336 - j * 20), (CX + 160, 352 - j * 18), 30)
        s.ridge(c, r=4.5, a=-4)
    s.paint(s.veins(0.045, 31, angle=62, width=0.06), "#8E9AAB", 0.4)
    s.paint(s.veins(0.11, 33, angle=-30, width=0.05), "#A8B3C2", 0.25)
    mat = Material("#1B2333", "#C6CED9", "#FFFFFF", spec=0.9, spec_p=260, sheen=0.07, sheen_p=10, wrap=0.3, ambient=0.12,
                   rim="#B9D3FF", rim_k=0.38, rim_p=2.4, bounce="#5E7FB8", bounce_k=0.08, ao_r=9, ao_k=0.08,
                   pool="#6FA6E0", pool_k=0.6, pool_lo=0.6, pool_hi=3.6)
    face = s.image(mat)

    C0 = (CX, 506)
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
        back += [circle(p, 13.5, fill="none", stroke=SILVER.mid, stroke_width="1.4")]
        back += moon_phase(p, 10, (0.5 + k / 8) % 1.0, "#EEF4FF", "#1A2646")
    orbit = [(C0[0] + 382 * math.cos(math.radians(a)), C0[1] + 112 * math.sin(math.radians(a))) for a in range(0, 361, 3)]
    back.append(group([path(poly(orbit), fill="none", stroke=SILVER.light, stroke_width="1.4", opacity="0.55")], transform=f"rotate(-22 {C0[0]} {C0[1]})"))
    back.append(group(moon_phase((C0[0] + 382 * math.cos(math.radians(200)), C0[1] + 112 * math.sin(math.radians(200))), 7, 0.5, "#FFFFFF", "#1A2646"),
                      transform=f"rotate(-22 {C0[0]} {C0[1]})"))
    # the missing half: the dark side of the moon; its tears are streams of stars
    gid = A.uid("night")
    eye_m = mir(f["eye"])
    em = centroid(eye_m)
    A.defs.append(radial(gid, [(0, "#22386C", 1), (0.5, "#13204A", 1), (1, "#0A1230", 1)], cx=em[0], cy=em[1] + 30, r=280, units="userSpaceOnUse"))
    tgid = A.uid("term")
    A.defs.append(linear(tgid, [(0, "#4A6BB0", 0), (0.8, "#4A6BB0", 0.0), (1, "#7FA0E0", 0.5)], x1=CX - 200, y1=0, x2=CX - 30, y2=0, units="userSpaceOnUse"))
    sky = [path(poly(night), fill=f"url(#{gid})"), path(poly(night), fill=f"url(#{tgid})")]
    NP = Polygon(night).buffer(-8)
    g3 = rng(41)
    for _ in range(150):
        x, y = g3.uniform(CX - 200, CX), g3.uniform(240, 780)
        if NP.contains(Point(x, y)):
            sky.append(circle((x, y), g3.uniform(0.4, 1.5), fill="#EAF1FF", opacity=f"{g3.uniform(0.3, 0.95):.2f}"))

    def constellation(pts, closed=False, r=1.9):
        o = [path(poly(pts, close=closed), fill="none", stroke="#CFE0FF", stroke_width="0.9", opacity="0.55")]
        for p in pts:
            o += [circle(p, r * 2.6, fill="#BFD6FF", opacity="0.25", filter="url(#haze)"), circle(p, r, fill="#FFFFFF")]
        return o
    sky += constellation(resample(eye_m + [eye_m[0]], 9)[:-1], closed=True)
    sky += constellation(resample(mir(f["brow"]), 5), r=2.1)
    for c in flows:
        stream = mir(c)
        for i, p in enumerate(resample(stream, 16)):
            sky += [circle(p, 1.2 + (i % 3) * 0.5, fill="#FFFFFF", opacity=f"{0.45 + 0.5 * (i % 2):.2f}")]
    sky += [circle(em, 34, fill="#BFD6FF", opacity="0.45", filter="url(#bloom)")]
    mg = A.uid("moon")
    A.defs.append(radial(mg, [(0, "#FFFFFF", 1), (0.6, "#DDE8FF", 1), (1, "#9FB6E2", 1)], cx=0.4, cy=0.38, r=0.7))
    sky += [circle(em, 15, fill=f"url(#{mg})"), circle((em[0] + 4, em[1] - 3), 3.2, fill="#AFC2E6", opacity="0.6"),
            circle((em[0] - 5, em[1] + 5), 2.2, fill="#AFC2E6", opacity="0.55"), circle((em[0] + 6, em[1] + 6), 1.6, fill="#AFC2E6", opacity="0.5")]
    sky = [group(sky, clip_path=clip(A, night))]
    larc = half_arc(out, -1)
    sky += gild(A, larc, 3.2, SILVER)
    for p in resample(larc, 24)[1:-1]:
        sky += [circle(p, 1.7, fill="#FFFFFF", opacity="0.85")]
    holes = group(ember_hole(A, f["eye"], "#FFB03A", 0.8), clip_path=clip(A, kept))
    front = []
    rarc = half_arc(out, 1)
    front += arc_frame(rarc, SILVER, widths=(3.5, 7, 3), inward=-1)
    front += [group([path(poly(seam, close=False), fill="none", stroke="#BFD6FF", stroke_width="5", opacity="0.5")], filter="url(#haze)", clip_path=clip(A, out))]
    front += [group(gild(A, seam, 2.2, SILVER), clip_path=clip(A, out))]
    front += gild(A, f["eye"], 4.2, SILVER, closed=True)
    front += gild(A, f["brow"][2:-1], 2.6, SILVER)
    stone = (CX - 6, 318)
    mst = [(stone[0], stone[1] - 26), (stone[0] + 11, stone[1]), (stone[0], stone[1] + 26), (stone[0] - 11, stone[1])]
    front += [circle(stone, 26, fill="#BFD6FF", opacity="0.6", filter="url(#bloom)")]
    front += gild(A, [(stone[0], stone[1] - 31), (stone[0] + 15, stone[1]), (stone[0], stone[1] + 31), (stone[0] - 15, stone[1])], 3.6, SILVER, closed=True)
    front += crystal(mst, (stone[0] - 2, stone[1] - 5), ["#1A2646", "#2E4478", "#4F6FB0", "#7E9CD6", "#A9C1EC", "#CFE0FF", "#EDF4FF", "#FFFFFF"], core=0.9, A=A, line="#FFFFFF")
    sparks = glints([(CX + 150, 318, 11, 0.9), (CX - 330, 300, 7, 0.7), (CX + 338, 560, 6, 0.6), (stone[0] - 8, stone[1] - 18, 9, 0.95)])
    body = [group(sky, filter="url(#lift)"), holes, face, group(front)]
    return back, body + sparks


# --- Gold: the breakthrough (a round sun face) -------------------------------------------------------

def gold_tier(A):
    m = GOLDM
    sd = -1
    right = [(CX, 304), (CX + 92, 308), (CX + 158, 352), (CX + 186, 432), (CX + 182, 522), (CX + 152, 610),
             (CX + 98, 674), (CX, 700)]
    out = face_outline(right)
    g = mood_geo("laugh", top=304, chin=700, k=0.97, ex=84, ey=454, ew=54, up=48, lo=-12, idy=8, ody=2, tip=534,
                 my=592, mw=90, mup=-4, mlo=68, mcd=-26)
    f = features("laugh", sd, g)
    seam = [(CX, 260), (CX, 740)]
    kept, other = split_face(out, seam)
    s = Sculpt(out, S=2.5)
    s.cut(half_plane(seam, 1))
    base_form(s, CX, 304, 700, 186, depth=132, edge=24)
    sculpt_half(s, "laugh", sd, g, f)
    # baroque scrolls carved in relief, gilt in their hollows
    for c_, r0, r1, turns, a0, sdd in (((CX - 70, 350), 26, 4, 1.15, 200, 1), ((CX - 150, 388), 22, 3, 1.1, 300, -1),
                                       ((CX - 158, 590), 20, 3, 1.15, 90, 1)):
        sp = spiral(c_, r0, r1, turns, a0, sdd, 70)
        s.ridge(sp, r=4.2, a=5)
        s.ridge(push(sp, c_, -5), r=2.6, a=-3)
    s.mult = 1 - 0.14 * s.crackle(34, 0.7, 11)
    s.paint(s.crackle(13, 0.45, 12), "#D2A24A", 0.2)
    mat = Material("#4E3E2C", "#D9C7AA", "#FFFBF0", spec=0.95, spec_p=260, sheen=0.07, sheen_p=9, wrap=0.22,
                   ambient=0.1, rim="#FFCF7A", rim_k=0.5, rim_p=2.2, bounce="#FF9F3A", bounce_k=0.12,
                   ao_r=8, ao_k=0.09, pool="#C8962E", pool_k=0.6, pool_lo=0.6, pool_hi=3.6)
    face = s.image(mat, relief=1.2)

    C0 = (CX, 502)
    back = aura(A, C0, 490, "#E8A33A", 0.36)
    back += dust(C0, 330, 490, 110, "#FFE3A1", 5)
    # a halo of flame tongues rising from the face, and carved eyes watching from the ring
    flames = []
    fo = Polygon(out)
    for k in range(20):
        a = -90 + k * 18
        if 52 <= (a % 360) <= 128:
            continue
        long_ = k % 2 == 0
        ca = math.radians(a)
        r0 = 120
        while fo.contains(Point(C0[0] + r0 * math.cos(ca), C0[1] + r0 * math.sin(ca))):
            r0 += 4
        r0 -= 26
        r1 = 302 if long_ else 262
        pts = []
        for i in range(34):
            t = i / 33
            rr = r0 + (r1 - r0) * t
            aa = math.radians(a + (6.5 if long_ else 4.5) * math.sin(t * math.pi * 2.0 + k) * t)
            pts.append((C0[0] + rr * math.cos(aa), C0[1] + rr * math.sin(aa)))
        w0 = 38 if long_ else 26
        p, _ = spine_shape(pts, lambda t, w0=w0: w0 * (1 - t) ** 1.25 * (0.75 + 0.25 * math.cos(t * 9)) + 0.8, m, n=34, band=0.25)
        flames += p
        if long_:
            for sdd in (-1, 1):
                aa = math.radians(a + sdd * 9)
                q0 = (C0[0] + (r0 + 40) * math.cos(aa), C0[1] + (r0 + 40) * math.sin(aa))
                q1 = (C0[0] + (r0 + 86) * math.cos(aa), C0[1] + (r0 + 86) * math.sin(aa))
                pp, _ = spine_shape([q0, q1], feather(4.5, "spike"), m, n=8)
                flames += pp
    back += [group(flames, filter="url(#lift)")]
    back += ring(C0, 322, m, widths=(5, 20, 5))
    for k in range(12):
        a = math.radians(-90 + 15 + k * 30)
        p = (C0[0] + 309.5 * math.cos(a), C0[1] + 309.5 * math.sin(a))
        rot = a + math.pi / 2
        lid = []
        for i in range(28):
            t = i * 2 * math.pi / 28
            u, v = 12.5 * math.cos(t), 5.6 * math.sin(t) * abs(math.sin(t)) ** 0.2
            lid.append((p[0] + u * math.cos(rot) - v * math.sin(rot), p[1] + u * math.sin(rot) + v * math.cos(rot)))
        back += [path(poly(lid), fill="#2A1606"), path(poly(lid), fill="none", stroke=m.hi, stroke_width="1.4"),
                 circle(p, 3.6, fill="#FFB627"), circle(p, 1.6, fill="#2A1606"), circle((p[0] - 1.2, p[1] - 1.3), 0.9, fill="#FFF4D0")]
    # the missing half: a sunrise; the sun is the other eye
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
    front += gild(A, [(CX, 306), (CX, 698)], 8, m)
    front += beads([(CX, 320), (CX, 684)], 16, m, 2.6)
    front += gild(A, f["eye"], 5.2, m, closed=True)
    front += gild(A, kept_run(f["mouth"], kept), 6, m)
    front += brow_inlay(A, f["brow"], 10, m)
    front += laugh_rays(f["outer"], -1, m)
    crest = [circle((CX, 190), 60, fill="#FF8A1F", opacity="0.5", filter="url(#bloom)")]
    cup = bez((CX - 30, 214), (CX - 20, 238), (CX + 20, 238), (CX + 30, 214), 24)
    crest += gild(A, cup, 6, m)
    for sdd in (1, -1):
        crest += leaf_cut((CX + sdd * 26, 220), -90 + sdd * 62, 40, 15, ramp_of(m))
    crest.append(ember_mark(A, (CX, 178), 96))
    sparks = glints([(CX - 228, 300, 13, 0.9), (CX - 150, 300, 7, 0.8), (CX + 8, 124, 10, 0.95), (CX - 300, 470, 8, 0.7),
                     (CX + 286, 360, 7, 0.6), (sun[0] - 20, sun[1] - 24, 10, 0.9)])
    body = [group(rays, filter="url(#lift)"), holes, face, group(front)]
    return back + [group(crest)], body + sparks


# --- Platinum: what mastery costs (angular, celadon, black shards) -----------------------------------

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


def ink_curl(pts, w, curl=10.0, side=1):
    """A calligraphic stroke ending in a small spiral (the brush lines on the mask)."""
    end = pts[-1]
    h = math.atan2(pts[-1][1] - pts[-2][1], pts[-1][0] - pts[-2][0])
    c = (end[0] + math.cos(h + side * math.pi / 2) * curl, end[1] + math.sin(h + side * math.pi / 2) * curl)
    sp = []
    for i in range(30):
        t = i / 29
        a = h - side * math.pi / 2 + side * t * 1.7 * math.pi
        r = curl * (1 - 0.75 * t)
        sp.append((c[0] + r * math.cos(a), c[1] + r * math.sin(a)))
    full = pts + sp[1:]
    p, _ = spine_shape(full, lambda t: w * math.sin(math.pi * min(1.0, 0.05 + 0.95 * t)) ** 0.5 * (1 - 0.6 * t) + 0.4,
                       Metal("#3A5A55", "#1E3632", "#0C1715"), n=60, outline=False, ridge=False)
    return p


def platinum_tier(A):
    sd = 1
    right = [(CX, 296), (CX + 56, 270), (CX + 128, 240), (CX + 164, 300), (CX + 178, 400), (CX + 170, 500),
             (CX + 150, 600), (CX + 112, 680), (CX + 56, 728), (CX, 742)]
    out = block_outline(right, 3)
    g = mood_geo("cry", top=262, chin=742, k=0.94, dy=4, ew=52, mw=70, mup=38, mlo=-8, mcd=22, my=652)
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
    base_form(s, CX, 262, 742, 178, depth=126, edge=22)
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
    base_form(s2, CX, 262, 742, 178, depth=126, edge=22)
    f2 = features("cry", -1, g)
    s2.blob((CX - 84, f2["eye_c"][1] + 4), 70, 50, -14)
    s2.ridge(f2["brow"], r=14, a=lambda t: 10 * math.sin(math.pi * t) ** 0.6 + 3)
    s2.blob((CX - 100, g["ey"] + 110), 56, 50, 14)
    nose(s2, g["ey"] - 40, g["tip"])
    s2.z += s2.noise(10, 81) * 1.2
    obsidian = Material("#010102", "#0B0D10", "#262B33", spec=1.6, spec_p=500, sheen=0.2, sheen_p=22, wrap=0.08, ambient=0.05,
                        rim="#7FE8D8", rim_k=0.55, rim_p=2.2, bounce="#2FA894", bounce_k=0.08, ao_r=8, ao_k=0.05)
    A.defs.append(s2.image(obsidian, id="plshell"))

    C0 = (CX, 500)
    back = aura(A, C0, 500, "#2FA894", 0.3)
    back += dust(C0, 300, 500, 120, "#BFFFF0", 21)
    fins = []
    for sdd in (1, -1):
        for k, (a_out, L, w) in enumerate(((-34, 250, 52), (-18, 218, 44), (-3, 182, 36), (12, 144, 28))):
            ang = a_out if sdd > 0 else 180 - a_out
            root = (C0[0] + 286 * math.cos(math.radians(ang)), C0[1] + 286 * math.sin(math.radians(ang)))
            fins.append(fin(A, root, ang, L, w, PLAT, sdd, curl=0.42 - k * 0.06, jewel=(k == 0)))
    back += [group([x for fl in reversed(fins) for x in fl], filter="url(#lift)")]
    back += ring(C0, 304, PLAT, widths=(6, 12, 5), beads_n=72)
    crest = []
    p, _ = spine_shape([(CX, 252), (CX, 120)], feather(40, "spear"), PLAT, n=30, band=0.2)
    crest += [circle((CX, 200), 48, fill="#5FE0C8", opacity="0.4", filter="url(#bloom)")] + p
    crest += gild(A, [(CX + 15 * math.cos(math.radians(a)), 236 + 5 * math.sin(math.radians(a))) for a in range(0, 361, 10)], 3.4, GOLDM, closed=True)
    crest += setting(A, (CX, 200), 11, GOLDM, "#D2FFF6", "#3DA595", prongs=4)
    # the missing half: black stone breaking away into shards and dust, held by gold
    SP = Polygon(shards_poly)
    g4 = rng(9)
    seeds = []
    minx, miny, maxx, maxy = SP.bounds
    while len(seeds) < 13:
        q = (g4.uniform(minx, maxx), g4.uniform(miny, maxy))
        if SP.contains(Point(q)) and all(math.dist(q, s_) > 38 + 0.25 * abs(q[0] - CX) for s_ in seeds):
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
        pts = [(x + g4.uniform(-1.8, 1.8), y + g4.uniform(-1.8, 1.8)) for x, y in pts]
        c = (pc.centroid.x, pc.centroid.y)
        vx, vy = c[0] - origin[0], c[1] - origin[1]
        Lv = math.hypot(vx, vy) or 1
        dist_seam = abs(c[0] - x_at(seam, c[1]))
        k = 4 + dist_seam * 0.2
        dx, dy = vx / Lv * k, vy / Lv * k - 3
        rot = g4.uniform(-6, 6) * dist_seam / 110
        tr = f"translate({dx:.1f},{dy:.1f}) rotate({rot:.1f} {c[0]:.1f} {c[1]:.1f})"
        shards.append(group([group(['<use href="#plshell"/>'], clip_path=clip(A, pts))] + gild(A, pts + [pts[0]], 2.1, GOLDM), transform=tr))
        if pc.contains(Point(em)):
            gem_shift = (dx, dy)
    # dust and flakes where the far edge has crumbled away
    larc = half_arc(out, -1)
    for _ in range(150):
        p = larc[g4.randrange(len(larc))]
        d = g4.uniform(4, 70) ** 1.1
        q = (p[0] - d * g4.uniform(0.6, 1.1), p[1] - d * g4.uniform(-0.35, 0.5))
        rr = max(0.5, g4.uniform(0.6, 3.6) * (1 - d / 120))
        if g4.random() < 0.18:
            flecks.append(circle(q, rr * 0.8, fill=GOLDM.hi, opacity=f"{g4.uniform(0.5, 1):.2f}"))
        else:
            tri = [(q[0] + rr * math.cos(math.radians(a + g4.uniform(-30, 30))), q[1] + rr * math.sin(math.radians(a + g4.uniform(-30, 30)))) for a in (0, 120, 240)]
            flecks.append(path(poly(tri), fill="#2A3138" if g4.random() < 0.6 else "#5D6A74", opacity=f"{g4.uniform(0.5, 1):.2f}"))
    eg = (em[0] + gem_shift[0], em[1] + gem_shift[1])
    eye_gem = [circle(eg, 42, fill="#4FE0C8", opacity="0.55", filter="url(#bloom)")] + setting(A, eg, 14, GOLDM, "#D2FFF6", "#3DA595", prongs=6, rot=30)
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
    # brush lines in the Jhin manner: a curl from the notch over the brow, a curl at the mouth's corner
    brush = bez((CX + 10, 300), (CX + 40, 318), (CX + 70, 334), (CX + 104, 336), 20)
    front += ink_curl(brush, 6, curl=12, side=1)
    mc = kept_run(f["mouth"], kept)
    corner = max(mc, key=lambda p: p[0])
    brush2 = bez((corner[0] + 6, corner[1] - 4), (corner[0] + 18, corner[1] + 4), (corner[0] + 24, corner[1] + 18), (corner[0] + 22, corner[1] + 30), 16)
    front += ink_curl(brush2, 4.6, curl=9, side=-1)
    sparks = glints([(CX + 140, 300, 11, 0.9), (CX, 112, 12, 0.95), (CX - 360, 300, 8, 0.7), (CX + 372, 330, 8, 0.7), (eg[0] - 26, eg[1] - 30, 9, 0.9)])
    body = [group(shards, filter="url(#lift)"), group(flecks), group(eye_gem), holes, face, group(front), group(crest)]
    return back, body + sparks


# --- Emerald: growth (a leaf of jade) -------------------------------------------------------------------

LEAF = ["#04140C", "#0A2E1C", "#11502F", "#1F7A48", "#36A365", "#6CCB8E", "#B4EDC8", "#ECFFF3"]


def vein_leaf(A, base, ang, L, w, pal, veins=True, bend=0.1):
    """A big leaf cut like the Ember, with a gold midrib and fine gold veins."""
    out = leaf_cut(base, ang, L, w, pal, bend=bend)
    if veins:
        a = math.radians(ang)
        ux, uy = math.cos(a), math.sin(a)
        nx, ny = -uy, ux
        mid = [(base[0] + ux * L * t + nx * w * bend * t * t, base[1] + uy * L * t + ny * w * bend * t * t) for t in [i / 20 for i in range(21)]]
        out += gild(A, mid[:-2], max(1.6, w * 0.05), GOLDM)
        for t in (0.3, 0.48, 0.66):
            p = mid[int(t * 20)]
            for sgn in (1, -1):
                q = (p[0] + ux * L * 0.12 + nx * sgn * w * 0.28, p[1] + uy * L * 0.12 + ny * sgn * w * 0.28)
                out.append(path(poly([p, q], close=False), fill="none", stroke=GOLDM.mid, stroke_width="1.1", opacity="0.85"))
    return out


def emerald_tier(A):
    sd = -1
    right = [(CX, 222), (CX + 30, 248), (CX + 92, 300), (CX + 146, 376), (CX + 172, 464), (CX + 166, 556), (CX + 136, 640),
             (CX + 88, 712), (CX + 38, 760), (CX, 790)]
    out = pointed_outline(right)
    g = mood_geo("laugh", top=222, chin=790, k=0.9, ex=78, ey=444, ew=50, up=46, lo=-12, idy=8, ody=0, tip=524,
                 my=600, mw=80, mup=-4, mlo=64, mcd=-24)
    f = features("laugh", sd, g)
    seam = [(CX, 180), (CX, 830)]
    kept, other = split_face(out, seam)
    larc, rarc = half_arc(out, -1), half_arc(out, 1)
    s = Sculpt(out, S=2.5)
    s.cut(half_plane(seam, 1))
    base_form(s, CX, 222, 790, 172, depth=126, edge=22)
    sculpt_half(s, "laugh", sd, g, f)
    carve_details(s, g, f)
    for y0 in range(300, 770, 50):
        v = bez((CX - 2, y0), (CX - 46, y0 - 16), (CX - 104, y0 - 42), (x_at(larc, y0 - 70) + 16, y0 - 72), 24)
        s.ridge(v, r=3.0, a=-2.4)
    s.paint(np.clip(s.noise(14, 61) * 0.5 + 0.5, 0, 1) ** 2.5, "#D6FFE6", 0.16)
    s.paint(s.speckle(160, 0.4, 1.2, 62), "#0A3A22", 0.5)
    mat = Material("#020A05", "#136A40", "#86DDA8", spec=0.9, spec_p=220, sheen=0.1, sheen_p=10, wrap=0.4, ambient=0.12,
                   rim="#8CFFC0", rim_k=0.4, rim_p=2.4, bounce="#2FD08A", bounce_k=0.08, ao_r=9, ao_k=0.07,
                   pool="#0B4A2E", pool_k=0.5, pool_lo=0.6, pool_hi=3.6, sss="#3FE09A", sss_k=0.24)
    face = s.image(mat)

    C0 = (CX, 506)
    back = aura(A, C0, 500, "#1FA060", 0.32)
    back += dust(C0, 300, 500, 120, "#B8FFD8", 33)
    # a braided vine ring with small leaves
    for ph in (0, math.pi):
        strand = [(C0[0] + (304 + 6 * math.sin(14 * th + ph)) * math.cos(th), C0[1] + (304 + 6 * math.sin(14 * th + ph)) * math.sin(th))
                  for th in [i * 2 * math.pi / 720 for i in range(721)]]
        back += gild(A, strand, 4.2, GOLDM)
    for k in range(28):
        th = k * 2 * math.pi / 28 + 0.05
        p = (C0[0] + 304 * math.cos(th), C0[1] + 304 * math.sin(th))
        back += leaf_cut(p, math.degrees(th) + (60 if k % 2 else -60) + 90, 30, 12, LEAF)
    wings = []
    for sdd in (1, -1):
        for k, (y0, ang, L, w) in enumerate(((420, -42, 300, 104), (470, -14, 262, 88), (520, 14, 206, 68), (600, 40, 150, 50))):
            a_ = ang if sdd > 0 else 180 - ang
            wings += vein_leaf(A, (CX + sdd * 104, y0), a_, L, w, LEAF, bend=0.12 * sdd)
    back += [group(wings, filter="url(#lift)")]
    # the missing half: leaves growing out of the midrib; a bud for an eye
    em = centroid(mir(f["eye"]))
    g6 = rng(66)
    grow = []
    LEAF2 = ["#03100A", "#082618", "#0E4228", "#18663E", "#2C8C58", "#5AB880", "#A6E2BE", "#E4FFF0"]
    for k, y0 in enumerate(range(258, 790, 40)):
        xo = x_at(rarc, max(232, y0 - 52))
        L = max(30, (xo - CX) * g6.uniform(1.05, 1.25))
        ang = -42 + k * 2.2 + g6.uniform(-6, 6)
        grow += leaf_cut((CX + 3, y0), ang, L, max(14, L * g6.uniform(0.36, 0.46)), LEAF if k % 2 else LEAF2, bend=0.12)
        if k % 3 == 1:
            grow += leaf_cut((CX + L * 0.35, y0 - 10), ang - 24, L * 0.55, L * 0.22, LEAF2, bend=-0.1)
    grow = [group(grow, clip_path=clip(A, Polygon(other).buffer(10).exterior.coords[:-1]))]
    for (y, r0) in ((330, 13), (520, 15), (680, 11)):
        xo = x_at(rarc, y)
        sp = spiral((xo + r0 * 0.9, y - 4), r0, 2.5, 1.3, 200, 1, 50)
        grow += gild(A, [(xo - 10, y + 6)] + sp, 2.2, GOLDM)
    bud = [circle(em, 40, fill="#2FD08A", opacity="0.5", filter="url(#bloom)")]
    for k in range(5):
        a_ = -90 + k * 72
        bud += leaf_cut((em[0] + 8 * math.cos(math.radians(a_)), em[1] + 8 * math.sin(math.radians(a_))), a_, 30, 15, ramp_of(GOLDM))
    bud += gem(em, 14, "#A6F8CB", "#118657")
    holes = []
    holes += ember_hole(A, f["eye"], "#FFB03A", 0.9)
    holes += ember_hole(A, f["mouth"], "#FF9A2E", 0.85)
    holes = group(holes, clip_path=clip(A, kept))
    front = []
    front += arc_frame(larc, GOLDM, widths=(3.5, 7, 3), inward=1)
    front += gild(A, [(CX, 226), (CX, 786)], 7, GOLDM)
    front += beads([(CX, 250), (CX, 770)], 13, GOLDM, 2.8)
    front += gild(A, f["eye"], 4.8, GOLDM, closed=True)
    front += gild(A, kept_run(f["mouth"], kept), 5.5, GOLDM)
    front += brow_inlay(A, f["brow"], 8, GOLDM)
    front += laugh_rays(f["outer"], -1, GOLDM, 0.9)
    tipgem = [circle((CX, 236), 20, fill="#2FD08A", opacity="0.5", filter="url(#haze)")] + gem((CX, 240), 8, "#A6F8CB", "#118657")
    sparks = glints([(CX - 140, 330, 11, 0.9), (CX + 6, 216, 9, 0.9), (CX - 360, 330, 8, 0.7), (CX + 380, 380, 7, 0.6), (em[0] - 18, em[1] - 22, 9, 0.9)])
    body = [group(grow, filter="url(#lift)"), group(bud), holes, face, group(front), group(tipgem)]
    return back, body + sparks


# --- Diamond: pressure (one eye) --------------------------------------------------------------------

ICEM = Metal("#F3F8FF", "#A9BEDC", "#4A5F80")
ICE = ["#081631", "#122A57", "#1F4486", "#3A66B4", "#6A95DC", "#A6C4F2", "#DDEBFF", "#FFFFFF"]
FIRE = ["#FFD6F0", "#FFF2C2", "#C8FFF0", "#D8D2FF"]


def kite(root, ang, L, w, mid=0.42):
    a = math.radians(ang)
    ux, uy, nx, ny = math.cos(a), math.sin(a), -math.sin(a), math.cos(a)
    m = (root[0] + ux * L * mid, root[1] + uy * L * mid)
    return [root, (m[0] + nx * w / 2, m[1] + ny * w / 2), (root[0] + ux * L, root[1] + uy * L), (m[0] - nx * w / 2, m[1] - ny * w / 2)]


def diamond_tier(A):
    sd = 1
    right = [(CX, 222), (CX + 50, 250), (CX + 128, 302), (CX + 168, 384), (CX + 174, 474), (CX + 156, 574), (CX + 118, 664),
             (CX + 62, 730), (CX, 776)]
    out = pointed_outline(right)
    g = mood_geo("cry", eye="sealed", mouth="closed", top=222, chin=776, k=0.92, ex=80, ey=470, ew=52, mw=46, my=660, tip=552)
    f = features("cry", sd, g)
    seam = [(CX, 180), (CX, 820)]
    cpoly, kept = split_face(out, seam)
    s = Sculpt(out, S=2.5)
    s.cut(half_plane(seam, -1))
    base_form(s, CX, 222, 776, 174, depth=126, edge=22)
    sculpt_half(s, "cry", sd, g, f)
    carve_details(s, g, f)
    s.paint(s.speckle(300, 0.2, 0.6, 71), "#FFFFFF", 0.35)
    mat = Material("#0E1A33", "#C2D2EA", "#FFFFFF", spec=1.1, spec_p=360, sheen=0.1, sheen_p=12, wrap=0.28, ambient=0.12,
                   rim="#9CC2FF", rim_k=0.55, rim_p=2.3, bounce="#5B8DE6", bounce_k=0.12, ao_r=9, ao_k=0.08,
                   pool="#4F7FD8", pool_k=0.55, pool_lo=0.5, pool_hi=3.2)
    face = s.image(mat)

    C0 = (CX, 500)
    back = aura(A, C0, 500, "#3A66B4", 0.34)
    back += dust(C0, 300, 500, 140, "#DDEBFF", 44)
    shards = []
    for sdd in (1, -1):
        for k, (ang, L, w) in enumerate(((-70, 330, 58), (-46, 360, 64), (-22, 330, 58), (2, 280, 50), (26, 220, 40), (50, 160, 32))):
            a_ = ang if sdd > 0 else 180 - ang
            root = (CX + sdd * 90, 470 + k * 10)
            shards += crystal(kite(root, a_, L, w), None, ICE, core=0.5, A=A, line="#E6F0FF", lift=0.12)
    back += [group(shards, filter="url(#lift)")]
    back += gild(A, circle_pts(C0, 290), 2.4, ICEM, closed=True)
    # the missing half: cut crystal, its facets running out from the diamond eye
    D = (CX, 344)
    from scipy.spatial import Delaunay
    CP = Polygon(cpoly)
    pts = [D]
    g7 = rng(7)
    for ring_i, rr in enumerate((46, 96, 152, 214, 282, 360, 440)):
        n = 6 + ring_i * 4
        for k in range(n):
            th = 2 * math.pi * (k + 0.5 * (ring_i % 2)) / n + g7.uniform(-0.08, 0.08)
            pts.append((D[0] + rr * math.cos(th), D[1] + rr * math.sin(th) * 1.15))
    pts += resample(cpoly + [cpoly[0]], 40)
    tri = Delaunay(np.array(pts))
    cut_ = []
    for simp in tri.simplices:
        T = Polygon([pts[i] for i in simp]).intersection(CP)
        if T.is_empty or T.geom_type != "Polygon" or T.area < 3:
            continue
        c = (T.centroid.x, T.centroid.y)
        ang = math.degrees(math.atan2(c[1] - D[1], c[0] - D[0]))
        t = tone(ang + g7.uniform(-70, 70), 0.0, 1.0) * 0.9 + 0.05
        col = mix_pal(ICE, t)
        if g7.random() < 0.06 and T.area < 900:
            col = mix_pal([col, FIRE[g7.randrange(len(FIRE))]], 0.55)
        cut_.append(path(poly(list(T.exterior.coords)[:-1]), fill=col, stroke="#F3F8FF", stroke_width="0.8", stroke_opacity="0.55"))
    cut_.append(path(poly(cpoly), fill="none", stroke="#0A1530", stroke_width="1.6"))
    spires = []
    larc = half_arc(out, -1)
    for k, (y, ang, L, w) in enumerate(((262, -112, 150, 34), (300, -138, 120, 28), (352, -160, 86, 22))):
        root = (x_at(larc, y) + 10, y)
        spires += crystal(kite(root, ang, L, w, 0.35), None, ICE, core=0.6, A=A, line="#FFFFFF")
    eye = [circle(D, 56, fill="#9CC2FF", opacity="0.55", filter="url(#bloom)")]
    eye += gild(A, circle_pts(D, 30, 60), 5, ICEM, closed=True)
    eye += gem(D, 24, "#F3F8FF", "#5B8DE6", facets=12)
    for k in range(8):
        a_ = math.radians(22.5 + k * 45)
        q = (D[0] + 26 * math.cos(a_), D[1] + 26 * math.sin(a_))
        eye += [circle((q[0] + 0.6, q[1] + 0.9), 3.2, fill=ICEM.ink), circle(q, 2.7, fill=ICEM.light), circle((q[0] - 0.7, q[1] - 0.8), 1.0, fill="#FFFFFF")]
    eye += [circle(D, 6, fill="#FFB627", opacity="0.9", filter="url(#haze)"), circle(D, 2.4, fill="#FFF4D0")]
    tears = []
    o = f["lash"][-1]
    for k, (dx, dy, r_) in enumerate(((2, 42, 12), (12, 112, 9), (4, 184, 7))):
        c = (o[0] + dx, o[1] + dy)
        tears += [circle(c, r_ * 2.4, fill="#9CC2FF", opacity="0.45", filter="url(#haze)")]
        tears += crystal(drop(c, r_, r_ * 2.4, 6), (c[0] - 1.5, c[1] - 2), ICE, core=0.9, A=A, line="#FFFFFF")
    front = []
    rarc = half_arc(out, 1)
    front += arc_frame(rarc, ICEM, widths=(3.5, 7, 3), inward=-1)
    front += gild(A, [(CX, 226), (CX, 772)], 5, ICEM)
    front += brow_inlay(A, f["brow"], 6, ICEM)
    front += [group([path(poly(f["lash"], close=False), fill="none", stroke="#7FB0FF", stroke_width="6", opacity="0.85")], filter="url(#glow)"),
              path(poly(f["lash"], close=False), fill="none", stroke="#FFFFFF", stroke_width="2")]
    sparks = glints([(CX + 140, 300, 11, 0.9), (D[0] - 12, D[1] - 16, 12, 1.0), (CX - 380, 300, 8, 0.7), (CX + 390, 340, 8, 0.7),
                     (CX - 150, 230, 9, 0.9), (CX - 90, 520, 7, 0.8)])
    body = [group(cut_ + spires, filter="url(#lift)"), face, group(front), group(tears), group(eye)]
    return back, body + sparks


# --- Master: the first whole face (gothic) ----------------------------------------------------------

GLASS = ["#170A2E", "#2A1260", "#45208E", "#6A36C0", "#9563E6", "#C6A4FF", "#F0E4FF"]
AMETHYST = ("#F5EAFF", "#9C62E8")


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


def spire(A, base, h, w, m, gem_c=AMETHYST, seed=1):
    """A gothic pinnacle: a tall spear with crockets up its edges, a finial and a set stone."""
    g = rng(seed)
    out = []
    sp = [(base[0], base[1]), (base[0], base[1] - h)]
    p, (lft, rgt, spn) = spine_shape(sp, feather(w, "spear"), m, n=36, band=0.22)
    out += p
    for i in range(6, len(spn) - 6, 4):
        for side, edge in ((1, rgt), (-1, lft)):
            q = edge[i]
            out += leaf_cut(q, -90 + side * 52 + g.uniform(-6, 6), 11 + (len(spn) - i) * 0.12, 5, ramp_of(m))
    tip = spn[-1]
    for a_ in (-150, -30, -90):
        out += leaf_cut((tip[0], tip[1] + 6), a_, 14, 6, ramp_of(m))
    gp = spn[int(len(spn) * 0.34)]
    out += [circle(gp, 10, fill=gem_c[1], opacity="0.5", filter="url(#haze)")]
    out += crystal([(gp[0], gp[1] - w * 0.36), (gp[0] + w * 0.2, gp[1]), (gp[0], gp[1] + w * 0.36), (gp[0] - w * 0.2, gp[1])],
                   (gp[0] - 1, gp[1] - 2), list(gem_ramp(*gem_c)), core=0.8, A=A, line="#FFFFFF")
    return out


def gem_ramp(light, deep):
    gc = gem_colors_k(light, deep)
    return [gc["ink"], gc["abyss"], gc["deep"], gc["mid"], gc["light"], gc["spark"], "#FFFFFF"]


def gem_colors_k(light, deep):
    from metal import gem_colors
    return gem_colors(light, deep)


def pendant(A, top, length, m, gem_c, sway=0.0):
    out = []
    y, x = top[1], top[0]
    k = 0
    while y < top[1] + length:
        if k in (6, 14):
            out += crystal([(x, y - 2), (x + 6, y + 10), (x, y + 22), (x - 6, y + 10)], (x - 1, y + 7), list(gem_ramp(*gem_c)), core=0.8, A=A, line="#FFFFFF")
            y += 26
        else:
            out += [circle((x + 0.5, y + 0.8), 3.3, fill=m.ink), circle((x, y), 2.9, fill=m.mid), circle((x - 0.8, y - 0.9), 1.2, fill=m.spark)]
            y += 7.5
        x += sway
        k += 1
    out += crystal([(x, y - 2), (x + 5, y + 14), (x, y + 44), (x - 5, y + 14)], (x - 1, y + 10), list(gem_ramp(*gem_c)), core=0.8, A=A, line="#FFFFFF")
    return out


def gothic_arch(base_l, base_r, apex):
    l = bez(base_l, (base_l[0], base_l[1] - (base_l[1] - apex[1]) * 0.7), (apex[0] + (base_l[0] - apex[0]) * 0.25, apex[1] + 12), apex, 18)
    r = bez(apex, (apex[0] + (base_r[0] - apex[0]) * 0.25, apex[1] + 12), (base_r[0], base_r[1] - (base_r[1] - apex[1]) * 0.7), base_r, 18)
    return l + r[1:]


def master_tier(A):
    m = GOLDM
    right = [(CX, 272), (CX + 78, 274), (CX + 146, 306), (CX + 174, 384), (CX + 176, 478), (CX + 160, 580), (CX + 122, 672),
             (CX + 66, 740), (CX, 782)]
    out = pointed_outline(right)
    g = mood_geo("serene", mouth="closed", top=272, chin=782, k=0.93, ex=80, ey=460, ew=48, up=24, lo=16, tip=558, my=654, mw=44)
    fR, fL = features("serene", 1, g), features("serene", -1, g)
    s = Sculpt(out, S=2.5)
    base_form(s, CX, 272, 782, 176, depth=128, edge=22)
    sculpt_half(s, "serene", 1, g, fR, center=True)
    sculpt_half(s, "serene", -1, g, fL, center=False)
    carve_details(s, g, fR)
    s.mult = 1 - 0.12 * s.crackle(30, 0.6, 91)
    s.paint(s.crackle(15, 0.45, 92), "#C9A04A", 0.32)
    mat = Material("#1E1428", "#BEB2CC", "#FFFFFF", spec=0.95, spec_p=280, sheen=0.08, sheen_p=10, wrap=0.22, ambient=0.1,
                   rim="#C9A6FF", rim_k=0.5, rim_p=2.3, bounce="#9C62E8", bounce_k=0.12, ao_r=9, ao_k=0.09,
                   pool="#7E58B8", pool_k=0.5, pool_lo=0.6, pool_hi=3.4)
    face = s.image(mat, relief=1.35)

    C0 = (CX, 468)
    back = aura(A, C0, 520, "#7A3FD0", 0.34)
    back += dust(C0, 330, 520, 140, "#E6D6FF", 55)
    back += rose_window(A, C0, 300)
    spires = []
    for dx, h, w in ((-150, 120, 28), (150, 120, 28), (-84, 196, 36), (84, 196, 36), (0, 268, 48)):
        x = CX + dx
        ytop = min(p[1] for p in out if abs(p[0] - x) < 6)
        spires += spire(A, (x, ytop + 30), h + 30, w, m, seed=int(dx) + 200)
    holes = []
    for f_ in (fR, fL):
        holes += ember_hole(A, f_["eye"], "#FFB03A", 0.85)
    front = []
    rim, _ = frame(out, m, widths=(4, 8, 3), step=3)
    front += rim
    for f_, sdd in ((fR, 1), (fL, -1)):
        front += gild(A, f_["eye"], 4.4, m, closed=True)
        I, O = f_["inner"], f_["outer"]
        ec = f_["eye_c"]
        X = lambda dx: CX + sdd * dx
        # an ogee from the brow jewel over the eye and down the cheek to the chin
        ogee = spline([(X(16), 356), (X(50), 372), (ec[0], ec[1] - 76), (O[0] + sdd * 16, ec[1] - 22), (O[0] + sdd * 8, ec[1] + 64),
                       (X(104), 646), (X(42), 734), (X(3), 772)], False, 10)
        front += gild(A, ogee, 3.2, m)
        # a pointed frame round the eye
        loop = spline([(X(26), ec[1] + 6), (ec[0] - sdd * 20, ec[1] - 40), (ec[0] + sdd * 4, ec[1] - 52), (O[0] + sdd * 4, O[1] - 2),
                       (ec[0] + sdd * 10, ec[1] + 30), (X(40), ec[1] + 26), (X(26), ec[1] + 6)], False, 8)
        front += gild(A, loop, 2.2, m)
        apex = (ec[0] + sdd * 2, ec[1] - 52)
        for dxy in ((0, -14), (-7, -6), (7, -6)):
            front += gild(A, circle_pts((apex[0] + dxy[0], apex[1] + dxy[1]), 4.2, 18), 1.3, m, closed=True)
        for t in (0.42, 0.62, 0.8):
            q = ogee[int(t * (len(ogee) - 1))]
            front += [circle(q, 6, fill="#9C62E8", opacity="0.5", filter="url(#haze)")] + gem(q, 4.2, *AMETHYST)
        front += gild(A, bez((I[0] + sdd * 2, I[1] + 22), (I[0] + sdd * 4, I[1] + 90), (X(40), 600), (X(46), 646), 24), 1.8, m)
        front += pendant(A, (X(172), 432), 300, m, AMETHYST, sway=sdd * 0.25)
    fore = (CX, 336)
    front += [circle(fore, 30, fill="#9C62E8", opacity="0.55", filter="url(#bloom)")]
    front += gild(A, [(fore[0], fore[1] - 30), (fore[0] + 15, fore[1]), (fore[0], fore[1] + 30), (fore[0] - 15, fore[1])], 4, m, closed=True)
    front += crystal([(fore[0], fore[1] - 25), (fore[0] + 11, fore[1]), (fore[0], fore[1] + 25), (fore[0] - 11, fore[1])],
                     (fore[0] - 2, fore[1] - 5), list(gem_ramp(*AMETHYST)), core=0.9, A=A, line="#FFFFFF")
    front += crystal(drop((CX, 764), 6, 16, 6), (CX - 1, 762), list(gem_ramp(*AMETHYST)), core=0.8, A=A, line="#FFFFFF")
    sparks = glints([(CX - 120, 300, 11, 0.9), (CX, 60, 12, 0.95), (fore[0] - 8, fore[1] - 14, 9, 0.95), (CX - 330, 380, 8, 0.7),
                     (CX + 300, 300, 8, 0.7)])
    body = [group(spires, filter="url(#lift)"), group(holes), face, group(front)]
    return back, body + sparks


# --- Grandmaster: the defiant face (horned, kumadori) ---------------------------------------------------

BONE = Material("#20180F", "#B5A384", "#F3EAD8", spec=0.5, spec_p=80, sheen=0.1, sheen_p=8, wrap=0.3, ambient=0.12,
                rim="#FF6A5A", rim_k=0.45, rim_p=2.4, bounce="#B8323A", bounce_k=0.1, ao_r=6, ao_k=0.1)
IRONB = Metal("#8E949C", "#3A3F46", "#121417")


def tapered(spine, w0, w1=0.6):
    """The outline of a shape that tapers along a spine (a horn)."""
    _, (lft, rgt, sp) = spine_shape(spine, lambda t: w0 * (1 - t) ** 0.9 + w1, IRONB, n=len(spine))
    return lft + list(reversed(rgt))


def horn(A, spine, w0, mat, rings=7, seed=1):
    pts = tapered(spine, w0)
    h = Sculpt(pts, S=2.5, pad=8)
    h.pillow(w0 * 0.55, w0 * 0.5, power=0.55)
    sp = resample(spine, rings + 2)[1:-1]
    for i, p in enumerate(sp):
        j = min(len(spine) - 2, int((i + 1) / (rings + 1) * (len(spine) - 1)))
        dx, dy = spine[j + 1][0] - spine[j][0], spine[j + 1][1] - spine[j][1]
        L = math.hypot(dx, dy) or 1
        nx, ny = -dy / L, dx / L
        ww = w0 * (1 - (i + 1) / (rings + 1)) ** 0.9 * 0.6 + 2
        h.ridge([(p[0] - nx * ww, p[1] - ny * ww), (p[0] + nx * ww, p[1] + ny * ww)], r=2.6, a=-2.2)
    h.z += h.noise(3, seed) * 0.4
    return h.image(mat)


def grandmaster_tier(A):
    right = [(CX, 292), (CX + 84, 294), (CX + 150, 324), (CX + 178, 402), (CX + 176, 494), (CX + 158, 594), (CX + 120, 676),
             (CX + 64, 738), (CX, 770)]
    out = pointed_outline(right)
    g = mood_geo("fierce", mouth="closed", top=292, chin=770, k=0.94, ex=82, ey=472, ew=52, up=16, lo=12, idy=12, ody=-16,
                 tip=568, my=666, mw=58)
    fR, fL = features("fierce", 1, g), features("fierce", -1, g)
    s = Sculpt(out, S=2.5)
    base_form(s, CX, 292, 770, 178, depth=130, edge=22)
    sculpt_half(s, "fierce", 1, g, fR, center=True, nose_k=1.9)
    sculpt_half(s, "fierce", -1, g, fL, center=False)
    s.ridge([(CX, 300), (CX, g["ey"] - 46)], r=13, a=lambda t: 7 + 5 * t)
    carve_details(s, g, fR)
    paint = np.zeros_like(s.z)
    for sdd in (1, -1):
        X = lambda dx: CX + sdd * dx
        strokes = [
            (bez((X(20), g["ey"] - 34), (X(50), 404), (X(112), 352), (X(170), 312), 30), 30),
            (bez((X(118), g["ey"] + 4), (X(152), g["ey"] - 24), (X(172), 424), (X(180), 386), 24), 22),
            (bez((X(34), g["ey"] + 28), (X(78), g["ey"] + 46), (X(122), g["ey"] + 40), (X(158), g["ey"] + 12), 24), 12),
            (bez((X(26), g["tip"] + 6), (X(50), g["tip"] + 46), (X(62), g["my"]), (X(82), g["my"] + 34), 24), 14),
            (bez((X(70), g["my"] + 40), (X(84), g["my"] + 60), (X(96), g["my"] + 72), (X(110), g["my"] + 80), 16), 9),
        ]
        for sp, w in strokes:
            shape = tapered(sp, w, 0.8)
            paint = np.maximum(paint, s.fill(shape))
    flame = tapered(bez((CX, g["ey"] - 50), (CX - 6, 400), (CX + 8, 360), (CX, 318), 24), 20, 0.8)
    paint = np.maximum(paint, s.fill(flame))
    from scipy import ndimage
    s.paint(ndimage.gaussian_filter(paint, 0.7 * s.S), "#C40F1E", 0.95)
    mat = Material("#24181A", "#D9CFCB", "#FFFFFF", spec=1.0, spec_p=300, sheen=0.08, sheen_p=10, wrap=0.24, ambient=0.11,
                   rim="#FF7A66", rim_k=0.5, rim_p=2.3, bounce="#B8323A", bounce_k=0.12, ao_r=9, ao_k=0.09,
                   pool="#6A1E24", pool_k=0.3, pool_lo=0.8, pool_hi=4)
    face = s.image(mat, relief=1.3)

    C0 = (CX, 480)
    back = aura(A, C0, 520, "#B8323A", 0.34)
    back += dust(C0, 320, 520, 120, "#FFC9BC", 66)
    E = (CX, 228)
    cor = A.uid("cor")
    A.defs.append(radial(cor, [(0, "#000000", 1), (0.46, "#000000", 1), (0.5, "#FFE2B0", 1), (0.56, "#FF6A2A", 0.85), (0.75, "#B8323A", 0.35), (1, "#B8323A", 0)],
                         cx=E[0], cy=E[1], r=220, units="userSpaceOnUse"))
    back.append(circle(E, 220, fill=f"url(#{cor})"))
    g8 = rng(88)
    for k in range(40):
        a = g8.uniform(0, 2 * math.pi)
        r0, r1 = 104, 104 + g8.uniform(40, 130)
        pts = [(E[0] + (r0 + (r1 - r0) * t) * math.cos(a + 0.15 * math.sin(t * 5 + k)), E[1] + (r0 + (r1 - r0) * t) * math.sin(a + 0.15 * math.sin(t * 5 + k))) for t in [i / 12 for i in range(13)]]
        back.append(path(poly(pts, close=False), fill="none", stroke="#FF8A4A", stroke_width=f"{g8.uniform(0.6, 1.8):.1f}", opacity=f"{g8.uniform(0.2, 0.55):.2f}"))
    back += [circle(E, 102, fill="#040305"), circle(E, 103, fill="none", stroke="#FFD9A0", stroke_width="1.6", opacity="0.8")]
    bead = (E[0] - 72, E[1] - 72)
    back += [circle(bead, 16, fill="#FFE2B0", opacity="0.7", filter="url(#haze)"), sparkle_k(bead, 22), circle(bead, 3.4, fill="#FFFFFF")]
    horns = []
    for sdd in (1, -1):
        X = lambda dx: CX + sdd * dx
        sp = bez((X(140), 360), (X(214), 260), (X(170), 130), (X(60), 92), 40)
        horns.append(horn(A, sp, 44, BONE, rings=8, seed=3 + sdd))
        tipp = sp[-1]
        horns.extend(gild(A, [tipp, (tipp[0] + sdd * 14, tipp[1] + 4)], 3, GOLDM))
        spk = [(X(168), 420), (X(300), 196)]
        p, _ = spine_shape(spk, feather(26, "spike"), IRONB, n=24, band=0.2)
        horns.extend(p)
        for t in (0.12, 0.2, 0.28):
            q = (spk[0][0] + (spk[1][0] - spk[0][0]) * t, spk[0][1] + (spk[1][1] - spk[0][1]) * t)
            horns.extend(gild(A, [(q[0] - 12, q[1] - 7 * sdd * 0 - 6), (q[0] + 12, q[1] + 6)], 3.4, Metal("#7A5040", "#3A2218", "#1A0D08")))
        q = (spk[0][0] + (spk[1][0] - spk[0][0]) * 0.34, spk[0][1] + (spk[1][1] - spk[0][1]) * 0.34)
        horns.extend(gild(A, circle_pts(q, 8, 20), 2.6, GOLDM, closed=True))
    back += [group(horns, filter="url(#lift)")]
    holes = []
    for f_ in (fR, fL):
        holes += ember_hole(A, f_["eye"], "#FF7A2A", 1.0)
    front = []
    rim, _ = frame(out, GOLDM, widths=(4, 8, 3), step=3)
    front += rim
    for f_ in (fR, fL):
        front += gild(A, f_["eye"], 4.6, GOLDM, closed=True)
        front += brow_inlay(A, f_["brow"], 9, Metal("#5A5F68", "#1E2126", "#08090B"))
    front += [group(gild(A, fR["mid"], 3.2, GOLDM))]
    gemp = (CX, 330)
    front += [circle(gemp, 26, fill="#B8323A", opacity="0.6", filter="url(#bloom)")]
    front += crystal([(gemp[0], gemp[1] - 22), (gemp[0] + 12, gemp[1]), (gemp[0], gemp[1] + 22), (gemp[0] - 12, gemp[1])], (gemp[0] - 2, gemp[1] - 4),
                     list(gem_ramp("#FFC9BC", "#B8323A")), core=0.9, A=A, line="#FFFFFF")
    sparks = glints([(CX - 130, 320, 11, 0.9), (CX - 330, 260, 8, 0.7), (CX + 320, 300, 8, 0.7), (gemp[0] - 7, gemp[1] - 12, 8, 0.95)])
    body = [group(holes), face, group(front)]
    return back, body + sparks


def sparkle_k(p, s_):
    from metal import sparkle
    return sparkle(p, s_, "#FFFFFF", 0.95)


# --- Challenger: three faces in one --------------------------------------------------------------------

CYAN = ("#EBFDFF", "#56CBE4")


def face_group(A, mood, sides, shift_xy=(0, 0), scale=1.0, cut_inner=None, glow="#FFB03A", seed=1, kintsugi=False, tear=False):
    right = [(CX, 300), (CX + 84, 302), (CX + 146, 336), (CX + 170, 410), (CX + 168, 500), (CX + 150, 590), (CX + 112, 666),
             (CX + 58, 722), (CX, 744)]
    out = face_outline(right)
    if mood == "serene":
        g = mood_geo("serene", mouth="closed", top=300, chin=744, k=0.9, ex=78, ey=470, ew=46, up=22, lo=15, tip=562, my=660, mw=42)
    elif mood == "laugh":
        g = mood_geo("laugh", top=300, chin=744, k=0.9, ex=78, ey=462, ew=50, up=44, lo=-10, idy=8, ody=2, tip=548, my=614, mw=84, mup=-4, mlo=60, mcd=-24)
    else:
        g = mood_geo("cry", top=300, chin=744, k=0.9, ex=78, ey=470, ew=48, mw=70, mup=36, mlo=-8, mcd=20, my=660, tip=556)
    fs = {sd: features(mood, sd, g) for sd in sides}
    s = Sculpt(out, S=2.5)
    if cut_inner is not None:
        s.cut(half_plane([(CX + cut_inner * 30, 200), (CX + cut_inner * 30, 820)], cut_inner))
    base_form(s, CX, 300, 744, 170, depth=128, edge=22)
    for i, sd in enumerate(sides):
        sculpt_half(s, mood, sd, g, fs[sd], center=(i == 0))
    carve_details(s, g, fs[sides[0]])
    mat = Material("#2A2318", "#D8CDBC", "#FFFFFF", spec=1.0, spec_p=300, sheen=0.08, sheen_p=10, wrap=0.24, ambient=0.11,
                   rim="#8FEFFF", rim_k=0.45, rim_p=2.3, bounce="#FFB03A", bounce_k=0.1, ao_r=9, ao_k=0.08,
                   pool="#C8962E", pool_k=0.4, pool_lo=0.7, pool_hi=3.6)
    veins = []
    if kintsugi:
        KP = Polygon(out).buffer(-16)
        for k, (st, hd) in enumerate((((CX - 150, 380), 20), ((CX + 40, 312), 80), ((CX + 150, 560), 190), ((CX - 60, 730), -80))):
            v = walk(st, hd, 12, 13, 28, seed * 10 + k, KP)
            if len(v) > 3:
                veins.append(v)
                s.groove_line(v, 1.8, 1.8, soft=0.5)
    img = s.image(mat)
    keep = out if cut_inner is None else split_face(out, [(CX + cut_inner * 30, 200), (CX + cut_inner * 30, 820)])[0 if cut_inner > 0 else 1]
    holes = []
    for sd in sides:
        holes += ember_hole(A, fs[sd]["eye"], glow, 0.95)
    if g["mouth"] == "open":
        holes += ember_hole(A, fs[sides[0]]["mouth"], "#FF9A2E", 0.85)
    parts = [group(holes, clip_path=clip(A, keep)), img]
    met = []
    rim, _ = frame(out, GOLDM, widths=(4, 9, 3), step=3)
    met += [group(rim, clip_path=clip(A, Polygon(keep).buffer(1).exterior.coords[:-1]))] if cut_inner is not None else rim
    for sd in sides:
        met += gild(A, fs[sd]["eye"], 4.6, GOLDM, closed=True)
        met += brow_inlay(A, fs[sd]["brow"], 8, GOLDM)
    if g["mouth"] == "open":
        met += [group(gild(A, fs[sides[0]]["mouth"], 5.2, GOLDM, closed=True), clip_path=clip(A, keep))]
    else:
        met += gild(A, fs[sides[0]]["mid"], 3, GOLDM)
    for v in veins:
        met += inlay(v, 3.4, GOLDM, prof=lambda t: 3.0 * (1 - t) ** 0.4 + 0.8)
    if mood == "laugh":
        met += laugh_rays(fs[sides[0]]["outer"], sides[0], GOLDM)
    if tear:
        f_ = fs[sides[0]]
        ec = f_["eye_c"]
        trail = bez((ec[0] + 22, ec[1] + 16), (ec[0] + 30, ec[1] + 50), (ec[0] + 22, ec[1] + 86), (ec[0] + 28, ec[1] + 116), 24)
        met += inlay(trail, 6, GOLDM, prof=lambda t: 1.4 + 4 * t)
        tp = (trail[-1][0] + 1, trail[-1][1] + 20)
        met += [circle(tp, 20, fill="#56CBE4", opacity="0.55", filter="url(#bloom)")]
        met += crystal(drop(tp, 10, 24, 6), (tp[0] - 2, tp[1] - 3), list(gem_ramp(*CYAN)), core=0.9, A=A, line="#FFFFFF")
    tr = f"translate({shift_xy[0]},{shift_xy[1]}) translate({CX} 500) scale({scale}) translate({-CX} -500)"
    return group(parts + met, transform=tr, filter="url(#drop)")


def challenger_tier(A):
    m = GOLDM
    C0 = (CX, 500)
    back = aura(A, C0, 520, "#2AA6C8", 0.3) + aura(A, C0, 360, "#FFC35A", 0.22)
    back += dust(C0, 300, 520, 160, "#E9FBFF", 77)
    rays = []
    for k in range(120):
        a = math.radians(k * 3)
        L = 470 if k % 2 == 0 else 400
        if k % 10 == 0:
            L = 500
        rays.append(path(poly([(C0[0] + 200 * math.cos(a), C0[1] + 200 * math.sin(a)), (C0[0] + L * math.cos(a), C0[1] + L * math.sin(a))], close=False),
                         stroke=m.hi, stroke_width="1.6" if k % 10 == 0 else "0.8", opacity="0.45" if k % 10 == 0 else "0.25"))
    back += rays
    back += gild(A, circle_pts(C0, 338), 3.2, m, closed=True)
    back += gild(A, circle_pts(C0, 326), 1.8, m, closed=True)
    for k in range(24):
        a = math.radians(-90 + k * 15)
        p = (C0[0] + 332 * math.cos(a), C0[1] + 332 * math.sin(a))
        back += [circle(p, 4.6, fill=CYAN[1], opacity="0.9"), circle((p[0] - 1.2, p[1] - 1.4), 1.6, fill="#FFFFFF")]
    crown = []
    for k, (da, L, w) in enumerate(((0, 300, 40), (-13, 250, 32), (13, 250, 32), (-26, 205, 28), (26, 205, 28), (-39, 165, 24), (39, 165, 24),
                                    (-52, 128, 20), (52, 128, 20))):
        a = math.radians(-90 + da)
        root = (C0[0] + 150 * math.cos(a), C0[1] + 150 * math.sin(a))
        tip = (C0[0] + (150 + L) * math.cos(a), C0[1] + (150 + L) * math.sin(a))
        p, (lft, rgt, sp) = spine_shape([root, tip], feather(w, "spike"), m, n=30, band=0.25)
        crown += p
        gp = sp[int(len(sp) * (0.42 if k else 0.38))]
        crown += [circle(gp, 12, fill=CYAN[1], opacity="0.5", filter="url(#haze)")] + gem(gp, 6 + (2 if k == 0 else 0), *CYAN)
    back += [group(crown, filter="url(#lift)")]
    wings = []
    for sdd in (1, -1):
        for k, (ang, L, w) in enumerate(((-28, 300, 46), (-10, 280, 42), (8, 250, 38), (26, 214, 32), (44, 170, 26))):
            a_ = ang if sdd > 0 else 180 - ang
            root = (CX + sdd * 230, 470 + k * 16)
            wings += fin(A, root, a_, L, w, m, sdd, curl=0.35 - k * 0.04, enamel="#1F7A92", jewel=(k == 0))
    back += [group(wings, filter="url(#lift)")]
    left = face_group(A, "laugh", (-1, 1), shift_xy=(-150, 24), scale=0.9, glow="#FFB627", seed=2)
    rightf = face_group(A, "cry", (1, -1), shift_xy=(150, 24), scale=0.9, glow="#FFB03A", seed=3, tear=True)
    center = face_group(A, "serene", (1, -1), glow="#FFE9A8", seed=4, kintsugi=True)
    top = [circle((CX, 262), 70, fill="#FF9A2E", opacity="0.45", filter="url(#bloom)"), ember_mark(A, (CX, 256), 104)]
    sparks = glints([(CX - 140, 330, 12, 0.95), (CX, 26, 14, 1.0), (CX - 300, 200, 10, 0.8), (CX + 300, 200, 10, 0.8), (CX - 400, 470, 8, 0.7),
                     (CX + 400, 470, 8, 0.7)])
    body = [left, rightf, center, group(top)]
    return back, body + sparks


def mix_pal(pal, t):
    from metal import mix
    t = max(0.0, min(0.999, t)) * (len(pal) - 1)
    i = int(t)
    return mix(pal[i], pal[min(i + 1, len(pal) - 1)], t - i)


TIERS = {"Iron": iron_tier, "Bronze": bronze_tier, "Silver": silver_tier, "Gold": gold_tier, "Platinum": platinum_tier,
         "Emerald": emerald_tier, "Diamond": diamond_tier, "Master": master_tier, "Grandmaster": grandmaster_tier,
         "Challenger": challenger_tier}


def build(tier):
    A = Art()
    back, body = TIERS[tier](A)
    layers = [group(back, filter="url(#drop)"), group(body, filter="url(#drop)")]
    return svg(SIZE, A.defs, layers)


if __name__ == "__main__":
    out_dir = sys.argv[1] if len(sys.argv) > 1 else "/tmp/masks"
    os.makedirs(out_dir, exist_ok=True)
    for t in (sys.argv[2:] or list(TIERS)):
        with open(os.path.join(out_dir, f"{t.lower()}.svg"), "w") as f_:
            f_.write(build(t))
    print("ok")
