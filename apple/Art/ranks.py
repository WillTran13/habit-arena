"""The ten rank emblems, Iron to Challenger, in League's design language: a metal crest in
the tier's colour, a gem at its heart, and wings, horns and crowns that grow with the rank.
Inside each crest, an abstract scene marks a step of the journey from the desert to Olympus.

Build order for every emblem (back to front):
  aura          the tier's light behind the piece
  geometry      faint construction circles (the hidden grid)
  back pieces   sunburst, horns, the back layer of wings
  wings         feathers / fins / leaves / crystal shards
  crown         points on a band above the crest
  crest         a raised frame (outer slope, polished face with rivets or beads, inner slope),
                a Greek key band on the higher tiers, and the enamel field with its scene
  gem           a cut that changes with the tier, in a bezel
  front pieces  laurel, pendant, points of light
"""

import math
import sys

from kit import blur_filter, circle, el, fit, fmt, glow_filter, grain_filter, group, linear, oklch, path, poly, radial, rng, svg
from metal import (GOLDM, Metal, bez, chaikin, brilliant, darken, densify, enamel_colors, faceted_poly, feather, frame, gem_colors,
                   lighten, meander_along, mirror, mix, offset, octo, rivet, sparkle, spine_shape, step_cut, tone, beads_along,
                   bevel_band, area)

SIZE = 1024
C = (512.0, 500.0)
ORDER = ["Iron", "Bronze", "Silver", "Gold", "Platinum", "Emerald", "Diamond", "Master", "Grandmaster", "Challenger"]

SPEC = {
    "Iron":        dict(metal=("#D3D6DB", "#80868E", "#3C4047"), gem=("#C7CDD4", "#5D646C"), shape="hex", s=0.9),
    "Bronze":      dict(metal=("#EDC59A", "#A9713F", "#56341B"), gem=("#F6D2A9", "#8F552A"), shape="hex", s=0.92),
    "Silver":      dict(metal=("#F6F8FA", "#AAB5C2", "#56606E"), gem=("#E6EEF7", "#7F8FA5"), shape="shield", s=0.92, enamel="#3E5A88"),
    "Gold":        dict(metal=("#FDEFC6", "#D3AF63", "#7A5B26"), gem=("#FFF4CF", "#C38C2E"), shape="shield", s=0.94, enamel="#2B4A9A"),
    "Platinum":    dict(metal=("#DDF6F0", "#7CC0B5", "#2C6862"), gem=("#D2FFF6", "#3DA595"), shape="oct", s=0.94),
    "Emerald":     dict(metal=("#BDF3D4", "#42AF7D", "#134F36"), gem=("#A6F8CB", "#118657"), shape="emerald", s=0.95),
    "Diamond":     dict(metal=("#E6F0FF", "#88AAE6", "#2C4886"), gem=("#F3F8FF", "#5B8DE6"), shape="diamond", s=0.95, accent=True),
    "Master":      dict(metal=("#EEDDFF", "#A67DDB", "#472A74"), gem=("#F5EAFF", "#9C62E8"), shape="shield", s=0.96, accent=True),
    "Grandmaster": dict(metal=("#FFDCD2", "#C8716B", "#5B242F"), gem=("#FFC9BC", "#B8323A"), shape="shield", s=0.98, accent=True),
    "Challenger":  dict(metal=("#FFF7DA", "#E3C06B", "#76561A"), gem=("#EBFDFF", "#56CBE4"), shape="shield", s=1.06, accent=True, enamel="#1A6A8C"),
}


# --- Crest outlines -------------------------------------------------------------------------

def outline(shape, s):
    cx, cy = C
    if shape == "hex":
        R = 200 * s
        return [(cx + R * math.cos(math.radians(a)) * 0.92, cy + R * math.sin(math.radians(a))) for a in (-90, -30, 30, 90, 150, 210)]
    if shape == "oct":
        w, h, k = 340 * s, 410 * s, 92 * s
        return octo(C, w, h, k / min(w, h))
    if shape == "emerald":
        w, h = 270 * s, 430 * s
        return octo(C, w, h, 0.26)
    if shape == "diamond":
        return [(cx, cy - 236 * s), (cx + 196 * s, cy), (cx, cy + 236 * s), (cx - 196 * s, cy)]
    # shield: a gently peaked top, straight sides, a curved fall to the point
    top, side, tip = cy - 200 * s, cx + 165 * s, cy + 228 * s
    right = [(cx, top - 16 * s)] + bez((cx, top - 16 * s), (cx + 60 * s, top - 14 * s), (cx + 120 * s, top - 6 * s), (side, top), 10)[1:]
    right += bez((side, top), (side + 4 * s, cy - 60 * s), (side + 2 * s, cy + 30 * s), (side - 4 * s, cy + 60 * s), 14)[1:]
    right += bez((side - 4 * s, cy + 60 * s), (side - 16 * s, cy + 150 * s), (cx + 70 * s, tip - 40 * s), (cx, tip), 22)[1:]
    left = mirror(list(reversed(right[1:-1])), cx)
    return right + left


def extent(pts):
    xs, ys = [p[0] for p in pts], [p[1] for p in pts]
    return min(xs), max(xs), min(ys), max(ys)


# --- Pieces round the crest --------------------------------------------------------------------

def wing(root, angle, length, width0, metal, curl=0.28, profile="plate", engrave=True, shade=0.0, side=1):
    """One feather/fin: a curved spine from root, pointing at angle (degrees), curling upward."""
    a = math.radians(angle)
    tip = (root[0] + length * math.cos(a), root[1] + length * math.sin(a))
    up = -1
    c1 = (root[0] + length * 0.38 * math.cos(a), root[1] + length * 0.38 * math.sin(a))
    c2 = (root[0] + length * 0.75 * math.cos(a), root[1] + length * 0.75 * math.sin(a) + up * length * curl * 0.5)
    tip = (tip[0], tip[1] + up * length * curl)
    spine = bez(root, c1, c2, tip, 30)
    parts, geo = spine_shape(spine, feather(width0, profile), metal, engrave=engrave, shade_bias=shade)
    if profile in ("plate", "feather"):
        left, right, pts = geo
        barbs_dark, barbs_light = [], []
        for i in range(4, len(pts) - 5, 2):
            for edge in (left, right):
                q = edge[min(i + 3, len(edge) - 1)]
                a0 = (pts[i][0] * 0.82 + q[0] * 0.18, pts[i][1] * 0.82 + q[1] * 0.18)
                a1 = (pts[i][0] * 0.12 + q[0] * 0.88, pts[i][1] * 0.12 + q[1] * 0.88)
                barbs_dark.append(poly([a0, a1], close=False))
                barbs_light.append(poly([(a0[0] + 0.9, a0[1] + 0.9), (a1[0] + 0.9, a1[1] + 0.9)], close=False))
        parts.append(path(" ".join(barbs_dark), stroke=metal.ink, stroke_width="0.9", opacity="0.45"))
        parts.append(path(" ".join(barbs_light), stroke=metal.spark, stroke_width="0.6", opacity="0.3"))
    return parts, geo


def wings(tier, ext, metal, count, lengths, widths, base_angle, spread, roots_y, x_in=26, profile="plate", shade_step=-0.06, layer_shade=0.0, curl=0.28):
    """A pair of wings: count feathers a side, the top one longest, drawn bottom first."""
    x_l, x_r, y_t, y_b = ext
    out = []
    for side in (1, -1):
        parts_side = []
        for k in reversed(range(count)):
            ry = roots_y[k]
            root = (x_l + x_in, ry) if side == 1 else (x_r - x_in, ry)
            ang = base_angle + spread * k
            angle = 180 - ang if side == 1 else ang
            p, _ = wing(root, angle, lengths[k], widths[k], metal, curl=curl, profile=profile, shade=shade_step * k + layer_shade, side=side)
            parts_side += p
        out += parts_side
    return out


def crown(ext, metal, gemc, heights, widths, xs, band_w, y_off=0.0, gems=True):
    """A crown on the crest's top: broad points with gems on their tips and small curls at
    their feet, standing on a bevelled, beaded band with a gem at its middle."""
    x_l, x_r, y_t, y_b = ext
    cx = C[0]
    y0 = y_t + 24 + y_off
    heights = [h * 1.25 for h in heights]
    widths = [w * 1.2 for w in widths]
    out = []
    for x, h, w in sorted(zip(xs, heights, widths), key=lambda v: -abs(v[0])):
        root = (cx + x, y0)
        tip = (cx + x * 1.14, y0 - h)
        spine = bez(root, (root[0], root[1] - h * 0.45), (tip[0], tip[1] + h * 0.3), tip, 24)
        for sd in (-1, 1):
            curl = bez((root[0] + sd * w * 0.25, root[1] - 6), (root[0] + sd * w * 0.9, root[1] - h * 0.18),
                       (root[0] + sd * w * 1.05, root[1] - h * 0.42), (root[0] + sd * w * 0.62, root[1] - h * 0.5), 16)
            p, _ = spine_shape(curl, feather(w * 0.34, "horn"), metal, n=16, shade_bias=-0.05)
            out += p
        p, geo = spine_shape(spine, feather(w, "spear"), metal, engrave=True, n=40)
        out += p
        if gems:
            t = geo[2][int(len(geo[2]) * 0.4)]
            out += gem_dot(t, max(4.5, w * 0.17), gemc)
    hb = 34
    band = [(cx - band_w / 2, y0 + 4), (cx - band_w / 2 + 10, y0 - hb / 2), (cx + band_w / 2 - 10, y0 - hb / 2),
            (cx + band_w / 2, y0 + 4), (cx + band_w / 2 - 8, y0 + hb / 2 + 4), (cx - band_w / 2 + 8, y0 + hb / 2 + 4)]
    out += faceted_metal(band, metal, bevel=5)
    mid_line = [(cx - band_w / 2 + 16, y0 + 2), (cx + band_w / 2 - 16, y0 + 2)]
    n = max(5, int(band_w / 20))
    for k in range(n):
        x = mid_line[0][0] + (mid_line[1][0] - mid_line[0][0]) * k / (n - 1)
        if abs(x - cx) < 14:
            continue
        out += rivet((x, y0 + 2), 3.6, metal)
    out += gem_dot((cx, y0 + 2), 9, gemc)
    return out


def faceted_metal(poly_pts, metal, table=0.72, bevel=None):
    """A flat metal plate with an even bevel round its edge."""
    xs = [p[0] for p in poly_pts]; ys = [p[1] for p in poly_pts]
    w = bevel or max(2.5, min(max(xs) - min(xs), max(ys) - min(ys)) * (1 - table) * 0.5)
    inner = offset(poly_pts, w)
    out = bevel_band(poly_pts, inner, metal, "out")
    out.append(path(poly(inner), fill=metal.at(0.55)))
    out.append(path(poly(poly_pts), fill="none", stroke=metal.ink, stroke_width="1.3"))
    return out


def corners(shape, out_line):
    """Where the crest's outline turns: its corners."""
    if shape in ("hex", "oct", "emerald", "diamond"):
        return out_line
    # shield: the two top corners and the point
    x_l, x_r, y_t, y_b = extent(out_line)
    top = min(out_line, key=lambda p: p[1])[1]
    tl = min(out_line, key=lambda p: (p[0] - x_l) ** 2 + (p[1] - (top + 16)) ** 2)
    tr = min(out_line, key=lambda p: (p[0] - x_r) ** 2 + (p[1] - (top + 16)) ** 2)
    tip = max(out_line, key=lambda p: p[1])
    return [tl, tr, tip]


def rosette(p, r, metal, g=None):
    """A small bevelled boss on a corner, with a gem at its heart on the higher tiers."""
    ring = [(p[0] + r * math.cos(math.radians(a)), p[1] + r * math.sin(math.radians(a))) for a in range(0, 360, 10)]
    out = [circle((p[0] + 1.2, p[1] + 2), r + 1.5, fill=metal.ink, opacity="0.75")]
    out += bevel_band(ring, offset(ring, r * 0.32), metal, "out")
    out.append(circle(p, r * 0.68, fill=metal.at(0.55)))
    for k in range(8):
        a = math.radians(k * 45 + 22.5)
        q = (p[0] + r * 0.84 * math.cos(a), p[1] + r * 0.84 * math.sin(a))
        out.append(circle(q, r * 0.1, fill=metal.spark, opacity="0.8"))
    if g:
        out += gem_dot(p, r * 0.46, g)
    else:
        out.append(circle((p[0] - r * 0.2, p[1] - r * 0.22), r * 0.24, fill=metal.spark, opacity="0.9"))
    out.append(circle(p, r, fill="none", stroke=metal.ink, stroke_width="1.2"))
    return out


def gem_dot(p, r, g):
    return [circle((p[0] + 0.8, p[1] + 1.2), r + 1.6, fill=g["ink"], opacity="0.8"),
            circle(p, r, fill=g["mid"]),
            path(f"M{p[0] - r:.1f},{p[1]:.1f} A{r:.1f},{r:.1f} 0 0,1 {p[0] + r:.1f},{p[1]:.1f} Z", fill=g["light"]),
            circle((p[0] - r * 0.32, p[1] - r * 0.35), r * 0.32, fill="#FFFFFF", opacity="0.9")]


def laurel_sprigs(ext, metal, leaves=7, spread=1.0, y_off=0.0):
    """Two laurel sprigs rising from under the crest's point up its lower sides."""
    x_l, x_r, y_t, y_b = ext
    cx = C[0]
    out_b, out_f = [], []
    for side in (1, -1):
        start = (cx - side * 24, y_b - 6 + y_off)
        end = (cx - side * (x_r - x_l) * 0.62 * spread, y_b - (y_b - y_t) * 0.52)
        ctrl1 = (cx - side * (x_r - x_l) * 0.34 * spread, y_b + 20 + y_off)
        ctrl2 = (end[0] - side * 26, end[1] + 70)
        stem = bez(start, ctrl1, ctrl2, end, 40)
        out_b.append(path(poly(stem, close=False), fill="none", stroke=metal.ink, stroke_width="5"))
        out_b.append(path(poly(stem, close=False), fill="none", stroke=metal.lo, stroke_width="3"))
        for i in range(leaves):
            f = (i + 0.6) / leaves
            k = int(f * (len(stem) - 2))
            p, q = stem[k], stem[k + 1]
            heading = math.degrees(math.atan2(q[1] - p[1], q[0] - p[0]))
            length = 44 - 16 * f
            width = 15 - 5 * f
            for tilt, bucket, shade in ((-34, out_b, -0.12), (34, out_f, 0.0)):
                a = math.radians(heading + tilt * side * -1)
                tip = (p[0] + length * math.cos(a), p[1] + length * math.sin(a))
                spine = [p, ((p[0] + tip[0]) / 2, (p[1] + tip[1]) / 2), tip]
                parts, _ = spine_shape(spine, feather(width, "leaf"), metal, shade_bias=shade, band=0.05, n=14)
                bucket += parts
        tipleaf_a = math.radians(math.degrees(math.atan2(stem[-1][1] - stem[-3][1], stem[-1][0] - stem[-3][0])))
        tip = (stem[-1][0] + 26 * math.cos(tipleaf_a), stem[-1][1] + 26 * math.sin(tipleaf_a))
        parts, _ = spine_shape([stem[-1], tip], feather(8, "leaf"), metal, n=12)
        out_f += parts
    return out_b + out_f


def pendant(ext, metal, g, kind="drop", size=1.0):
    """A gem hanging under the crest's point."""
    x_l, x_r, y_t, y_b = ext
    cx = C[0]
    top = y_b - 4
    out = []
    bar = [(cx - 9 * size, top), (cx + 9 * size, top), (cx + 6 * size, top + 22 * size), (cx - 6 * size, top + 22 * size)]
    out += faceted_metal(bar, metal, table=0.5)
    gc = (cx, top + 22 * size + 26 * size)
    if kind == "drop":
        o = [(gc[0] + 20 * size * math.sin(math.radians(a)) * (1 - 0.35 * max(0, -math.cos(math.radians(a)))),
              gc[1] - 28 * size * math.cos(math.radians(a))) for a in range(0, 360, 30)]
        o = [(gc[0], gc[1] - 30 * size)] + [(gc[0] + 18 * size * math.sin(math.radians(a)), gc[1] + 16 * size * -math.cos(math.radians(a)) + 6 * size) for a in range(40, 330, 32)]
        out += faceted_poly(gc, o, g, table=0.45)
    else:
        o = [(gc[0], gc[1] - 26 * size), (gc[0] + 17 * size, gc[1]), (gc[0], gc[1] + 26 * size), (gc[0] - 17 * size, gc[1])]
        setting = offset(o, -5)
        out.append(path(poly(setting), fill=metal.at(0.6), stroke=metal.ink, stroke_width="1.2"))
        out += faceted_poly(gc, o, g, table=0.42)
    return out


def sunburst(metal, count, r0, r_long, r_short, width):
    out = []
    for i in range(count):
        a = -90 + i * 360 / count
        long = i % 2 == 0
        r1 = r_long if long else r_short
        root = (C[0] + r0 * math.cos(math.radians(a)), C[1] + r0 * math.sin(math.radians(a)))
        tip = (C[0] + r1 * math.cos(math.radians(a)), C[1] + r1 * math.sin(math.radians(a)))
        p, _ = spine_shape([root, tip], feather(width if long else width * 0.7, "spike"), metal, engrave=long, n=20, shade_bias=0 if long else -0.1)
        out += p
    return out


def horn(ext, metal, side, scale_=1.0, shade=0.0):
    """A great horn rising from the crest's side, curving out and up."""
    x_l, x_r, y_t, y_b = ext
    cx = C[0]
    w = x_r - x_l
    root = (cx - side * w * 0.38, y_t + (y_b - y_t) * 0.46)
    p1 = (cx - side * w * 0.95 * scale_, y_t + (y_b - y_t) * 0.42)
    p2 = (cx - side * w * 1.15 * scale_, y_t - 30 * scale_)
    tip = (cx - side * w * 0.78 * scale_, y_t - 150 * scale_)
    spine = bez(root, p1, p2, tip, 36)
    parts, geo = spine_shape(spine, feather(78 * scale_, "horn"), metal, engrave=True, shade_bias=shade, band=0.18, n=40)
    # rings round the horn: engraved bands across it
    left, right, pts = geo
    for k in (6, 12, 18, 24):
        parts.append(path(poly([left[k], right[k]], close=False), stroke=metal.ink, stroke_width="1.6", opacity="0.7"))
        parts.append(path(poly([(left[k][0] + 1.5, left[k][1] + 1.5), (right[k][0] + 1.5, right[k][1] + 1.5)], close=False), stroke=metal.spark, stroke_width="0.8", opacity="0.5"))
    return parts


def crystal_shards(ext, g0, metal, count=4):
    """Wings of crystal: faceted shards fanned out from the crest's sides, deep blue inside,
    rimmed in the tier's metal."""
    x_l, x_r, y_t, y_b = ext
    g = {"ink": "#0A1838", "abyss": "#13295E", "deep": "#2A4FA6", "mid": "#4F7FD8", "light": "#A8C6F6", "spark": "#F3F8FF"}
    out = []
    for side in (1, -1):
        for k in reversed(range(count)):
            ang = -160 + 22 * k if side == 1 else -20 - 22 * k
            a = math.radians(ang)
            root = (x_l + 60, C[1] - 30 + k * 26) if side == 1 else (x_r - 60, C[1] - 30 + k * 26)
            L = 270 - 34 * k
            tip = (root[0] + L * math.cos(a), root[1] + L * math.sin(a))
            nx, ny = -math.sin(a), math.cos(a)
            w = 44 - 5 * k
            mid = (root[0] + L * 0.55 * math.cos(a), root[1] + L * 0.55 * math.sin(a))
            shape = [root, (mid[0] + nx * w, mid[1] + ny * w), tip, (mid[0] - nx * w * 0.8, mid[1] - ny * w * 0.8)]
            c = (mid[0], mid[1])
            out.append(path(poly([(x + 2, y + 3) for x, y in shape]), fill=g["ink"], opacity="0.6"))
            inner = [(c[0] + (x - c[0]) * 0.32, c[1] + (y - c[1]) * 0.32) for x, y in shape]
            ccw_ = area(shape) > 0
            for i in range(4):
                j = (i + 1) % 4
                ex, ey = shape[j][0] - shape[i][0], shape[j][1] - shape[i][1]
                nrm = math.degrees(math.atan2(-ex, ey) if ccw_ else math.atan2(ex, -ey))
                t = tone(nrm, 0.0, 1.0)
                col = mix(g["abyss"], g["mid"], t * 1.4) if t < 0.7 else mix(g["mid"], g["light"], (t - 0.7) / 0.3)
                out.append(path(poly([shape[i], shape[j], inner[j], inner[i]]), fill=col))
            out.append(path(poly(inner), fill=mix(g["mid"], g["light"], 0.55)))
            out.append(path(" ".join(poly([shape[i], inner[i]], close=False) for i in range(4)), stroke=g["spark"], stroke_width="0.8", opacity="0.5"))
            out.append(path(poly(shape), fill="none", stroke=metal.hi, stroke_width="1.4", opacity="0.9"))
            out.append(path(poly([root, tip], close=False), stroke="#FFFFFF", stroke_width="0.9", opacity="0.55"))
    return out


# --- The field scenes (abstract) ---------------------------------------------------------------

def scene(tier, field, e, metal, g, defs):
    """The abstract scene engraved and inlaid on the enamel field."""
    x_l, x_r, y_t, y_b = extent(field)
    cx, cy = C
    w, h = x_r - x_l, y_b - y_t
    out = []
    ink = e["ink"]
    if tier == "Iron":   # sand: ripples drifting across, pitted
        r = rng(3)
        for k in range(14):
            y = y_t + h * (k + 0.5) / 14
            pts = [(x, y + 6 * math.sin(x / 38 + k * 0.9) + 3 * math.sin(x / 13 + k)) for x in range(int(x_l) - 10, int(x_r) + 10, 4)]
            out.append(path(poly(pts, close=False), fill="none", stroke=metal.hi, stroke_width="1.1", opacity="0.2"))
            out.append(path(poly([(x, y + 1.6) for x, y in pts], close=False), fill="none", stroke=ink, stroke_width="1", opacity="0.5"))
        for _ in range(60):
            p = (r.uniform(x_l, x_r), r.uniform(y_t, y_b))
            out.append(circle(p, r.uniform(0.8, 2.4), fill=ink, opacity=f"{r.uniform(0.25, 0.6):.2f}"))
    elif tier == "Bronze":   # a monolith rising from the sand, a sun disc above it
        for k in range(6):
            y = y_b - 18 - k * 15
            pts = [(x, y + 4 * math.sin(x / 30 + k)) for x in range(int(x_l) - 10, int(x_r) + 10, 4)]
            out.append(path(poly(pts, close=False), fill="none", stroke=metal.hi, stroke_width="1.2", opacity="0.25"))
        sun_c = (cx, y_t + h * 0.2)
        for rr, op in ((40, 0.25), (30, 0.35), (20, 0.5)):
            out.append(circle(sun_c, rr, fill="none", stroke=metal.hi, stroke_width="1.4", opacity=f"{op}"))
        out.append(circle(sun_c, 12, fill=metal.light, opacity="0.75"))
        mw, top, bot = 54, y_t + h * 0.3, y_b - 30
        left_face = [(cx - mw / 2, bot), (cx - mw / 2 + 6, top + 26), (cx, top), (cx, bot + 8)]
        right_face = [(cx, top), (cx + mw / 2 - 6, top + 26), (cx + mw / 2, bot), (cx, bot + 8)]
        out.append(path(poly(left_face), fill=metal.light))
        out.append(path(poly(right_face), fill=metal.lo))
        out.append(path(poly(left_face + right_face[1:3]), fill="none", stroke=metal.ink, stroke_width="1.5"))
        for k in range(5):
            y = top + 50 + k * 30
            out.append(path(poly([(cx - mw / 2 + 8, y), (cx + mw / 2 - 8, y + 2)], close=False), stroke=metal.ink, stroke_width="1", opacity="0.4"))
    elif tier == "Silver":   # two crescent moons cradling the gem, a scatter of stars
        for side in (-1, 1):
            c1 = (cx + side * 62, cy - 2)      # the moon
            c2 = (cx + side * 48, cy - 8)      # its shadow, offset toward the gem
            r1, r2 = 46, 43
            d = (f"M{c1[0] - r1:.1f},{c1[1]:.1f} a{r1},{r1} 0 1,0 {2 * r1},0 a{r1},{r1} 0 1,0 {-2 * r1},0 Z "
                 f"M{c2[0] - r2:.1f},{c2[1]:.1f} a{r2},{r2} 0 1,0 {2 * r2},0 a{r2},{r2} 0 1,0 {-2 * r2},0 Z")
            out.append(path(d, fill=metal.at(0.85), fill_rule="evenodd", opacity="0.95"))
            out.append(path(d, fill="none", stroke=metal.ink, stroke_width="1", opacity="0.6"))
            out.append(circle(c1, r1 + 9, fill="none", stroke=metal.hi, stroke_width="0.8", opacity="0.3", stroke_dasharray="1.5 4"))
        defs.append(f'<clipPath id="halfr"><rect x="{cx}" y="0" width="600" height="1024"/></clipPath>')
        defs.append(f'<clipPath id="halfl"><rect x="{cx - 600}" y="0" width="600" height="1024"/></clipPath>')
        r = rng(9)
        for _ in range(16):
            p = (r.uniform(x_l + 20, x_r - 20), r.uniform(y_t + 20, y_b - 40))
            out.append(sparkle(p, r.uniform(3, 7), metal.spark, r.uniform(0.4, 0.9)))
        for k in range(3):
            out.append(circle((cx, cy), 150 + k * 22, fill="none", stroke=metal.hi, stroke_width="0.8", opacity="0.15", stroke_dasharray="2 6"))
    elif tier == "Gold":   # dawn: rays from the heart, a horizon, lathe rings
        defs.append(radial("dawn", [(0, "#FFF4CF", 0.75), (0.35, "#E9C46A", 0.45), (1, "#E9C46A", 0)]))
        out.append(circle((cx, cy), 170, fill="url(#dawn)"))
        for i in range(48):
            a = -90 + i * 7.5
            r1 = 70
            r2 = 260 if i % 2 == 0 else 190
            p1 = (cx + r1 * math.cos(math.radians(a)), cy + r1 * math.sin(math.radians(a)))
            p2 = (cx + r2 * math.cos(math.radians(a)), cy + r2 * math.sin(math.radians(a)))
            out.append(path(poly([p1, p2], close=False), stroke=metal.hi, stroke_width="1.8" if i % 2 == 0 else "1", opacity="0.55" if i % 2 == 0 else "0.35"))
        hz = cy + h * 0.24
        out.append(path(f"M{x_l:.1f},{hz:.1f} Q{cx:.1f},{hz - 34:.1f} {x_r:.1f},{hz:.1f}", fill="none", stroke=metal.light, stroke_width="2.2", opacity="0.7"))
        for k in range(5):
            out.append(circle((cx, cy), 84 + k * 8, fill="none", stroke=metal.spark, stroke_width="0.7", opacity="0.25"))
    elif tier == "Platinum":   # order: the fluting of a column and a pediment over the gem
        n = 11
        for k in range(n):
            x = x_l + w * (k + 0.5) / n
            out.append(path(poly([(x - 3, y_t), (x - 3, y_b)], close=False), stroke=ink, stroke_width="3.2", opacity="0.5"))
            out.append(path(poly([(x + 1, y_t), (x + 1, y_b)], close=False), stroke=metal.hi, stroke_width="1.4", opacity="0.5"))
        ped_y = cy - 92
        ped = [(cx - 120, ped_y + 46), (cx, ped_y - 20), (cx + 120, ped_y + 46)]
        out.append(path(poly(ped, close=False), fill="none", stroke=metal.ink, stroke_width="7", stroke_linejoin="miter"))
        out.append(path(poly(ped, close=False), fill="none", stroke=metal.light, stroke_width="3.4", stroke_linejoin="miter"))
        base_y = cy + 92
        for k, op in ((0, 0.85), (12, 0.55), (24, 0.3)):
            out.append(path(poly([(cx - 130 - k, base_y + k * 0.6), (cx + 130 + k, base_y + k * 0.6)], close=False), stroke=metal.light, stroke_width="2.4", opacity=f"{op}"))
    elif tier == "Emerald":   # an oasis: ripples round the gem, fronds from below
        for k in range(7):
            rx, ry = 70 + k * 22, 40 + k * 14
            out.append(el("ellipse", cx=f"{cx}", cy=f"{cy + 40}", rx=f"{rx}", ry=f"{ry}", fill="none", stroke=e["pale"], stroke_width="1.1", opacity=f"{0.4 - k * 0.04:.2f}"))
        for side in (-1, 1):
            for k in range(3):
                root = (cx + side * (20 + k * 8), y_b - 10)
                tip = (cx + side * (110 + k * 26), y_t + 60 + k * 50)
                spine = bez(root, (root[0] + side * 10, root[1] - 90), (tip[0] - side * 50, tip[1] + 40), tip, 24)
                parts, _ = spine_shape(spine, feather(22 - k * 3, "leaf"), metal, n=24, band=0.08, shade_bias=-0.05 * k)
                out += parts
    elif tier == "Diamond":   # stars: an eight-point star behind the gem and a constellation
        pts = []
        for i in range(16):
            a = -90 + i * 22.5
            rr = 260 if i % 4 == 0 else (150 if i % 2 == 0 else 58)
            pts.append((cx + rr * math.cos(math.radians(a)), cy + rr * math.sin(math.radians(a))))
        for i in range(16):
            tri = [C, pts[i], pts[(i + 1) % 16]]
            a = -90 + i * 22.5 + 11
            out.append(path(poly(tri), fill=mix(e["deep"], g["light"], tone(a) * 0.55), opacity="0.85"))
        out.append(path(poly(pts), fill="none", stroke=metal.hi, stroke_width="1.4", opacity="0.8"))
        r = rng(4)
        stars = [(r.uniform(x_l + 30, x_r - 30), r.uniform(y_t + 30, y_b - 30)) for _ in range(9)]
        stars = sorted(stars, key=lambda p: math.atan2(p[1] - cy, p[0] - cx))
        out.append(path(poly(stars), fill="none", stroke=g["light"], stroke_width="0.8", opacity="0.35"))
        for p in stars:
            out.append(sparkle(p, 6, g["spark"], 0.85))
    elif tier == "Master":   # the vesica: two circles through each other's centres, the seed of life faint behind
        for k in range(6):
            a = math.radians(-90 + k * 60)
            out.append(circle((cx + 70 * math.cos(a), cy + 70 * math.sin(a)), 70, fill="none", stroke=e["pale"], stroke_width="0.9", opacity="0.25"))
        out.append(circle(C, 70, fill="none", stroke=e["pale"], stroke_width="0.9", opacity="0.25"))
        out.append(circle(C, 140, fill="none", stroke=e["pale"], stroke_width="0.9", opacity="0.2"))
        for side in (-1, 1):
            out.append(circle((cx + side * 62, cy), 124, fill="none", stroke=GOLDM.ink, stroke_width="6"))
            out.append(circle((cx + side * 62, cy), 124, fill="none", stroke=GOLDM.light, stroke_width="2.6"))
        for i in range(29):
            a = math.radians(200 + i * 5)
            p1 = (cx + 150 * math.cos(a), cy + 230 + 150 * math.sin(a) * 0.3)
            out.append(path(poly([(cx, cy + 150), (cx + 250 * math.cos(a), cy + 150 + 250 * math.sin(a))], close=False),
                            stroke=e["pale"], stroke_width="0.6", opacity="0.16"))
    elif tier == "Grandmaster":   # the arena at sunrise: a sun disc behind the gem, tiers below
        sun = (cx, cy - 10)
        defs.append(radial("gmsun", [(0, g["spark"], 0.9), (0.4, g["light"], 0.7), (1, g["deep"], 0.0)]))
        out.append(circle(sun, 150, fill="url(#gmsun)"))
        for i in range(36):
            a = -180 + i * 5
            r1, r2 = 160, 160 + (60 if i % 2 == 0 else 34)
            out.append(path(poly([(sun[0] + r1 * math.cos(math.radians(a)), sun[1] + r1 * math.sin(math.radians(a))),
                                  (sun[0] + r2 * math.cos(math.radians(a)), sun[1] + r2 * math.sin(math.radians(a)))], close=False),
                            stroke=GOLDM.light, stroke_width="1.3", opacity="0.45"))
        for k in range(6):
            y = cy + 70 + k * 26
            out.append(path(f"M{x_l - 10:.1f},{y - 30:.1f} Q{cx:.1f},{y + 40:.1f} {x_r + 10:.1f},{y - 30:.1f}", fill="none", stroke=GOLDM.ink, stroke_width="5", opacity="0.7"))
            out.append(path(f"M{x_l - 10:.1f},{y - 30:.1f} Q{cx:.1f},{y + 40:.1f} {x_r + 10:.1f},{y - 30:.1f}", fill="none", stroke=GOLDM.at(0.75 - k * 0.06), stroke_width="2.4"))
    elif tier == "Challenger":   # the corona: a radiant sun of alternating rays round a rose of lines
        for i in range(64):
            a = -90 + i * 5.625
            r1 = 76
            r2 = 300 if i % 4 == 0 else (230 if i % 2 == 0 else 170)
            out.append(path(poly([(cx + r1 * math.cos(math.radians(a)), cy + r1 * math.sin(math.radians(a))),
                                  (cx + r2 * math.cos(math.radians(a)), cy + r2 * math.sin(math.radians(a)))], close=False),
                            stroke=GOLDM.light if i % 4 == 0 else g["light"], stroke_width="2" if i % 4 == 0 else "1", opacity="0.5" if i % 4 == 0 else "0.35"))
        Rr, rr, dd = 10.0, 3.0, 4.2
        rose = []
        for i in range(0, 1201):
            t = math.radians(i * 0.9)
            x = (Rr - rr) * math.cos(t) + dd * math.cos((Rr - rr) / rr * t)
            y = (Rr - rr) * math.sin(t) - dd * math.sin((Rr - rr) / rr * t)
            rose.append((cx + x * 12, cy + y * 12))
        out.append(path(poly(rose, close=False), fill="none", stroke=g["spark"], stroke_width="0.7", opacity="0.3"))
    return out


# --- The heart: the gem, cut by tier ------------------------------------------------------------

def heart(tier, metal, g, s):
    cx, cy = C
    out = []
    def bezel(r, w=14):
        ring = [(cx + r * math.cos(math.radians(a)), cy + r * math.sin(math.radians(a))) for a in range(0, 360, 4)]
        parts, inner = frame(ring, metal, widths=(4, w - 8, 4), step=3)
        return parts
    if tier == "Iron":   # a rough stone, barely shaped
        r = rng(21)
        o = [(cx + (44 + r.uniform(-8, 8)) * math.cos(math.radians(a)), cy + (50 + r.uniform(-8, 8)) * math.sin(math.radians(a))) for a in range(-90, 270, 45)]
        out += bezel(64, 12)
        out += faceted_poly(C, o, g, table=0.35)
    elif tier == "Bronze":   # a cabochon: a polished dome
        out += bezel(66, 14)
        out.append(el("ellipse", cx=f"{cx}", cy=f"{cy}", rx="46", ry="54", fill=g["ink"]))
        out.append(el("ellipse", cx=f"{cx}", cy=f"{cy}", rx="44", ry="52", fill="url(#cab)"))
        # chatoyancy: a soft band of light across the dome, like tiger's eye
        for k, (w_, op) in enumerate(((22, 0.18), (12, 0.3), (5, 0.55))):
            out.append(el("ellipse", cx=f"{cx + 4}", cy=f"{cy}", rx=f"{w_ / 2}", ry="50", fill="#FFF1D6", opacity=f"{op}", transform=f"rotate(14 {cx} {cy})"))
        for k in range(5):
            out.append(el("ellipse", cx=f"{cx}", cy=f"{cy}", rx=f"{44 - k * 8}", ry=f"{52 - k * 9}", fill="none", stroke=g["deep"], stroke_width="0.8", opacity="0.25"))
        out.append(el("ellipse", cx=f"{cx - 13}", cy=f"{cy - 20}", rx="14", ry="9", fill="#FFFFFF", opacity="0.55", transform=f"rotate(-30 {cx - 13} {cy - 20})"))
    elif tier == "Silver":   # a rose cut: triangular facets meeting at a point
        out += bezel(70, 14)
        o = [(cx + 54 * math.cos(math.radians(a)), cy + 54 * math.sin(math.radians(a))) for a in range(-90, 270, 30)]
        out += faceted_poly(C, o, g, table=0.04)
        out.append(sparkle((cx - 16, cy - 20), 16, "#FFFFFF", 0.9))
    elif tier == "Gold":
        out += bezel(80, 16)
        out += brilliant(C, 60, g)
    elif tier == "Platinum":   # a princess (square) cut, set on its point
        out += bezel(84, 16)
        o = [(cx, cy - 66), (cx + 66, cy), (cx, cy + 66), (cx - 66, cy)]
        out += faceted_poly(C, o, g, table=0.5)
        inner = [(cx, cy - 33), (cx + 33, cy), (cx, cy + 33), (cx - 33, cy)]
        out.append(path(poly([inner[0], inner[2]], close=False) + " " + poly([inner[1], inner[3]], close=False), stroke=g["spark"], stroke_width="0.9", opacity="0.6"))
        out.append(sparkle((cx - 18, cy - 22), 18, "#FFFFFF", 0.95))
    elif tier == "Emerald":
        rect = octo(C, 120, 164, 0.24)
        parts, _ = frame(offset(rect, -14), metal, widths=(4, 7, 3), step=3)
        out += parts
        out += step_cut(C, 112, 156, g)
    elif tier == "Diamond":   # a marquise: a long, pointed brilliant
        parts, _ = frame([(cx, cy - 104), (cx + 58, cy), (cx, cy + 104), (cx - 58, cy)], metal, widths=(4, 9, 4), step=3)
        out += parts
        # a marquise is a vesica: two circle arcs meeting in points at the top and bottom
        half_h, half_w = 86.0, 50.0
        d = (half_h ** 2 - half_w ** 2) / (2 * half_w)
        Rv = d + half_w
        top = math.degrees(math.asin(half_h / Rv))
        right = [(cx - d + Rv * math.cos(math.radians(a)), cy + Rv * math.sin(math.radians(a))) for a in [-top + 2 * top * i / 12 for i in range(13)]]
        left = [(2 * cx - x, y) for x, y in reversed(right[1:-1])]
        o = right + left
        out += faceted_poly(C, o, g, table=0.42)
        out.append(sparkle((cx - 14, cy - 34), 18, "#FFFFFF", 0.95))
    elif tier == "Master":   # a brilliant in a halo of small stones
        out += bezel(108, 16)
        for i in range(16):
            a = math.radians(-90 + i * 22.5)
            p = (cx + 92 * math.cos(a), cy + 92 * math.sin(a))
            out += gem_dot(p, 6.5, g)
        out += brilliant(C, 70, g, facets=12)
    elif tier == "Grandmaster":   # a pear: a teardrop brilliant
        o = []
        for i in range(28):
            t = i / 28 * 2 * math.pi
            x = 62 * math.sin(t)
            y = -64 * math.cos(t)
            if y < 0:
                x *= 1 - 0.62 * (-y / 64) ** 1.4
                y *= 1.6
            o.append((cx + x, cy + y + 18))
        ring = offset(o, -16)
        bz, _ = frame(ring, metal, widths=(4, 8, 4), step=3)
        out += bz
        out += faceted_poly((cx, cy + 14), o, g, table=0.4)
        out.append(sparkle((cx - 16, cy - 10), 18, "#FFFFFF", 0.95))
    elif tier == "Challenger":   # a radiant star in a halo
        out += bezel(118, 18)
        for i in range(24):
            a = math.radians(-90 + i * 15)
            p = (cx + 101 * math.cos(a), cy + 101 * math.sin(a))
            out += gem_dot(p, 5, g)
        out += brilliant(C, 80, g, facets=16)
    return out


# --- The emblem -------------------------------------------------------------------------------------

def emblem(tier):
    sp = SPEC[tier]
    metal = Metal(*sp["metal"])
    accent = GOLDM if sp.get("accent") else metal
    g = gem_colors(*sp["gem"])
    e = enamel_colors(sp["gem"][1], sp.get("enamel"))
    s = sp["s"]
    rank = ORDER.index(tier)
    defs = [
        '<filter id="drop" x="-30%" y="-30%" width="160%" height="160%"><feGaussianBlur in="SourceAlpha" stdDeviation="8" result="b"/>'
        '<feOffset in="b" dx="0" dy="8" result="o"/><feComponentTransfer in="o" result="s"><feFuncA type="linear" slope="0.8"/></feComponentTransfer>'
        '<feMerge><feMergeNode in="s"/><feMergeNode in="SourceGraphic"/></feMerge></filter>',
        '<filter id="dropsm" x="-30%" y="-30%" width="160%" height="160%"><feGaussianBlur in="SourceAlpha" stdDeviation="4" result="b"/>'
        '<feOffset in="b" dx="0" dy="4" result="o"/><feComponentTransfer in="o" result="s"><feFuncA type="linear" slope="0.75"/></feComponentTransfer>'
        '<feMerge><feMergeNode in="s"/><feMergeNode in="SourceGraphic"/></feMerge></filter>',
        blur_filter("soft", 12),
        grain_filter("grain", freq=0.95, opacity=0.08 + (0.06 if tier == "Iron" else 0), seed=rank + 3),
        radial("cab", [(0, lighten(g["light"], 0.3), 1), (0.35, g["light"], 1), (0.75, g["mid"], 1), (1, g["deep"], 1)], fx=0.38, fy=0.3),
    ]
    out_line = outline(sp["shape"], s)
    ext = extent(out_line)
    x_l, x_r, y_t, y_b = ext
    body = []

    # aura
    glow = g["deep"] if tier not in ("Gold", "Challenger") else ("#C9A24A" if tier == "Gold" else "#3FB7D9")
    strength = 0.16 + rank * 0.035
    defs.append(radial("aura", [(0, glow, strength * 2.2), (0.4, glow, strength), (1, glow, 0)]))
    body.append(circle(C, 470, fill="url(#aura)"))
    # geometry: faint construction circles
    for k, rr in enumerate((250, 330, 410)):
        body.append(circle(C, rr * s, fill="none", stroke=metal.hi, stroke_width="0.8", opacity=f"{0.05 + rank * 0.008:.3f}", stroke_dasharray="2 7"))

    back, wings_, crown_, front = [], [], [], []
    # --- the silhouette ladder
    if tier == "Iron":
        for side in (1, -1):
            xm = x_l if side == 1 else x_r
            guard = [(xm + side * 14, C[1] - 52), (xm - side * 34, C[1] - 34), (xm - side * 40, C[1]), (xm - side * 34, C[1] + 34), (xm + side * 14, C[1] + 52)]
            wings_ += faceted_metal(guard, metal, table=0.55)
            wings_ += rivet((xm - side * 18, C[1]), 5, metal)
        p, _ = spine_shape([(C[0], y_b - 30), (C[0], y_b + 44)], feather(34, "spike"), metal, n=14)
        front += p
    elif tier == "Bronze":
        wings_ += wings(tier, ext, metal, 2, [120, 92], [40, 32], -22, 20, [C[1] - 70, C[1] - 18], x_in=40, profile="blade", curl=0.12)
        p, _ = spine_shape([(C[0], y_t + 40), (C[0], y_t - 70)], feather(40, "spike"), metal, engrave=True, n=18)
        crown_ += p
        p, _ = spine_shape([(C[0], y_b - 30), (C[0], y_b + 50)], feather(36, "spike"), metal, n=14)
        front += p
    elif tier == "Silver":
        wings_ += wings(tier, ext, metal, 3, [196, 166, 134], [62, 56, 48], -26, 15, [C[1] - 112, C[1] - 76, C[1] - 40], x_in=34)
        p, geo = spine_shape([(C[0], y_t + 30), (C[0], y_t - 64)], feather(26, "spike"), metal, n=16)
        crown_ += p
        crown_.append(sparkle((C[0], y_t - 78), 22, metal.spark, 1.0))
        front += pendant(ext, metal, g, "lozenge", 0.8)
    elif tier == "Gold":
        wings_ += wings(tier, ext, metal, 4, [240, 208, 176, 142], [68, 62, 56, 48], -30, 13, [C[1] - 128, C[1] - 94, C[1] - 60, C[1] - 26], x_in=30)
        crown_ += crown(ext, metal, g, [70, 96, 70], [30, 36, 30], [-70, 0, 70], 220)
        front += laurel_sprigs(ext, metal, leaves=7)
        front += pendant(ext, metal, g, "drop", 0.9)
    elif tier == "Platinum":
        for side in (1, -1):
            back += horn(ext, metal, side, 1.0)
        crown_ += crown(ext, metal, g, [120], [44], [0], 120)
        wings_ += wings(tier, ext, metal, 2, [150, 118], [36, 30], -12, 18, [C[1] + 10, C[1] + 54], x_in=30, profile="blade", curl=0.1)
        front += pendant(ext, metal, g, "lozenge", 1.0)
    elif tier == "Emerald":
        wings_ += wings(tier, ext, metal, 5, [250, 222, 192, 160, 126], [64, 58, 52, 46, 40], -40, 13, [C[1] - 150, C[1] - 110, C[1] - 70, C[1] - 30, C[1] + 10],
                        x_in=30, profile="leaf", curl=0.22)
        crown_ += crown(ext, metal, g, [64, 104, 64], [40, 46, 40], [-56, 0, 56], 170)
        front += pendant(ext, metal, g, "drop", 1.0)
    elif tier == "Diamond":
        back += crystal_shards(ext, g, metal, 5)
        p, _ = spine_shape([(C[0], y_t + 50), (C[0], y_t - 90)], feather(40, "spike"), accent, engrave=True, n=20)
        crown_ += p
        crown_ += [sparkle((C[0], y_t - 104), 30, g["spark"], 1.0)]
        p, _ = spine_shape([(C[0], y_b - 40), (C[0], y_b + 90)], feather(40, "spike"), accent, engrave=True, n=20)
        front += p
    elif tier == "Master":
        back += wings(tier, ext, metal, 5, [310, 272, 234, 196, 158], [76, 70, 64, 58, 52], -36, 12, [C[1] - 160, C[1] - 124, C[1] - 88, C[1] - 52, C[1] - 16],
                      x_in=34, layer_shade=-0.12)
        wings_ += wings(tier, ext, accent, 3, [214, 180, 146], [52, 46, 40], -24, 14, [C[1] - 112, C[1] - 78, C[1] - 44], x_in=28)
        crown_ += crown(ext, accent, g, [86, 132, 86], [36, 44, 36], [-74, 0, 74], 230)
        front += pendant(ext, accent, g, "drop", 1.05)
    elif tier == "Grandmaster":
        for side in (1, -1):
            back += horn(ext, metal, side, 1.15, shade=-0.05)
        wings_ += wings(tier, ext, accent, 5, [296, 258, 220, 182, 144], [72, 66, 60, 54, 48], -30, 13, [C[1] - 140, C[1] - 104, C[1] - 68, C[1] - 32, C[1] + 4], x_in=32)
        crown_ += crown(ext, accent, g, [70, 110, 150, 110, 70], [30, 34, 40, 34, 30], [-120, -62, 0, 62, 120], 300)
        front += pendant(ext, accent, g, "drop", 1.1)
        r = rng(13)
        for _ in range(26):
            p = (C[0] + r.uniform(-380, 380), C[1] + r.uniform(-360, 260))
            front.append(circle(p, r.uniform(1.2, 3.2), fill=lighten(g["light"], 0.2), opacity=f"{r.uniform(0.3, 0.8):.2f}"))
    elif tier == "Challenger":
        back += sunburst(accent, 16, 160, 478, 404, 58)
        back += wings(tier, ext, accent, 5, [336, 298, 260, 222, 184], [80, 74, 68, 62, 56], -34, 12,
                      [C[1] - 170, C[1] - 132, C[1] - 94, C[1] - 56, C[1] - 18], x_in=34, layer_shade=-0.12)
        wings_ += wings(tier, ext, accent, 3, [226, 190, 154], [56, 50, 44], -22, 14, [C[1] - 118, C[1] - 82, C[1] - 46], x_in=26)
        crown_ += crown(ext, accent, g, [80, 124, 168, 124, 80], [32, 38, 46, 38, 32], [-130, -68, 0, 68, 130], 320)
        front += laurel_sprigs(ext, accent, leaves=8, spread=1.1)
        front += pendant(ext, accent, g, "drop", 1.2)
        r = rng(17)
        for _ in range(14):
            p = (C[0] + r.uniform(-420, 420), C[1] + r.uniform(-420, 330))
            front.append(sparkle(p, r.uniform(5, 12), "#FFFFFF", r.uniform(0.5, 0.95)))

    body.append(group(back, filter="url(#dropsm)"))
    body.append(group(wings_, filter="url(#dropsm)"))
    body.append(group(crown_, filter="url(#dropsm)"))

    # --- the crest: a darker back plate first (the crest stands on it), then the crest itself
    crest = []
    back_plate = offset(densify(out_line, 5), -16)
    crest.append(path(poly(offset(back_plate, -3)), fill=metal.ink))
    crest += bevel_band(back_plate, offset(back_plate, 10), Metal(metal.light, metal.lo, metal.ink), "out")
    crest.append(path(poly(offset(back_plate, 10)), fill=metal.dark))
    widths = (14 * s, 24 * s + rank * 0.6, 9 * s)
    parts, field = frame(out_line, metal, widths=widths,
                         beads=(None if rank < 3 else int(40 + rank * 3)),
                         rivets=(6 if rank < 2 else None))
    crest += parts
    face_mid = offset(densify(out_line, 4), widths[0] + widths[1] * (0.72 if rank >= 3 else 0.5))
    if 2 <= rank:
        # twisted rope: short slanted cuts along the face
        rope_d, rope_l = [], []
        pts_ = face_mid
        for i in range(0, len(pts_) - 1, 2):
            p0, p1 = pts_[i], pts_[(i + 1) % len(pts_)]
            dx, dy = p1[0] - p0[0], p1[1] - p0[1]
            L = math.hypot(dx, dy) or 1
            nx, ny = -dy / L, dx / L
            a0 = (p0[0] + nx * 3.2 - dx * 0.6, p0[1] + ny * 3.2 - dy * 0.6)
            a1 = (p0[0] - nx * 3.2 + dx * 0.6, p0[1] - ny * 3.2 + dy * 0.6)
            rope_d.append(poly([a0, a1], close=False))
            rope_l.append(poly([(a0[0] + 1, a0[1] + 1), (a1[0] + 1, a1[1] + 1)], close=False))
        if rank < 3:
            crest.append(path(" ".join(rope_d), stroke=metal.ink, stroke_width="1.4", opacity="0.6"))
            crest.append(path(" ".join(rope_l), stroke=metal.spark, stroke_width="0.8", opacity="0.5"))
    elif rank == 1:
        crest.append(path(poly(face_mid), fill="none", stroke=metal.ink, stroke_width="1.2", opacity="0.55"))
        crest.append(path(poly(offset(face_mid, 1.3)), fill="none", stroke=metal.spark, stroke_width="0.7", opacity="0.45"))
    if tier == "Iron":
        # hammered: small dents catch light on one side and shadow on the other; a few scratches
        r = rng(31)
        defs.append(f'<clipPath id="frameonly"><path d="{poly(out_line)} {poly(field)}" clip-rule="evenodd"/></clipPath>')
        dents = []
        for _ in range(150):
            q = (r.uniform(x_l, x_r), r.uniform(y_t, y_b))
            rr = r.uniform(2.2, 5.5)
            dents.append(circle((q[0] - rr * 0.25, q[1] - rr * 0.25), rr, fill=metal.ink, opacity="0.28"))
            dents.append(circle((q[0] + rr * 0.2, q[1] + rr * 0.2), rr * 0.8, fill=metal.hi, opacity="0.2"))
        for _ in range(70):
            q = (r.uniform(x_l, x_r), r.uniform(y_t, y_b))
            dents.append(circle(q, r.uniform(0.8, 2.2), fill=r.choice(["#8A4A22", "#A0582A", "#6E3A1C"]), opacity=f"{r.uniform(0.3, 0.7):.2f}"))
        for _ in range(7):
            q = (r.uniform(x_l, x_r), r.uniform(y_t, y_b))
            a_ = r.uniform(0, math.pi)
            L = r.uniform(18, 46)
            dents.append(path(poly([q, (q[0] + L * math.cos(a_), q[1] + L * math.sin(a_))], close=False), stroke=metal.spark, stroke_width="0.7", opacity="0.5"))
        crest.append(group(dents, clip_path="url(#frameonly)"))
    field = chaikin(field, 2, 0.18)
    if rank >= 4 and tier != "Diamond":
        band_out = field
        band_in = chaikin(offset(field, 24), 1, 0.2)
        crest.append(path(poly(band_out) + " " + poly(band_in), fill=e["ink"], fill_rule="evenodd"))
        crest += meander_along(offset(band_out, 3), accent, height=18, unit=26)
        crest.append(path(poly(band_in), fill="none", stroke=accent.light, stroke_width="2"))
        field = offset(band_in, 2)
    else:
        crest.append(path(poly(offset(field, 6)), fill="none", stroke=metal.lo, stroke_width="2", opacity="0.6"))
    defs.append(radial("enamel", [(0, e["bright"], 1), (0.45, e["mid"], 1), (0.85, e["deep"], 1), (1, e["ink"], 1)], cx=0.5, cy=0.45, r=0.62, fx=0.45, fy=0.38))
    defs.append(f'<clipPath id="field"><path d="{poly(field)}"/></clipPath>')
    crest.append(path(poly(field), fill="url(#enamel)", filter="url(#grain)"))
    sc = scene(tier, field, e, accent if rank >= 7 else metal, g, defs)
    crest.append(group(sc, clip_path="url(#field)"))
    crest.append(group([path(poly(field), fill="none", stroke=e["ink"], stroke_width="34", opacity="0.85", filter="url(#soft)")], clip_path="url(#field)"))
    crest.append(path(poly(field), fill="none", stroke=metal.ink, stroke_width="1.6"))
    crest += heart(tier, accent if rank >= 6 else metal, g, s)
    if rank >= 2:
        for q in corners(sp["shape"], out_line):
            if q[1] > max(pp[1] for pp in out_line) - 4 and rank >= 3:
                continue   # the point carries the pendant instead
            crest += rosette(q, 11 + rank * 0.9, accent if rank >= 6 else metal, g if rank >= 4 else None)
    body.append(group(crest, filter="url(#drop)"))
    body.append(group(front, filter="url(#dropsm)"))
    # rim light on the frame's upper left, and a glint
    body.append(sparkle((x_l + (x_r - x_l) * 0.18, y_t + (y_b - y_t) * 0.1), 14 + rank, "#FFFFFF", 0.9 if rank else 0.5))
    return svg(SIZE, defs, body)


if __name__ == "__main__":
    out_dir = sys.argv[1] if len(sys.argv) > 1 else "/tmp/art/ranks"
    import os
    os.makedirs(out_dir, exist_ok=True)
    which = sys.argv[2].split(",") if len(sys.argv) > 2 else ORDER
    for t in which:
        with open(os.path.join(out_dir, f"{t.lower()}.svg"), "w") as f:
            f.write(emblem(t))
        print(t)
