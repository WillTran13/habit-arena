"""Shared drawing for metal art: light, metal ramps, bevelled frames, faceted shapes along a
spine (feathers, horns, crown points, leaves), gems, beads and sparkles.

Light comes from the upper left. A surface's brightness is how much it faces that light.
"""

import math

from kit import circle, fmt, hex_rgb, oklch, fit, path, poly, rgb_hex

LIGHT = -135.0


def tone(angle_deg, lo=0.0, hi=1.0):
    b = 0.5 + 0.5 * math.cos(math.radians(angle_deg - LIGHT))
    return lo + (hi - lo) * b


def mix(a, b, t):
    ra, rb = hex_rgb(a), hex_rgb(b)
    t = max(0.0, min(1.0, t))
    return rgb_hex([ra[i] + (rb[i] - ra[i]) * t for i in range(3)])


def darken(c, k):
    return mix(c, "#000000", k)


def lighten(c, k):
    return mix(c, "#FFFFFF", k)


class Metal:
    """A metal as a ramp from ink (deep shadow) to spark (the brightest glint)."""

    def __init__(self, hi, mid, lo):
        self.ink = darken(lo, 0.55)
        self.dark = darken(lo, 0.2)
        self.lo = lo
        self.mid = mid
        self.light = mix(mid, hi, 0.55)
        self.hi = hi
        self.spark = lighten(hi, 0.55)
        self.stops = [self.ink, self.dark, self.lo, self.mid, self.light, self.hi, self.spark]

    def at(self, t):
        t = max(0.0, min(1.0, t)) * (len(self.stops) - 1)
        i = min(int(t), len(self.stops) - 2)
        return mix(self.stops[i], self.stops[i + 1], t - i)


GOLDM = Metal("#FDEFC6", "#D3AF63", "#7A5B26")


def reflect(a_deg):
    """Polished metal round a ring: a main glint toward the light, a weaker one opposite."""
    th = math.radians(a_deg - LIGHT)
    return 0.52 + 0.3 * math.cos(th) + 0.2 * math.cos(2 * th + 0.5)


# --- Geometry -----------------------------------------------------------------------------

def bez(p0, p1, p2, p3, n=40):
    out = []
    for i in range(n + 1):
        t = i / n
        a = (1 - t) ** 3
        b = 3 * (1 - t) ** 2 * t
        c = 3 * (1 - t) * t ** 2
        d = t ** 3
        out.append((a * p0[0] + b * p1[0] + c * p2[0] + d * p3[0], a * p0[1] + b * p1[1] + c * p2[1] + d * p3[1]))
    return out


def resample(pts, n):
    """n points evenly spaced along an open polyline."""
    lens = [0.0]
    for i in range(1, len(pts)):
        lens.append(lens[-1] + math.dist(pts[i - 1], pts[i]))
    total = lens[-1]
    out = []
    j = 0
    for k in range(n):
        s = total * k / (n - 1)
        while j < len(lens) - 2 and lens[j + 1] < s:
            j += 1
        seg = lens[j + 1] - lens[j] or 1
        t = (s - lens[j]) / seg
        out.append((pts[j][0] + (pts[j + 1][0] - pts[j][0]) * t, pts[j][1] + (pts[j + 1][1] - pts[j][1]) * t))
    return out


def densify(closed, step=6.0):
    """A closed polygon with extra points on each edge (corners kept)."""
    out = []
    for i in range(len(closed)):
        a, b = closed[i], closed[(i + 1) % len(closed)]
        n = max(1, int(math.dist(a, b) / step))
        for k in range(n):
            out.append((a[0] + (b[0] - a[0]) * k / n, a[1] + (b[1] - a[1]) * k / n))
    return out


def area(pts):
    return 0.5 * sum(pts[i][0] * pts[(i + 1) % len(pts)][1] - pts[(i + 1) % len(pts)][0] * pts[i][1] for i in range(len(pts)))


def offset(closed, d):
    """Move a closed outline inward by d (outward if d < 0). The inset is computed exactly
    (Shapely, mitred corners); each source point is then paired with its nearest point on
    it, so bands between the two outlines never cross themselves."""
    from shapely.geometry import Point, Polygon
    shape = Polygon(closed)
    if not shape.is_valid:
        shape = shape.buffer(0)
    inset = shape.buffer(-d, join_style="mitre", mitre_limit=4.0)
    if inset.is_empty:
        c = shape.centroid
        return [(c.x, c.y)] * len(closed)
    if inset.geom_type == "MultiPolygon":
        inset = max(inset.geoms, key=lambda g: g.area)
    ring = inset.exterior
    out = []
    for p in closed:
        q = ring.interpolate(ring.project(Point(p)))
        out.append((q.x, q.y))
    return out


def edge_normal_out(a, b, ccw):
    ex, ey = b[0] - a[0], b[1] - a[1]
    nx, ny = (ey, -ex) if ccw else (-ey, ex)
    return math.degrees(math.atan2(ny, nx))


def chaikin(closed, iterations=2, keep=0.25):
    """Round a closed outline's corners by cutting them (Chaikin), a little each pass."""
    pts = closed
    for _ in range(iterations):
        new = []
        for i in range(len(pts)):
            p, q = pts[i], pts[(i + 1) % len(pts)]
            new.append((p[0] * (1 - keep) + q[0] * keep, p[1] * (1 - keep) + q[1] * keep))
            new.append((p[0] * keep + q[0] * (1 - keep), p[1] * keep + q[1] * (1 - keep)))
        pts = new
    return pts


def mirror(pts, cx):
    return [(2 * cx - x, y) for x, y in pts]


# --- Frames ---------------------------------------------------------------------------------

def bevel_band(outer, inner, metal, facing="out", lo=0.12, hi=1.0, band=0.0):
    """The strip between two outlines (same point count), one quad per edge, each lit by the
    way its slope faces. facing="out": a slope rising toward the inside (lit on the upper
    left of the outline); "in": a slope falling inward (lit on the lower right)."""
    ccw = area(outer) > 0
    out = []
    n = len(outer)
    for i in range(n):
        j = (i + 1) % n
        a = edge_normal_out(outer[i], outer[j], ccw)
        if facing == "in":
            a += 180
        t = tone(a, lo, hi) + band * (reflect(a) - 0.5)
        col = metal.at(t)
        q = [outer[i], outer[j], inner[j], inner[i]]
        out.append(path(poly(q), fill=col, stroke=col, stroke_width="0.6"))
    return out


def face_band(outer, inner, metal, spread=0.9, lift=0.0):
    """A flat polished face: lit by reflect() round the shape (banded like real metal)."""
    ccw = area(outer) > 0
    out = []
    n = len(outer)
    for i in range(n):
        j = (i + 1) % n
        a = edge_normal_out(outer[i], outer[j], ccw)
        t = 0.5 + (reflect(a) - 0.5) * spread + lift
        col = metal.at(t)
        q = [outer[i], outer[j], inner[j], inner[i]]
        out.append(path(poly(q), fill=col, stroke=col, stroke_width="0.6"))
    return out


def frame(outline, metal, widths=(14, 22, 8), beads=None, rivets=None, step=5.0):
    """A raised metal frame round an outline: an outer slope, a polished face (with an
    engraved groove, and beads or rivets riding on it), an inner slope. Returns the parts and
    the inner outline (where the field starts)."""
    o0 = densify(outline, step)
    o1 = offset(o0, widths[0])
    o2 = offset(o0, widths[0] + widths[1])
    o3 = offset(o0, sum(widths))
    out = bevel_band(o0, o1, metal, "out")
    out += face_band(o1, o2, metal)
    out += bevel_band(o2, o3, metal, "in", lo=0.05, hi=0.9)
    out.append(path(poly(o0), fill="none", stroke=metal.ink, stroke_width="1.6"))
    out.append(path(poly(o3), fill="none", stroke=metal.ink, stroke_width="1.8"))
    mid = offset(o0, widths[0] + widths[1] / 2)
    groove = offset(o0, widths[0] + 3)
    out.append(path(poly(groove), fill="none", stroke=metal.ink, stroke_width="1", opacity="0.5"))
    out.append(path(poly(offset(o0, widths[0] + 4.2)), fill="none", stroke=metal.spark, stroke_width="0.7", opacity="0.45"))
    if beads:
        out += beads_along(mid, beads, metal)
    if rivets:
        corners = offset(outline, widths[0] + widths[1] / 2)
        for p in corners:
            out += rivet(p, rivets, metal)
    return out, o3


def beads_along(closed, count, metal, size=None):
    pts = resample(closed + [closed[0]], count + 1)[:-1]
    L = sum(math.dist(closed[i], closed[(i + 1) % len(closed)]) for i in range(len(closed)))
    r = size or min(7.0, L / count * 0.34)
    out = []
    for p in pts:
        out.append(circle((p[0] + 1.1, p[1] + 1.5), r + 0.6, fill=metal.ink, opacity="0.7"))
        out.append(path(bead_path(p, r), fill=metal.mid))
        out.append(circle((p[0] - r * 0.12, p[1] - r * 0.14), r * 0.78, fill=metal.light))
        out.append(circle((p[0] - r * 0.3, p[1] - r * 0.34), r * 0.36, fill=metal.spark, opacity="0.9"))
    return out


def bead_path(p, r):
    return f"M{p[0] - r:.2f},{p[1]:.2f} a{r:.2f},{r:.2f} 0 1,0 {2 * r:.2f},0 a{r:.2f},{r:.2f} 0 1,0 {-2 * r:.2f},0"


def rivet(p, r, metal):
    return [circle((p[0] + 1, p[1] + 1.4), r + 0.8, fill=metal.ink, opacity="0.75"),
            circle(p, r, fill=metal.lo),
            circle((p[0] - r * 0.15, p[1] - r * 0.18), r * 0.75, fill=metal.mid),
            circle((p[0] - r * 0.32, p[1] - r * 0.36), r * 0.32, fill=metal.spark, opacity="0.85")]


def meander_along(closed, metal, height=14, unit=24):
    """A Greek key running round a closed outline, on its inside, between two rails."""
    n = max(8, int(sum(math.dist(closed[i], closed[(i + 1) % len(closed)]) for i in range(len(closed))) / unit))
    pts = resample(closed + [closed[0]], n * 8 + 1)
    ccw = area(closed) > 0
    def frame_at(k):
        p = pts[k % (len(pts) - 1)]
        q = pts[(k + 1) % (len(pts) - 1)]
        ex, ey = q[0] - p[0], q[1] - p[1]
        L = math.hypot(ex, ey) or 1
        nx, ny = (-ey / L, ex / L) if ccw else (ey / L, -ex / L)
        return p, (nx, ny)
    cell = [(0, 0.16), (0, 0.84), (0.72, 0.84), (0.72, 0.34), (0.3, 0.34), (0.3, 0.6), (0.5, 0.6)]
    lines = []
    for u in range(n):
        seg = []
        for x, y in cell:
            k = u * 8 + int(round(x * 8))
            p, nrm = frame_at(k)
            seg.append((p[0] + nrm[0] * height * y, p[1] + nrm[1] * height * y))
        lines.append(poly(seg, close=False))
        rail = []
        for s in range(9):
            p, nrm = frame_at(u * 8 + s)
            rail.append((p[0] + nrm[0] * height * 0.16, p[1] + nrm[1] * height * 0.16))
        lines.append(poly(rail, close=False))
    d = " ".join(lines)
    return [path(d, fill="none", stroke=metal.ink, stroke_width="4", stroke_linejoin="miter", opacity="0.85"),
            path(d, fill="none", stroke=metal.mid, stroke_width="2.4", stroke_linejoin="miter"),
            path(d, fill="none", stroke=metal.hi, stroke_width="0.8", opacity="0.6")]


# --- Faceted shapes along a spine -------------------------------------------------------------

def spine_shape(spine, width, metal, outline=True, ridge=True, engrave=False, band=0.14, shade_bias=0.0, n=None):
    """A shape grown along a spine: width(t) gives its width at t (0 root .. 1 tip). It is
    drawn as small facets on both sides of the spine, each lit by the way it faces, with a
    light ridge down the middle. Feathers, horns, crown points and leaves all come from this."""
    pts = resample(spine, n or 34)
    left, right = [], []
    m = len(pts)
    for i, p in enumerate(pts):
        t = i / (m - 1)
        q = pts[min(i + 1, m - 1)] if i < m - 1 else pts[i]
        r = pts[max(i - 1, 0)]
        dx, dy = q[0] - r[0], q[1] - r[1]
        L = math.hypot(dx, dy) or 1
        nx, ny = -dy / L, dx / L
        w = width(t) / 2
        left.append((p[0] + nx * w, p[1] + ny * w))
        right.append((p[0] - nx * w, p[1] - ny * w))
    out = []
    for i in range(m - 1):
        p0, p1 = pts[i], pts[i + 1]
        heading = math.degrees(math.atan2(p1[1] - p0[1], p1[0] - p0[0]))
        bnd = band * math.sin(i / (m - 1) * math.pi * 3.0)
        lt = tone(heading + 90, 0.2, 1.0) + bnd + shade_bias
        rt = tone(heading - 90, 0.2, 1.0) + bnd + shade_bias
        cl, cr = metal.at(lt), metal.at(rt)
        out.append(path(poly([left[i], left[i + 1], p1, p0]), fill=cl, stroke=cl, stroke_width="0.5"))
        out.append(path(poly([p0, p1, right[i + 1], right[i]]), fill=cr, stroke=cr, stroke_width="0.5"))
    if outline:
        out.append(path(poly(left + list(reversed(right))), fill="none", stroke=metal.ink, stroke_width="1.4", stroke_linejoin="round"))
    if ridge:
        out.append(path(poly(pts[2:-2], close=False), fill="none", stroke=metal.spark, stroke_width="1.1", opacity="0.7"))
    if engrave:
        inner_l = [((a[0] * 0.62 + b[0] * 0.38), (a[1] * 0.62 + b[1] * 0.38)) for a, b in zip(left, pts)][3:-3]
        inner_r = [((a[0] * 0.62 + b[0] * 0.38), (a[1] * 0.62 + b[1] * 0.38)) for a, b in zip(right, pts)][3:-3]
        out.append(path(poly(inner_l + list(reversed(inner_r))), fill="none", stroke=metal.ink, stroke_width="0.9", opacity="0.5"))
    return out, (left, right, pts)


def feather(width0, profile="feather"):
    if profile == "feather":
        return lambda t: width0 * (min(1.0, 0.45 + t * 2.2)) * (1 - t) ** 0.75 + 1.0
    if profile == "plate":
        return lambda t: width0 * (0.62 + 0.38 * math.sin(math.pi * min(1.0, t * 1.5))) * (1 - t) ** 0.5 + 1.0
    if profile == "spear":
        def w(t):
            neck = 0.42 + 0.58 * math.sin(math.pi * min(1.0, max(0.0, (t - 0.04) / 0.62))) ** 0.9
            return width0 * neck * (1 - t) ** 0.45 + 0.8
        return w
    if profile == "horn":
        return lambda t: width0 * (1 - t) ** 1.15 + 0.8
    if profile == "spike":
        return lambda t: width0 * (1 - t) ** 1.0 + 0.6
    if profile == "leaf":
        return lambda t: width0 * math.sin(math.pi * min(1.0, 0.06 + t * 0.94)) ** 0.8 + 0.4
    if profile == "blade":
        return lambda t: width0 * math.sin(math.pi * min(1.0, 0.15 + t * 0.9)) ** 0.7 * (1 - t) ** 0.3 + 0.6
    raise ValueError(profile)


# --- Gems -------------------------------------------------------------------------------------

def gem_colors(light, deep):
    """Six steps from a gem's darkest depth to its glint."""
    return {"ink": darken(deep, 0.65), "abyss": darken(deep, 0.35), "deep": deep, "mid": mix(deep, light, 0.45),
            "light": light, "spark": lighten(light, 0.6)}


def brilliant(c, r, g, rot=0.0, facets=8):
    """A round brilliant seen from above: star and kite facets round an octagonal table."""
    O = [(c[0] + r * math.cos(math.radians(rot + 360 / facets * (k + 0.5) - 90)), c[1] + r * math.sin(math.radians(rot + 360 / facets * (k + 0.5) - 90))) for k in range(facets)]
    tr = r * 0.56
    T = [(c[0] + tr * math.cos(math.radians(rot + 360 / facets * k - 90)), c[1] + tr * math.sin(math.radians(rot + 360 / facets * k - 90))) for k in range(facets)]
    out = [circle(c, r + 2, fill=g["ink"])]
    for k in range(facets):
        star = [T[k], O[k], T[(k + 1) % facets]]
        kite = [O[k - 1], T[k], O[k]]
        a_star = rot + 360 / facets * (k + 0.5) - 90
        a_kite = rot + 360 / facets * k - 90
        out.append(path(poly(star), fill=mix(g["deep"], g["spark"], tone(a_star) ** 1.5)))
        out.append(path(poly(kite), fill=mix(g["abyss"], g["light"], tone(a_kite + 180, 0.1, 1.0) ** 1.1)))
    out.append(path(poly(T), fill=mix(g["mid"], g["light"], 0.55)))
    out.append(path(poly([T[k] for k in range(facets)]), fill="none", stroke=g["spark"], stroke_width="0.9", opacity="0.6"))
    inner = [(c[0] + tr * 0.55 * math.cos(math.radians(rot + 360 / facets * (k + 0.5) - 90)), c[1] + tr * 0.55 * math.sin(math.radians(rot + 360 / facets * (k + 0.5) - 90))) for k in range(facets)]
    out.append(path(" ".join(poly([c, p], close=False) for p in inner) + " " + poly(inner), fill="none", stroke=g["deep"], stroke_width="0.9", opacity="0.5"))
    edges = " ".join(poly([T[k], O[k], T[(k + 1) % facets]], close=False) for k in range(facets))
    out.append(path(edges + " " + poly(O), fill="none", stroke=g["spark"], stroke_width="0.9", opacity="0.55"))
    out.append(path(poly([(c[0] - tr * 0.9, c[1] - tr * 0.2), (c[0] - r * 0.85, c[1] - r * 0.45), (c[0] - r * 0.45, c[1] - r * 0.85), (c[0] - tr * 0.25, c[1] - tr * 0.85)]),
                    fill="#FFFFFF", opacity="0.5"))
    out.append(sparkle((c[0] - r * 0.32, c[1] - r * 0.36), r * 0.42, "#FFFFFF", 0.95))
    return out


def step_cut(c, w, h, g, cut=0.22, steps=3):
    """An emerald (step) cut: rectangular rings of facets toward a flat table."""
    out = [path(poly(octo(c, w + 4, h + 4, cut)), fill=g["ink"])]
    rings = [octo(c, w * (1 - 0.2 * k), h * (1 - 0.14 * k), cut * (1 - 0.15 * k)) for k in range(steps + 1)]
    for k in range(steps):
        A, B = rings[k], rings[k + 1]
        ccw = area(A) > 0
        for i in range(8):
            j = (i + 1) % 8
            a = edge_normal_out(A[i], A[j], ccw)
            t = tone(a + (180 if k % 2 else 0), 0.1, 1.0)
            out.append(path(poly([A[i], A[j], B[j], B[i]]), fill=mix(g["abyss"], g["spark"], t * (0.7 + 0.1 * k))))
    out.append(path(poly(rings[-1]), fill=mix(g["mid"], g["light"], 0.6)))
    for R_ in rings:
        out.append(path(poly(R_), fill="none", stroke=g["spark"], stroke_width="0.8", opacity="0.5"))
    for i in range(8):
        out.append(path(poly([rings[0][i], rings[-1][i]], close=False), stroke=g["spark"], stroke_width="0.7", opacity="0.45"))
    out.append(path(poly([rings[-1][7], rings[-1][0], rings[-1][1], (c[0] - w * 0.05, c[1] - h * 0.05)]), fill="#FFFFFF", opacity="0.35"))
    out.append(sparkle((c[0] - w * 0.18, c[1] - h * 0.22), min(w, h) * 0.22, "#FFFFFF", 0.95))
    return out


def octo(c, w, h, cut):
    x, y = w / 2, h / 2
    k = min(w, h) * cut
    return [(c[0] - x + k, c[1] - y), (c[0] + x - k, c[1] - y), (c[0] + x, c[1] - y + k), (c[0] + x, c[1] + y - k),
            (c[0] + x - k, c[1] + y), (c[0] - x + k, c[1] + y), (c[0] - x, c[1] + y - k), (c[0] - x, c[1] - y + k)]


def faceted_poly(c, outline, g, table=0.5, flip=False):
    """A gem of any outline: each edge makes a facet down to a smaller copy of the outline
    (the table), lit by the way it faces."""
    inner = [(c[0] + (x - c[0]) * table, c[1] + (y - c[1]) * table) for x, y in outline]
    ccw = area(outline) > 0
    out = [path(poly(offset(outline, -2.5)), fill=g["ink"])]
    for i in range(len(outline)):
        j = (i + 1) % len(outline)
        a = edge_normal_out(outline[i], outline[j], ccw)
        t = tone(a + (180 if flip else 0), 0.08, 1.0)
        out.append(path(poly([outline[i], outline[j], inner[j], inner[i]]), fill=mix(g["abyss"], g["spark"], t ** 1.2)))
        out.append(path(poly([outline[i], inner[i]], close=False), stroke=g["spark"], stroke_width="0.8", opacity="0.5"))
    out.append(path(poly(inner), fill=mix(g["mid"], g["light"], 0.5)))
    out.append(path(poly(outline) + " " + poly(inner), fill="none", stroke=g["spark"], stroke_width="0.9", opacity="0.55"))
    return out


def sparkle(p, s, color, op):
    x, y = p
    k = s * 0.16
    d = (f"M{x:.1f},{y - s:.1f} Q{x + k:.1f},{y - k:.1f} {x + s:.1f},{y:.1f} Q{x + k:.1f},{y + k:.1f} {x:.1f},{y + s:.1f} "
         f"Q{x - k:.1f},{y + k:.1f} {x - s:.1f},{y:.1f} Q{x - k:.1f},{y - k:.1f} {x:.1f},{y - s:.1f} Z")
    return path(d, fill=color, opacity=f"{op}")


def enamel_colors(gem_deep, override_hex=None):
    """An enamel field's four steps in the hue of a gem (or of another color)."""
    _, C, h = oklch(override_hex or gem_deep)
    c = max(0.06, min(C, 0.14))
    return {"ink": fit(0.14, c * 0.5, h), "deep": fit(0.24, c * 0.75, h), "mid": fit(0.38, c, h), "bright": fit(0.55, c, h), "pale": fit(0.84, c * 0.45, h)}
