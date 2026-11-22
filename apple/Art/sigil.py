"""Champion sigils: an abstract, layered medallion for each Champion.

Layers, back to front (each is planned on one scale, kit.scale(R, k)):
  halo and dust      the Champion's color as light around the piece
  blades             6 long and 6 short gold blades on hex angles; they break past the ring
  outer ring         bevelled gold with 60 beads
  meander band       a Greek key running round on dark enamel
  enamel field       the Champion's color, grain, an inner shadow
  rotor              engine-turned (guilloche) lines and the motif; the app turns this layer slowly
  bezel and gem      a notched gold bezel, eight prongs, a brilliant-cut gem in the Champion's color

The motif is chosen by the Champion's icon family; it is always abstract (geometry, not a
picture of the thing).
"""

import math

from kit import (GOLD, NAVY, PHI, blur_filter, circle, el, fmt, glow_filter, grain_filter, group,
                 linear, magic, path, polar, poly, radial, ring_path, rng, scale, svg)

SIZE = 1024
C = (SIZE / 2, SIZE / 2)
R = 300.0
LIGHT = -135.0  # light comes from the upper left


def tone(angle_deg, lo, hi):
    """How lit a surface facing angle_deg is: 0 (away from the light) to 1 (facing it)."""
    b = 0.5 + 0.5 * math.cos(math.radians(angle_deg - LIGHT))
    return lo + (hi - lo) * b


def mix(a, b, t):
    from kit import hex_rgb, rgb_hex
    ra, rb = hex_rgb(a), hex_rgb(b)
    return rgb_hex([ra[i] + (rb[i] - ra[i]) * t for i in range(3)])


def gold_at(t):
    """A gold tone from 0 (dark) to 1 (bright)."""
    stops = [GOLD["ink"], GOLD["dark"], GOLD["low"], GOLD["mid"], GOLD["light"], GOLD["hi"], GOLD["spark"]]
    t = max(0.0, min(1.0, t)) * (len(stops) - 1)
    i = min(int(t), len(stops) - 2)
    return mix(stops[i], stops[i + 1], t - i)


def reflect(a_deg):
    """How bright polished metal is at angle a_deg round a ring: a main glint toward the light,
    a weaker one opposite (the room behind you), dark bands between."""
    th = math.radians(a_deg - LIGHT)
    return 0.52 + 0.3 * math.cos(th) + 0.2 * math.cos(2 * th + 0.5)


def banded_ring(c, r_out, r_in, segments=240, lift=0.0, spread=1.0):
    """A ring of polished metal drawn as thin sectors, each lit by reflect()."""
    out = []
    step = 360 / segments
    for i in range(segments):
        a0, a1 = i * step - 0.15, (i + 1) * step + 0.15
        t = 0.5 + (reflect((a0 + a1) / 2) - 0.5) * spread + lift
        col = gold_at(t)
        pts = [polar(c, r_out, a0), polar(c, r_out, a1), polar(c, r_in, a1), polar(c, r_in, a0)]
        out.append(path(poly(pts), fill=col, stroke=col, stroke_width="0.5"))
    return out


def shadow_filter(id_, blur, dx, dy, opacity):
    return (f'<filter id="{id_}" x="-30%" y="-30%" width="160%" height="160%">'
            f'<feGaussianBlur in="SourceAlpha" stdDeviation="{blur}" result="b"/>'
            f'<feOffset in="b" dx="{dx}" dy="{dy}" result="o"/>'
            f'<feComponentTransfer in="o" result="s"><feFuncA type="linear" slope="{opacity}"/></feComponentTransfer>'
            f'<feMerge><feMergeNode in="s"/><feMergeNode in="SourceGraphic"/></feMerge></filter>')


# --- Layers ---------------------------------------------------------------------------------

def halo(m, defs):
    defs.append(radial("halo", [(0, m["bright"], 0.42), (0.35, m["mid"], 0.22), (0.7, m["deep"], 0.08), (1, m["deep"], 0)]))
    out = [circle(C, scale(R, -2) + 40, fill="url(#halo)")]
    r = rng(7)
    dots = []
    for _ in range(140):
        rr = r.uniform(scale(R, 0) + 20, scale(R, -2) + 20)
        a = r.uniform(0, 360)
        p = polar(C, rr, a)
        size = r.choice([0.8, 1.0, 1.2, 1.6, 2.2])
        op = r.uniform(0.15, 0.7) * (1 - (rr - R) / (scale(R, -2) - R + 40))
        dots.append(circle(p, size, fill=m["pale"], opacity=f"{max(0.05, op):.2f}"))
    out.append(group(dots))
    return out


def blade(angle, r_tip, r_shoulder, half_w, r_base, inset_gem, m, defs, uid):
    """A straight ray: two polished facets, a ridge, two engraved flutes, a gem inlay."""
    d = math.degrees(half_w / r_shoulder)
    base = polar(C, r_base, angle)
    left = polar(C, r_shoulder, angle - d)
    right = polar(C, r_shoulder, angle + d)
    tip = polar(C, r_tip, angle)
    lt = tone(angle - 90, 0.2, 0.98)
    rt = tone(angle + 90, 0.2, 0.98)
    out = []
    for side, pts, t in (("l", [base, left, tip], lt), ("r", [base, tip, right], rt)):
        gid = f"bl{uid}{side}"
        x1, y1 = polar(C, r_shoulder, angle)
        x2, y2 = tip
        # polished: bands of light and dark run along the ray
        defs.append(linear(gid, [(0, gold_at(t - 0.45), 1), (0.18, gold_at(t + 0.05), 1), (0.38, gold_at(t - 0.18), 1),
                                 (0.62, gold_at(t + 0.12), 1), (0.85, gold_at(t - 0.05), 1), (1, gold_at(t + 0.2), 1)],
                           x1=f"{x1:.1f}", y1=f"{y1:.1f}", x2=f"{x2:.1f}", y2=f"{y2:.1f}", units="userSpaceOnUse"))
        out.append(path(poly(pts), fill=f"url(#{gid})"))
    out.append(path(poly([base, left, tip, right]), fill="none", stroke=GOLD["ink"], stroke_width="1.5", stroke_linejoin="miter"))
    out.append(path(poly([polar(C, r_shoulder, angle), tip], close=False), stroke=GOLD["spark"], stroke_width="1.4", opacity="0.85"))
    for s in (-1, 1):
        a_in = polar(C, r_shoulder + 10, angle + s * d * 0.5)
        b_in = polar(C, r_tip - (r_tip - r_shoulder) * 0.3, angle + s * d * 0.1)
        out.append(path(poly([a_in, b_in], close=False), stroke=GOLD["ink"], stroke_width="1.2", opacity="0.55"))
        out.append(path(poly([(a_in[0] + 0.8, a_in[1] + 0.8), (b_in[0] + 0.8, b_in[1] + 0.8)], close=False), stroke=GOLD["spark"], stroke_width="0.6", opacity="0.45"))
    if inset_gem:
        g_c = polar(C, r_shoulder + (r_tip - r_shoulder) * 0.2, angle)
        gw, gh = half_w * 0.42, half_w * 0.75
        ga = math.radians(angle)
        def rot(x, y):
            return (g_c[0] + x * math.cos(ga) - y * math.sin(ga), g_c[1] + x * math.sin(ga) + y * math.cos(ga))
        setting = [rot(gh + 3, 0), rot(0, gw + 3), rot(-gh - 3, 0), rot(0, -gw - 3)]
        out.append(path(poly(setting), fill=GOLD["ink"], opacity="0.8"))
        gem = [rot(gh, 0), rot(0, gw), rot(-gh, 0), rot(0, -gw)]
        out.append(path(poly(gem), fill=m["mid"]))
        out.append(path(poly([rot(gh, 0), rot(0, -gw), rot(-gh, 0)]), fill=m["bright"]))
        out.append(path(poly([rot(gh * 0.5, -gw * 0.2), rot(0, -gw * 0.7), rot(-gh * 0.3, -gw * 0.25)]), fill=m["spark"], opacity="0.85"))
    return out

def petal_ray(angle, r_base, r_tip, w0, m, uid):
    """A broad petal ray: a lens of gold with two facets lit apart, banded like polished
    metal, an engraved line inside its edge and a bead at its root."""
    n = 30
    left, right, spine = [], [], []
    for i in range(n + 1):
        t = i / n
        r = r_base + (r_tip - r_base) * t
        w = w0 * math.sin(math.pi * min(1.0, 0.18 + t * 0.92)) ** 0.85 * (1 - t) ** 0.35
        left.append(polar(C, r, angle - math.degrees(w / 2 / r)))
        right.append(polar(C, r, angle + math.degrees(w / 2 / r)))
        spine.append(polar(C, r, angle))
    out = []
    for i in range(n):
        band = 0.12 * math.sin(i / n * math.pi * 3.2)
        lt = tone(angle - 90, 0.18, 1.0) + band
        rt = tone(angle + 90, 0.18, 1.0) + band
        out.append(path(poly([left[i], left[i + 1], spine[i + 1], spine[i]]), fill=gold_at(lt), stroke=gold_at(lt), stroke_width="0.5"))
        out.append(path(poly([spine[i], spine[i + 1], right[i + 1], right[i]]), fill=gold_at(rt), stroke=gold_at(rt), stroke_width="0.5"))
    out.append(path(poly(left + list(reversed(right))), fill="none", stroke=GOLD["ink"], stroke_width="1.4"))
    inner_l = [polar(C, r_base + (r_tip - r_base) * (i / n), angle - math.degrees(0.62 * (w0 * math.sin(math.pi * min(1.0, 0.18 + i / n * 0.92)) ** 0.85 * (1 - i / n) ** 0.35) / 2 / (r_base + (r_tip - r_base) * (i / n)))) for i in range(4, n - 3)]
    inner_r = [polar(C, r_base + (r_tip - r_base) * (i / n), angle + math.degrees(0.62 * (w0 * math.sin(math.pi * min(1.0, 0.18 + i / n * 0.92)) ** 0.85 * (1 - i / n) ** 0.35) / 2 / (r_base + (r_tip - r_base) * (i / n)))) for i in range(4, n - 3)]
    out.append(path(poly(inner_l + list(reversed(inner_r))), fill="none", stroke=GOLD["ink"], stroke_width="0.9", opacity="0.55"))
    out.append(path(poly(spine[3:-2], close=False), stroke=GOLD["spark"], stroke_width="1", opacity="0.7"))
    tipgem = polar(C, r_base + (r_tip - r_base) * 0.58, angle)
    out.append(circle((tipgem[0] + 0.8, tipgem[1] + 1.2), 5.2, fill=GOLD["ink"], opacity="0.7"))
    out.append(circle(tipgem, 4.6, fill=m["bright"], stroke=GOLD["ink"], stroke_width="0.8"))
    out.append(circle((tipgem[0] - 1.4, tipgem[1] - 1.5), 1.5, fill="#FFFFFF", opacity="0.9"))
    return out

def blades(m, defs):
    """Sunrise: a fan of rays above the medallion, straight faceted rays and flame rays in
    turn, longest at the top."""
    out = []
    rays = []
    for k in range(-5, 6):
        a = -90 + 15 * k
        rays.append((abs(k), a))
    # draw the short ones first so the long ones sit on top
    for depth, a in sorted(rays, key=lambda x: -x[0]):
        if depth % 2 == 1:
            tip = {1: 430, 3: 392, 5: 352}[depth]
            out += petal_ray(a, R * 0.94, tip, 44 - depth * 3, m, f"f{depth}{a}")
        else:
            tip = {0: scale(R, -2), 2: 440, 4: 392}[depth]
            out += blade(a, tip, R * 0.97, scale(R, 9.4) - depth * 1.4, scale(R, 1), depth <= 2, m, defs, f"m{depth}{int(a)}")
    # Shards between the rays: the piece is bigger than its frame.
    for k in range(-5, 5):
        a = -90 + 15 * k + 7.5
        depth = min(abs(k), abs(k + 1))
        p = polar(C, 470 - depth * 22, a)
        s = 6.5 - depth * 0.6
        ga = math.radians(a)
        pts = [(p[0] + s * 1.9 * math.cos(ga), p[1] + s * 1.9 * math.sin(ga)),
               (p[0] - s * 0.6 * math.sin(ga), p[1] + s * 0.6 * math.cos(ga)),
               (p[0] - s * 1.2 * math.cos(ga), p[1] - s * 1.2 * math.sin(ga)),
               (p[0] + s * 0.6 * math.sin(ga), p[1] - s * 0.6 * math.cos(ga))]
        out.append(path(poly(pts), fill=gold_at(tone(a, 0.35, 1.0)), stroke=GOLD["ink"], stroke_width="0.8"))
    return out


def leaf(base, angle, length, width, lit_bias=0.0):
    """A laurel leaf about three times as long as it is wide: two halves either side of a
    midrib, each lit by the way it faces, with a fine vein and a dark edge."""
    ga = math.radians(angle)
    def at(u, v):  # u along the leaf, v across it
        return (base[0] + u * math.cos(ga) - v * math.sin(ga), base[1] + u * math.sin(ga) + v * math.cos(ga))
    tip = at(length, 0)
    l1, l2 = at(length * 0.22, -width * 1.05), at(length * 0.7, -width * 0.95)
    r1, r2 = at(length * 0.22, width * 1.05), at(length * 0.7, width * 0.95)
    left_t = tone(angle - 90, 0.15, 1.0) + lit_bias
    right_t = tone(angle + 90, 0.15, 1.0) + lit_bias
    left = f"M{fmt(base)} C{fmt(l1)} {fmt(l2)} {fmt(tip)} L{fmt(base)} Z"
    right = f"M{fmt(base)} C{fmt(r1)} {fmt(r2)} {fmt(tip)} L{fmt(base)} Z"
    whole = f"M{fmt(base)} C{fmt(l1)} {fmt(l2)} {fmt(tip)} C{fmt(r2)} {fmt(r1)} {fmt(base)} Z"
    return [path(left, fill=gold_at(left_t)),
            path(right, fill=gold_at(right_t)),
            path(whole, fill="none", stroke=GOLD["ink"], stroke_width="1.1"),
            path(f"M{fmt(at(length * 0.06, 0))} Q{fmt(at(length * 0.5, width * 0.12))} {fmt(at(length * 0.9, 0))}",
                 fill="none", stroke=GOLD["spark"], stroke_width="0.9", opacity=f"{0.75 + lit_bias:.2f}")]

def laurel(m, defs):
    """A Greek laurel wreath round the lower half: two branches meet under the medallion at a
    gem clasp. Leaves grow in pairs pointing toward the branch tips, one inward and one outward,
    fuller near the clasp and smaller toward the tips; berries sit between."""
    r_branch = R + 30
    out_back, out_front, berries = [], [], []
    for side in (1, -1):
        start, span = 90 + side * 11, 90
        stem = [polar(C, r_branch, start + side * span * i / 60) for i in range(61)]
        out_back.append(path(poly(stem, close=False), fill="none", stroke=GOLD["ink"], stroke_width="5.5"))
        out_back.append(path(poly(stem, close=False), fill="none", stroke=GOLD["low"], stroke_width="3.2"))
        pairs = 12
        for i in range(pairs):
            f = i / (pairs - 1)
            a = start + side * span * (0.02 + 0.95 * f)
            heading = a + side * 90              # the way the branch grows
            length = 60 - 26 * f + (4 if i % 2 else 0)
            width = (20 - 8 * f) / 2
            b = polar(C, r_branch, a)
            out_back += leaf(b, heading - side * 36, length * 0.9, width * 0.95, lit_bias=-0.12)
            out_front += leaf(b, heading + side * 34, length, width)
            if i % 2 == 1 and i < pairs - 1:
                bp = polar(C, r_branch + 22 - 6 * f, a + side * 4)
                berries.append(circle((bp[0] + 1, bp[1] + 1.4), 5.6 - 1.6 * f, fill=GOLD["ink"], opacity="0.7"))
                berries.append(circle(bp, 5 - 1.5 * f, fill="url(#bead)"))
        # the branch ends in a small closed bud
        tip_a = start + side * span
        out_front += leaf(polar(C, r_branch, tip_a), tip_a + side * 90, 26, 5)
    out = out_back + out_front + berries
    # The clasp: a gem in a gold lozenge where the branches meet.
    cp = polar(C, r_branch + 2, 90)
    lz = [(cp[0], cp[1] - 28), (cp[0] + 21, cp[1]), (cp[0], cp[1] + 28), (cp[0] - 21, cp[1])]
    out.append(path(poly([(x + 1.5, y + 2) for x, y in lz]), fill=GOLD["ink"], opacity="0.7"))
    out.append(path(poly(lz), fill=gold_at(0.55), stroke=GOLD["ink"], stroke_width="1.3"))
    out.append(path(poly([lz[0], lz[1], cp]), fill=gold_at(0.95)))
    out.append(path(poly([lz[3], lz[0], cp]), fill=gold_at(0.78)))
    out.append(path(poly([lz[2], lz[3], cp]), fill=gold_at(0.38)))
    g = [(cp[0], cp[1] - 15), (cp[0] + 11, cp[1]), (cp[0], cp[1] + 15), (cp[0] - 11, cp[1])]
    out.append(path(poly(g), fill=m["mid"], stroke=GOLD["ink"], stroke_width="1"))
    out.append(path(poly([g[0], g[1], g[3]]), fill=m["bright"]))
    out.append(path(poly([(cp[0], cp[1] - 11), (cp[0] + 4.5, cp[1] - 3), (cp[0] - 4.5, cp[1] - 3)]), fill="#FFFFFF", opacity="0.85"))
    return out

def construction(m, defs):
    """The hidden geometry, shown faintly: the circles of the radius scale and the fan's
    guide lines, plus the ticks of a dial just outside the ring."""
    out = []
    for k, op in ((-2, 0.16), (-1, 0.2), (-0.5, 0.12)):
        out.append(circle(C, scale(R, k), fill="none", stroke=GOLD["mid"], stroke_width="0.8", opacity=f"{op}", stroke_dasharray="1.5 6"))
    guides = [poly([C, polar(C, scale(R, -2) + 30, -90 + 15 * k)], close=False) for k in range(-6, 7)]
    out.append(path(" ".join(guides), stroke=GOLD["mid"], stroke_width="0.6", opacity="0.1"))
    ticks = []
    for i in range(120):
        a = i * 3
        long = i % 5 == 0
        ticks.append(poly([polar(C, R + 6, a), polar(C, R + (19 if long else 12), a)], close=False))
    out.append(path(" ".join(ticks), stroke=GOLD["low"], stroke_width="1.1", opacity="0.85"))
    out.append(path(" ".join(ticks[::5]), stroke=GOLD["hi"], stroke_width="0.7", opacity="0.6"))
    return out

def outer_ring(m, defs):
    r_out, r_in = R, R * 0.9
    defs.append(radial("bevelring", [(0, "#000000", 0), (0.895, "#000000", 0.35), (0.93, "#FFFFFF", 0.0), (0.985, "#FFFFFF", 0.22), (1, "#FFFFFF", 0.0)]))
    defs.append(linear("rimlight", [(0, "#FFFFFF", 0.95), (0.42, "#FFFFFF", 0.0), (1, "#FFFFFF", 0)], x1=0.1, y1=0.1, x2=0.75, y2=0.75))
    defs.append(linear("rimshade", [(0, "#000000", 0), (0.55, "#000000", 0), (1, "#000000", 0.6)], x1=0.1, y1=0.1, x2=0.9, y2=0.9))
    out = banded_ring(C, r_out, r_in)
    out.append(path(ring_path(C, r_out, r_in), fill="url(#bevelring)", fill_rule="evenodd"))
    for r in (r_out - 6.5, r_in + 6.5):
        out.append(circle(C, r, fill="none", stroke=GOLD["ink"], stroke_width="1.3", opacity="0.6"))
        out.append(circle(C, r + 1.3, fill="none", stroke=GOLD["spark"], stroke_width="0.8", opacity="0.4"))
    out.append(circle(C, r_out - 0.8, fill="none", stroke="url(#rimlight)", stroke_width="2.6"))
    out.append(circle(C, r_out - 0.8, fill="none", stroke="url(#rimshade)", stroke_width="2.6"))
    out.append(circle(C, r_out + 0.6, fill="none", stroke=GOLD["ink"], stroke_width="1.4"))
    out.append(circle(C, r_in + 0.6, fill="none", stroke=GOLD["ink"], stroke_width="1.8"))
    defs.append(radial("bead", [(0, GOLD["spark"], 1), (0.22, GOLD["hi"], 1), (0.55, GOLD["mid"], 1), (0.82, GOLD["low"], 1), (1, GOLD["ink"], 1)],
                       cx=0.5, cy=0.5, r=0.5, fx=0.34, fy=0.3))
    r_b = (r_out + r_in) / 2
    bead = scale(R, 15.5)
    beads = []
    for i in range(60):
        p = polar(C, r_b, i * 6 + 3)
        beads.append(circle((p[0] + 1.2, p[1] + 1.6), bead + 0.6, fill=GOLD["ink"], opacity="0.7"))
        beads.append(circle(p, bead, fill="url(#bead)"))
    out.append(group(beads))
    return out

def meander(m, defs):
    """A Greek key on dark enamel, between the ring and the field."""
    r_out, r_in = R * 0.88, R * 0.8
    out = [path(ring_path(C, r_out, r_in), fill=NAVY["abyss"], fill_rule="evenodd")]
    defs.append(radial("bandshade", [(0, m["deep"], 0.0), (0.86, m["deep"], 0.0), (0.93, m["deep"], 0.55), (1, m["abyss"], 0.0)]))
    out.append(path(ring_path(C, r_out, r_in), fill="url(#bandshade)", fill_rule="evenodd"))
    units = 40
    u = 360 / units
    h = r_out - r_in
    def at(x, y):  # x along the band (0..1 per unit), y across it (0 inner, 1 outer)
        return (x, r_in + h * y)
    cell = [at(0, 0.16), at(0, 0.84), at(0.72, 0.84), at(0.72, 0.34), at(0.3, 0.34), at(0.3, 0.6), at(0.5, 0.6)]
    lines = []
    for k in range(units):
        pts = []
        for (x, rr) in cell:
            pts.append(polar(C, rr, -90 + (k + x) * u))
        lines.append(poly(pts, close=False))
        # the base rail that runs on to the next unit
        lines.append(poly([polar(C, r_in + h * 0.16, -90 + k * u + s * u / 8) for s in range(9)], close=False))
    d = " ".join(lines)
    out.append(path(d, fill="none", stroke=GOLD["ink"], stroke_width="4.6", stroke_linejoin="miter", stroke_linecap="square", opacity="0.9"))
    out.append(path(d, fill="none", stroke=GOLD["mid"], stroke_width="2.8", stroke_linejoin="miter", stroke_linecap="square"))
    out.append(path(d, fill="none", stroke=GOLD["hi"], stroke_width="0.9", stroke_linejoin="miter", opacity="0.6"))
    for r in (r_out, r_in):
        out.append(circle(C, r, fill="none", stroke=GOLD["mid"], stroke_width="2"))
        out.append(circle(C, r, fill="none", stroke=GOLD["spark"], stroke_width="0.6", opacity="0.5"))
    return out


def enamel(m, defs):
    r = scale(R, 1)
    defs.append(radial("enamel", [(0, m["pale"], 1), (0.18, m["bright"], 1), (0.48, m["mid"], 1), (0.8, m["deep"], 1), (1, m["abyss"], 1)],
                       cx=0.5, cy=0.5, r=0.5, fx=0.42, fy=0.36))
    defs.append(radial("innershadow", [(0, m["abyss"], 0), (0.8, m["abyss"], 0), (0.95, m["abyss"], 0.55), (1, NAVY["ink"], 0.85)]))
    defs.append(grain_filter("grain", freq=0.9, opacity=0.09, seed=11))
    return [circle(C, r, fill="url(#enamel)", filter="url(#grain)"),
            circle(C, r, fill="url(#innershadow)")]

def guilloche(m):
    """Engine-turned lines, like a watch dial: a woven band near the edge and a rose inside."""
    out = []
    # The woven band: 48 wavy rings, each a little out of phase.
    r0, amp = scale(R, 1) - 20, 9
    lines = []
    for j in range(48):
        ph = j * 2 * math.pi / 48
        pts = [polar(C, r0 + amp * math.sin(18 * math.radians(t) + ph), t) for t in range(0, 360, 2)]
        lines.append(poly(pts))
    out.append(path(" ".join(lines), fill="none", stroke=m["bright"], stroke_width="0.55", opacity="0.4"))
    # The rose: a hypotrochoid with 12 petals, drawn as 3 turned copies.
    Rr, rr, dd = 12.0, 5.0, 5.0
    pts0 = []
    for i in range(0, 1801):
        t = math.radians(i * 0.4) * 5
        x = (Rr - rr) * math.cos(t) + dd * math.cos((Rr - rr) / rr * t)
        y = (Rr - rr) * math.sin(t) - dd * math.sin((Rr - rr) / rr * t)
        pts0.append((x, y))
    peak = max(math.hypot(x, y) for x, y in pts0)
    roses = []
    for k in range(3):
        ang = math.radians(k * 10)
        s = (scale(R, 2) - 6) / peak
        pts = [(C[0] + s * (x * math.cos(ang) - y * math.sin(ang)), C[1] + s * (x * math.sin(ang) + y * math.cos(ang))) for x, y in pts0]
        roses.append(poly(pts, close=False))
    out.append(path(" ".join(roses), fill="none", stroke=m["spark"], stroke_width="0.6", opacity="0.2"))
    # Fine rings: the lathe marks.
    rings = [circle(C, scale(R, 1) - 36 - 3.2 * i, fill="none", stroke=m["spark"], stroke_width="0.5", opacity="0.12") for i in range(6)]
    out += rings
    return out


def motif_mind(m, defs):
    """Mind: three layers of nodes. Each node fans out to the three nearest nodes one layer
    out, so the links weave a regular lattice (a network seen from above)."""
    defs.append(glow_filter("linkglow", 3, 1.3))
    defs.append(glow_filter("nodeglow", 4.5, 1.5))
    layers = [(scale(R, 2), 24, 0.0), (scale(R, 3), 12, 0.0), (scale(R, 4), 6, 0.0)]
    angs = [[-90 + off + i * 360 / n for i in range(n)] for r, n, off in layers]
    pts = [[polar(C, layers[L][0], a) for a in angs[L]] for L in range(3)]
    links = []
    for L in (1, 2):
        r_in, n_in, _ = layers[L]
        r_out, n_out, _ = layers[L - 1]
        ratio = n_out // n_in
        for i in range(n_in):
            for d in (-1, 0, 1):
                j = (i * ratio + d) % n_out
                a, b = angs[L][i], angs[L - 1][j]
                mid = a + ((b - a + 180) % 360 - 180) / 2
                ctrl = polar(C, (r_in + r_out) / 2 + (4 if d == 0 else -3), mid)
                links.append(f"M{fmt(pts[L][i])} Q{fmt(ctrl)} {fmt(pts[L - 1][j])}")
    # the outer layer is joined round by gentle scallops
    for j in range(24):
        a, b = angs[0][j], angs[0][(j + 1) % 24]
        ctrl = polar(C, layers[0][0] + 9, a + 7.5)
        links.append(f"M{fmt(pts[0][j])} Q{fmt(ctrl)} {fmt(pts[0][(j + 1) % 24])}")
    # the inner layer reaches the bezel
    for i, a in enumerate(angs[2]):
        links.append(f"M{fmt(pts[2][i])} L{fmt(polar(C, scale(R, 5) + 3, a))}")
    out = [path(" ".join(links), fill="none", stroke=m["bright"], stroke_width="1.8", opacity="0.85", filter="url(#linkglow)"),
           path(" ".join(links), fill="none", stroke=m["spark"], stroke_width="0.65", opacity="0.9")]
    sizes = [5.2, 7.4, 10.5]
    nodes = []
    for L in range(3):
        for i, p in enumerate(pts[L]):
            ga = math.radians(angs[L][i])
            s = sizes[L]
            def rot(x, y, p=p, ga=ga):
                return (p[0] + x * math.cos(ga) - y * math.sin(ga), p[1] + x * math.sin(ga) + y * math.cos(ga))
            outer = [rot(s * 1.25, 0), rot(0, s * 0.8), rot(-s * 1.25, 0), rot(0, -s * 0.8)]
            nodes.append(path(poly([(x + 1, y + 1.2) for x, y in outer]), fill=m["abyss"], opacity="0.7"))
            nodes.append(path(poly(outer), fill=m["mid"]))
            nodes.append(path(poly([rot(s * 1.25, 0), rot(0, -s * 0.8), rot(-s * 1.25, 0)]), fill=m["bright"]))
            nodes.append(path(poly([rot(s * 0.45, -s * 0.12), rot(0, -s * 0.62), rot(-s * 0.55, -s * 0.12)]), fill="#FFFFFF", opacity="0.85"))
            if L == 2:
                nodes.append(circle(p, s + 6.5, fill="none", stroke=m["spark"], stroke_width="1", opacity="0.6"))
    out.append(group(nodes, filter="url(#nodeglow)"))
    return out

def bezel_and_gem(m, defs):
    r_out, r_in = scale(R, 5), scale(R, 6) + 2
    out = banded_ring(C, r_out, r_in, segments=180, spread=1.15)
    out.append(path(ring_path(C, r_out, r_in), fill="url(#bevelring)", fill_rule="evenodd"))
    notches = [poly([polar(C, r_in + 3, i * 10), polar(C, r_out - 3, i * 10)], close=False) for i in range(36)]
    out.append(path(" ".join(notches), stroke=GOLD["ink"], stroke_width="1.1", opacity="0.45"))
    out.append(circle(C, r_out - 0.6, fill="none", stroke="url(#rimlight)", stroke_width="1.8"))
    out.append(circle(C, r_out + 0.5, fill="none", stroke=GOLD["ink"], stroke_width="1.4"))
    out.append(circle(C, r_in, fill="none", stroke=GOLD["ink"], stroke_width="1.6"))
    # The gem: a brilliant cut seen from above, lit from the upper left; it fills the bezel.
    g_out, g_tab = r_in - 6, scale(R, 8) - 4
    O = [polar(C, g_out, 22.5 + 45 * k) for k in range(8)]
    T = [polar(C, g_tab, 45 * k) for k in range(8)]
    out.append(circle(C, r_in - 1, fill=NAVY["ink"]))
    # milgrain: a row of tiny beads holds the gem's edge
    defs.append(radial("milgrain", [(0, GOLD["spark"], 1), (0.5, GOLD["mid"], 1), (1, GOLD["dark"], 1)], fx=0.35, fy=0.3))
    for i in range(44):
        out.append(circle(polar(C, r_in - 3.2, i * 360 / 44), 2.3, fill="url(#milgrain)"))
    facets = []
    for k in range(8):
        star = [T[k], O[k], T[(k + 1) % 8]]
        kite = [O[k - 1], T[k], O[k]]
        a_star, a_kite = 22.5 + 45 * k, 45 * k
        facets.append(path(poly(star), fill=mix(m["deep"], m["pale"], tone(a_star, 0.0, 1.0) ** 1.6)))
        facets.append(path(poly(kite), fill=mix(m["abyss"], m["bright"], tone(a_kite + 180, 0.15, 1.0) ** 1.1)))
    out.append(group(facets))
    defs.append(linear("table", [(0, m["spark"], 1), (0.45, m["bright"], 1), (1, m["mid"], 1)], x1=0.15, y1=0.1, x2=0.85, y2=0.95))
    out.append(path(poly(T), fill="url(#table)"))
    # the pavilion seen through the table: a star of darker lines
    inner = [polar(C, g_tab * 0.55, 22.5 + 45 * k) for k in range(8)]
    out.append(path(" ".join(poly([C, inner[k]], close=False) for k in range(8)) + " " + poly(inner), fill="none", stroke=m["deep"], stroke_width="0.9", opacity="0.5"))
    edges = [poly([T[k], O[k], T[(k + 1) % 8]], close=False) for k in range(8)]
    out.append(path(" ".join(edges) + " " + poly(T) + " " + poly(O), fill="none", stroke=m["spark"], stroke_width="0.9", opacity="0.6"))
    # fire: a few small flecks of colour inside the stone
    r = rng(5)
    for _ in range(7):
        q = polar(C, r.uniform(6, g_tab * 0.9), r.uniform(0, 360))
        out.append(circle(q, r.uniform(0.8, 1.8), fill=r.choice(["#FFFFFF", m["spark"], "#FFE9B0"]), opacity=f"{r.uniform(0.5, 0.95):.2f}"))
    # a crisp highlight on the upper-left facets and a star of light
    out.append(path(poly([polar(C, g_tab * 0.92, -160), polar(C, g_out * 0.94, -150), polar(C, g_out * 0.9, -118), polar(C, g_tab * 0.82, -112)]),
                    fill="#FFFFFF", opacity="0.6"))
    out.append(sparkle(polar(C, g_tab * 0.7, -128), 16, "#FFFFFF", 0.95))
    # four claws on the diagonals
    for k in range(4):
        a = -135 + 90 * k
        base = polar(C, r_in + 3, a)
        tip = polar(C, g_out - 5, a)
        ga = math.radians(a)
        nx, ny = -math.sin(ga), math.cos(ga)
        out.append(path(poly([base, tip], close=False), stroke=GOLD["ink"], stroke_width="4.2", stroke_linecap="round"))
        out.append(path(poly([base, tip], close=False), stroke=gold_at(tone(a, 0.45, 1.0)), stroke_width="2.4", stroke_linecap="round"))
        out.append(circle((tip[0] + 0.8, tip[1] + 1.1), 3.8, fill=NAVY["ink"], opacity="0.6"))
        out.append(circle(tip, 3.4, fill="url(#bead)"))
    return out

def sparkle(p, s, color, op):
    """A four-point star of light."""
    x, y = p
    k = s * 0.16
    d = (f"M{x:.1f},{y - s:.1f} Q{x + k:.1f},{y - k:.1f} {x + s:.1f},{y:.1f} Q{x + k:.1f},{y + k:.1f} {x:.1f},{y + s:.1f} "
         f"Q{x - k:.1f},{y + k:.1f} {x - s:.1f},{y:.1f} Q{x - k:.1f},{y - k:.1f} {x:.1f},{y - s:.1f} Z")
    return path(d, fill=color, opacity=f"{op}")


def front_light(m, defs):
    out = []
    for p, s in ((polar(C, R * 0.95, -128), 18), (polar(C, scale(R, -2) - 4, -90), 16), (polar(C, R * 0.95, -60), 9), (polar(C, 436, -120), 10), (polar(C, R + 40, 150), 8)):
        out.append(sparkle(p, s, GOLD["spark"], 0.9))
    return out


MOTIFS = {"mind": motif_mind}
FAMILY = {"brain": "mind", "cpu": "mind", "code": "mind", "flask": "mind", "language": "mind"}


def build(color, icon, layers=("base", "rotor", "front")):
    """The whole sigil, or some of its layers:
    base   halo, metal behind the field, the enamel field (static)
    rotor  the engine-turned lines and the motif (the app turns it slowly)
    front  the bezel, the gem and the points of light
    mask   the metal and the gem as white shapes: where the app's sheen may shine"""
    m = magic(color)
    defs = [shadow_filter("drop", 7, 0, 6, 0.75), shadow_filter("dropsm", 4, 0, 4, 0.7)]
    ring = outer_ring(m, defs)   # defines the bead gradient the laurel and claws use
    metal = [group(blades(m, defs), filter="url(#dropsm)"), group(laurel(m, defs), filter="url(#dropsm)"),
             group(ring, filter="url(#drop)")] + meander(m, defs)
    base = halo(m, defs) + construction(m, defs) + metal + enamel(m, defs)
    motif = MOTIFS.get(FAMILY.get(icon, "mind"), motif_mind)
    rotor = guilloche(m) + motif(m, defs)
    gem = bezel_and_gem(m, defs)
    front = [group(gem, filter="url(#drop)")] + front_light(m, defs)
    body = []
    if "base" in layers:
        body += base
    if "rotor" in layers:
        body += rotor
    if "front" in layers:
        body += front
    if "mask" in layers:
        defs.append('<filter id="white"><feColorMatrix type="matrix" values="0 0 0 0 1  0 0 0 0 1  0 0 0 0 1  0 0 0 1 0"/></filter>')
        body += [group(metal + gem, filter="url(#white)")]
    return svg(SIZE, defs, body)

if __name__ == "__main__":
    import sys
    out = sys.argv[1] if len(sys.argv) > 1 else "/tmp/sigil.svg"
    which = tuple(sys.argv[2].split(",")) if len(sys.argv) > 2 else ("base", "rotor", "front")
    with open(out, "w") as f:
        f.write(build("#3987E5", "brain", which))
    print(out)
