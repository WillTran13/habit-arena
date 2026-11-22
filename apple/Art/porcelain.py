"""Sculpted porcelain: a mask's face as a height map, lit like glazed ceramic.

The face is built from soft shapes added to a height map (a dome, then brow ridges, eye
sockets, a nose, cheeks, lips, a chin), cut by holes for the eyes and mouth. Light comes from
the upper left, as everywhere in the art. Each pixel is lit by the way its surface faces:
  diffuse      wrapped a little, so shadows stay soft like porcelain
  glaze        a sharp highlight and a broad sheen
  cavity       hollows darken, and glaze pools in them (celadon, qingbai)
  rim          a thin edge light in the tier's color, the way League lights its emblems
The result is a picture with alpha, embedded in the SVG under the vector gold work.
"""

import base64
import io
import math

import numpy as np
from PIL import Image, ImageDraw
from scipy import ndimage
from scipy.spatial import cKDTree

from kit import hex_rgb
from metal import darken, lighten, resample

LIGHT3 = np.array([-0.48, -0.55, 0.68])
LIGHT3 = LIGHT3 / np.linalg.norm(LIGHT3)


def light_at(t):
    """The key light at time t (0..1 round a loop): it drifts across the upper left."""
    az = math.radians(-135 + 34 * math.sin(2 * math.pi * t))
    el = math.radians(47)
    v = np.array([math.cos(az) * math.cos(el), math.sin(az) * math.cos(el), math.sin(el)])
    return v / np.linalg.norm(v)


def sweep_at(t, start=0.1, length=0.5):
    """Where the travelling sheen is (in reflection space) at time t, or None between passes."""
    u = (t - start) / length
    if u < 0 or u > 1:
        return None
    u = u * u * (3 - 2 * u)
    return -1.5 + 3.0 * u


def studio(rx, ry, rz, L, sweep=None, width=0.085):
    """A studio round the object, seen in reflections: a bright sky above fading to a dark floor,
    a bright strip near the horizon, a soft light from the front, the key light, and a sheen that
    can travel across."""
    sky = np.clip(0.5 - 0.5 * ry, 0, 1)
    env = 0.04 + 1.1 * sky ** 2.2
    env = env + 0.55 * np.exp(-((ry + 0.12) / 0.06) ** 2) * np.clip(1 - np.abs(rx) * 0.35, 0, 1)
    env = env + 0.35 * np.clip(rz, 0, 1) ** 6
    rl = np.clip(rx * L[0] + ry * L[1] + rz * L[2], 0, 1)
    env = env + 0.45 * rl ** 8 + 1.6 * rl ** 80
    if sweep is not None:
        s_ = 0.62 * rx - 0.78 * ry
        env = env + 1.15 * np.exp(-((s_ - sweep) / width) ** 2)
    return env


def smoothstep(e0, e1, x):
    t = np.clip((x - e0) / (e1 - e0), 0.0, 1.0)
    return t * t * (3 - 2 * t)


def lin(h):
    """A hex colour as linear light (0..1)."""
    return (np.array(hex_rgb(h), dtype=np.float64) / 255.0) ** 2.2


def ramp(stops, v):
    """Colours along v (0..1); stops: list of (position, hex)."""
    pos = np.array([p for p, _ in stops])
    cols = np.array([lin(c) for _, c in stops])
    out = np.empty(v.shape + (3,))
    for k in range(3):
        out[..., k] = np.interp(v, pos, cols[:, k])
    return out


class Material:
    """How a glaze takes light. Colours are sRGB hex; amounts are 0..1."""

    def __init__(self, shadow, mid, lit, spec=0.55, spec_p=90, sheen=0.16, sheen_p=12, wrap=0.3,
                 ambient=0.16, rim="#FFFFFF", rim_k=0.35, rim_p=2.6, bounce="#000000", bounce_k=0.0,
                 ao_r=9.0, ao_k=0.06, pool=None, pool_k=0.0, pool_lo=0.6, pool_hi=4.0, highlight="#FFFFFF",
                 sss="#000000", sss_k=0.0, kind="glaze", refl=0.0, spark=None):
        self.__dict__.update(locals())
        del self.__dict__["self"]
        if self.spark is None:
            self.spark = lighten(lit, 0.6)


def metal(dark, mid, lit, spark=None, rim="#FFFFFF", rim_k=0.25, ao_k=0.08):
    """A polished metal: it shows the studio round it, tinted from dark to lit."""
    return Material(dark, mid, lit, kind="metal", rim=rim, rim_k=rim_k, ao_k=ao_k, ao_r=7.0, spark=spark)


class Sculpt:
    """A height map over the face's bounding box, in canvas units (S pixels per unit)."""

    def __init__(self, outline, S=2.5, pad=16):
        xs, ys = [p[0] for p in outline], [p[1] for p in outline]
        self.x0, self.y0 = math.floor((min(xs) - pad) * S) / S, math.floor((min(ys) - pad) * S) / S
        self.x1, self.y1 = math.ceil((max(xs) + pad) * S) / S, math.ceil((max(ys) + pad) * S) / S
        self.S = S
        self.W = int(round((self.x1 - self.x0) * S))
        self.H = int(round((self.y1 - self.y0) * S))
        gx = self.x0 + (np.arange(self.W) + 0.5) / S
        gy = self.y0 + (np.arange(self.H) + 0.5) / S
        self.X, self.Y = np.meshgrid(gx, gy)
        self.z = np.zeros((self.H, self.W))
        self.outline = outline
        self.alpha = self.fill(outline)
        self.solid = self.alpha > 0.5
        self.edge = self._edge()
        self.holes = np.zeros_like(self.z)
        self.tint = []        # (coverage, hex, strength): paint on the glaze
        self.mult = np.ones_like(self.z)   # darkening of the albedo (crackle, speckle)
        self.layers = []      # (coverage, Material): other materials laid into the surface
        self.prep = None

    def material(self, coverage, mat):
        """Lay another material into part of the surface (gold in a crack, patina on bronze)."""
        self.layers.append((np.clip(coverage, 0, 1), mat))

    # --- Rasterising ---------------------------------------------------------------------

    def _to_px(self, pts, ss):
        return [((x - self.x0) * self.S * ss, (y - self.y0) * self.S * ss) for x, y in pts]

    def fill(self, pts, ss=4):
        img = Image.new("L", (self.W * ss, self.H * ss), 0)
        ImageDraw.Draw(img).polygon(self._to_px(pts, ss), fill=255)
        return np.asarray(img.resize((self.W, self.H), Image.BOX), dtype=np.float64) / 255.0

    def line(self, pts, width, ss=3):
        img = Image.new("L", (self.W * ss, self.H * ss), 0)
        ImageDraw.Draw(img).line(self._to_px(pts, ss), fill=255, width=max(1, int(round(width * self.S * ss))), joint="curve")
        return np.asarray(img.resize((self.W, self.H), Image.BOX), dtype=np.float64) / 255.0

    # --- Shaping -------------------------------------------------------------------------

    def dome(self, c, ax, ay, h, power=0.5):
        u, v = (self.X - c[0]) / ax, (self.Y - c[1]) / ay
        self.z += h * np.clip(1 - u * u - v * v, 0, None) ** power

    def cylinder(self, cx, ax, h, power=0.5):
        u = (self.X - cx) / ax
        self.z += h * np.clip(1 - u * u, 0, None) ** power

    def round_edge(self, w, h):
        self.z -= h * (1 - smoothstep(0, w, self.edge)) ** 2

    def blob(self, c, rx, ry, a, rot=0.0):
        r = 3.0 * max(rx, ry)
        i0, i1 = max(0, int((c[1] - r - self.y0) * self.S)), min(self.H, int((c[1] + r - self.y0) * self.S) + 1)
        j0, j1 = max(0, int((c[0] - r - self.x0) * self.S)), min(self.W, int((c[0] + r - self.x0) * self.S) + 1)
        if i0 >= i1 or j0 >= j1:
            return
        X, Y = self.X[i0:i1, j0:j1] - c[0], self.Y[i0:i1, j0:j1] - c[1]
        if rot:
            cr, sr = math.cos(math.radians(rot)), math.sin(math.radians(rot))
            X, Y = X * cr + Y * sr, -X * sr + Y * cr
        self.z[i0:i1, j0:j1] += a * np.exp(-((X / rx) ** 2 + (Y / ry) ** 2))

    def ridge(self, pts, r, a, n=None):
        """A soft ridge (a > 0) or groove (a < 0) along a curve; r and a may vary with t."""
        L = sum(math.dist(pts[i], pts[i + 1]) for i in range(len(pts) - 1))
        rmin = min(r(t) for t in np.linspace(0, 1, 9)) if callable(r) else r
        n = n or max(4, int(L / (rmin * 0.35)) + 1)
        P = resample(pts, n)
        ds = L / (n - 1)
        for i, p in enumerate(P):
            t = i / (n - 1)
            rr = r(t) if callable(r) else r
            aa = a(t) if callable(a) else a
            self.blob(p, rr, rr, aa * ds / (rr * math.sqrt(math.pi)))

    def groove_line(self, pts, width, depth, soft=1.0):
        """A narrow cut (cracks, lash lines): a thin line, softened, pressed into the surface."""
        m = ndimage.gaussian_filter(self.line(pts, width), soft * self.S)
        self.z -= depth * m
        return m

    def hole(self, pts, bevel_w=9.0, bevel_h=9.0):
        m = self.fill(pts)
        self.holes = np.maximum(self.holes, m)
        d = ndimage.distance_transform_edt(m < 0.5) / self.S
        self.z -= bevel_h * (1 - smoothstep(0, bevel_w, d)) ** 2
        return m

    def cut(self, pts):
        """Remove a piece of the face (a broken edge)."""
        m = self.fill(pts)
        self.alpha = self.alpha * (1 - m)
        self.solid = self.alpha > 0.5
        self.edge = self._edge()

    def _edge(self):
        """Distance in from the edge, smoothed so a steep rim does not show steps."""
        d = ndimage.distance_transform_edt(self.solid)
        return ndimage.gaussian_filter(d, 1.2) / self.S

    def pillow(self, w, h, power=0.5):
        """Rounded across its width, like a horn, a flame or a tube."""
        self.z += h * np.clip(self.edge / w, 0, 1) ** power

    def flutes(self, x0, x1, period, depth, cover=None):
        """Column flutes between x0 and x1: shallow hollows meeting at sharp edges."""
        t = ((self.X - x0) / period) % 1.0
        u = 2 * t - 1
        g = -depth * np.sqrt(np.clip(1 - u * u, 0, 1))
        inside = (self.X >= x0) & (self.X <= x1)
        g = np.where(inside, g, 0.0)
        if cover is not None:
            g = g * cover
        self.z += g

    def facet(self, spacing, seed, jitter=0.45, extra=()):
        """Chisel the surface into flat planes (a piecewise-flat copy of it)."""
        from scipy.interpolate import LinearNDInterpolator
        g = np.random.default_rng(seed)
        pts = []
        for y in np.arange(self.y0, self.y1 + spacing, spacing):
            for x in np.arange(self.x0, self.x1 + spacing, spacing):
                pts.append((x + g.uniform(-jitter, jitter) * spacing, y + g.uniform(-jitter, jitter) * spacing))
        pts += list(extra)
        P = np.array(pts)
        iy = (P[:, 1] - self.y0) * self.S - 0.5
        ix = (P[:, 0] - self.x0) * self.S - 0.5
        zv = ndimage.map_coordinates(self.z, [iy, ix], order=1, mode="nearest")
        zz = LinearNDInterpolator(P, zv)(self.X, self.Y)
        self.z = np.where(np.isnan(zz), self.z, zz)

    def noise(self, scale, seed):
        g = np.random.default_rng(seed).standard_normal((self.H, self.W))
        g = ndimage.gaussian_filter(g, scale * self.S)
        return g / (g.std() + 1e-9)

    # --- Surface ---------------------------------------------------------------------------

    def crackle(self, cell, width, seed, warp=3.0):
        """Glaze crackle: the edges of irregular cells, a little wavy."""
        g = np.random.default_rng(seed)
        n = int((self.x1 - self.x0) * (self.y1 - self.y0) / (cell * cell)) + 8
        pts = np.column_stack([g.uniform(self.x0, self.x1, n), g.uniform(self.y0, self.y1, n)])
        wx, wy = self.noise(cell * 0.6, seed + 1) * warp, self.noise(cell * 0.6, seed + 2) * warp
        q = np.column_stack([(self.X + wx).ravel(), (self.Y + wy).ravel()])
        d, _ = cKDTree(pts).query(q, k=2)
        e = (d[:, 1] - d[:, 0]).reshape(self.H, self.W)
        return 1 - smoothstep(0, width, e)

    def veins(self, freq, seed, angle=70.0, turb=2.4, width=0.07):
        """Marble veins: thin wandering lines."""
        n = self.noise(22, seed) * 0.6 + self.noise(8, seed + 1) * 0.3 + self.noise(2.5, seed + 2) * 0.1
        a = math.radians(angle)
        u = self.X * math.cos(a) + self.Y * math.sin(a)
        v = np.abs(np.sin(u * freq + n * turb))
        return 1 - smoothstep(0, width, v)

    def speckle(self, count, rmin, rmax, seed):
        g = np.random.default_rng(seed)
        m = np.zeros_like(self.z)
        img = Image.new("L", (self.W * 2, self.H * 2), 0)
        d = ImageDraw.Draw(img)
        for _ in range(count):
            x, y = g.uniform(self.x0, self.x1), g.uniform(self.y0, self.y1)
            r = g.uniform(rmin, rmax) * self.S * 2
            px, py = (x - self.x0) * self.S * 2, (y - self.y0) * self.S * 2
            d.ellipse([px - r, py - r * g.uniform(0.6, 1.0), px + r, py + r], fill=int(g.uniform(120, 255)))
        m = np.asarray(img.resize((self.W, self.H), Image.BOX), dtype=np.float64) / 255.0
        return ndimage.gaussian_filter(m, 0.4 * self.S)

    def paint(self, coverage, hex_, k=1.0):
        self.tint.append((coverage, hex_, k))

    # --- Light -----------------------------------------------------------------------------

    def prepare(self, relief=1.0, ao_r=9.0):
        """Work out the surface's facing and its hollows once (they do not change between frames)."""
        z = self.z * relief
        gy, gx = np.gradient(z, 1.0 / self.S)
        nz = 1 / np.sqrt(gx * gx + gy * gy + 1)
        cav = ndimage.gaussian_filter(z, ao_r * self.S) - z
        self.prep = (-gx * nz, -gy * nz, nz, cav, relief)

    def _shade(self, mat, L, sweep):
        nx, ny, nz, cav, _ = self.prep
        ao = np.exp(-mat.ao_k * np.clip(cav, 0, None))
        rx, ry, rz = 2 * nz * nx, 2 * nz * ny, 2 * nz * nz - 1
        if mat.kind == "metal":
            env = studio(rx, ry, rz, L, sweep) * ao
            col = ramp([(0, darken(mat.shadow, 0.4)), (0.18, mat.shadow), (0.5, mat.mid), (0.86, mat.lit), (1.25, mat.spark), (2.2, "#FFFFFF")], env)
            for cov, hx, k in self.tint:
                t = (cov * k)[..., None]
                col = col * (1 - t) + (lin(hx) * (0.3 + 0.7 * np.clip(env, 0, 1))[..., None]) * t
            col = col * self.mult[..., None]
            fres = (1 - nz) ** mat.rim_p
            col = col + (fres * mat.rim_k)[..., None] * lin(mat.rim)
            return col
        ndl = nx * L[0] + ny * L[1] + nz * L[2]
        diff = np.clip((ndl + mat.wrap) / (1 + mat.wrap), 0, 1)
        Hv = L + np.array([0, 0, 1.0])
        Hv = Hv / np.linalg.norm(Hv)
        ndh = np.clip(nx * Hv[0] + ny * Hv[1] + nz * Hv[2], 0, 1)
        v = np.clip(mat.ambient + (1 - mat.ambient) * diff, 0, 1) * ao
        col = ramp([(0, mat.shadow), (0.55, mat.mid), (1.0, mat.lit)], v)
        for cov, hx, k in self.tint:
            t = (cov * k)[..., None]
            col = col * (1 - t) + (lin(hx) * (0.35 + 0.75 * v)[..., None]) * t
        if mat.pool:
            t = (smoothstep(mat.pool_lo, mat.pool_hi, cav) * mat.pool_k)[..., None]
            col = col * (1 - t) + (lin(mat.pool) * (0.45 + 0.7 * v)[..., None]) * t
        col = col * self.mult[..., None]
        if mat.sss_k:
            col = col + (np.clip(1 - diff, 0, 1) ** 1.3 * mat.sss_k)[..., None] * lin(mat.sss)
        glaze = (mat.spec * ndh ** mat.spec_p + mat.sheen * ndh ** mat.sheen_p) * np.clip(ao * 1.1, 0, 1)
        col = col + glaze[..., None] * lin(mat.highlight)
        if mat.refl:
            env = studio(rx, ry, rz, L, sweep)
            col = col + (np.clip(env - 0.35, 0, None) * mat.refl * ao)[..., None] * lin(mat.highlight)
        fres = (1 - nz) ** mat.rim_p
        col = col + (fres * mat.rim_k)[..., None] * lin(mat.rim)
        if mat.bounce_k:
            nb = np.array([0.35, 0.75, 0.55])
            nb = nb / np.linalg.norm(nb)
            b = np.clip(nx * nb[0] + ny * nb[1] + nz * nb[2], 0, 1) ** 2
            col = col + (b * mat.bounce_k)[..., None] * lin(mat.bounce)
        return col

    def render(self, mat, light=None, sweep=None, relief=None):
        """The lit surface as straight-alpha RGBA (0..1), for a given light and sheen."""
        if self.prep is None or (relief is not None and self.prep[4] != relief):
            self.prepare(relief or 1.0)
        L = LIGHT3 if light is None else light
        col = self._shade(mat, L, sweep)
        for cov, m in self.layers:
            c = cov[..., None]
            col = col * (1 - c) + self._shade(m, L, sweep) * c
        rgb = np.clip(col, 0, 1) ** (1 / 2.2)
        a = np.clip(self.alpha * (1 - self.holes), 0, 1)
        return np.dstack([rgb, a])

    def shade(self, mat, relief=1.0):
        self.prepare(relief)
        return self.render(mat)

    def image(self, mat, relief=1.0, **attrs):
        """The lit face as an SVG <image> placed on the canvas."""
        rgba = (self.shade(mat, relief) * 255 + 0.5).astype(np.uint8)
        buf = io.BytesIO()
        Image.fromarray(rgba, "RGBA").save(buf, "PNG", optimize=True)
        uri = "data:image/png;base64," + base64.b64encode(buf.getvalue()).decode()
        extra = " ".join(f'{k.replace("_", "-")}="{v}"' for k, v in attrs.items())
        return (f'<image x="{self.x0}" y="{self.y0}" width="{self.x1 - self.x0}" height="{self.y1 - self.y0}" '
                f'preserveAspectRatio="none" href="{uri}" {extra}/>')
