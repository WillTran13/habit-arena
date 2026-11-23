"""Rank emblems from Will's finished paintings: cut out, lined up, and made to shine.

Input: one painting per rank (ranks/source/<rank>.jpg), made to prompts/rank-emblem-spec.md:
a square image, a core ring in the middle, a flat navy background (#0A0F1C).

What it does:
  1. Cut: the flat background is removed by colour, from the outside in and from the
     enclosed gaps (inside the ring, the eye holes), with soft edges and the navy taken
     out of the edge pixels.
  2. Line up: the core ring is found in each painting and every emblem is scaled and
     moved so the ring has the same size and centre (RING of the canvas). Wings, horns
     and crowns grow outward from it, so higher ranks are larger, never smaller.
  3. Shine: a sheen sweeps across, gems and glows pulse, glints twinkle.

Output:
  ranks/<rank>.png                      the emblem alone, transparent, 1024 x 1024
  ../HabitArena/Resources/Assets.xcassets/Rank<Tier>*.imageset   what the Mac app draws:
      Rank<Tier> (512), Rank<Tier>Small (192), Rank<Tier>Glow and Rank<Tier>Gloss (256)
  OUT/<rank>-shine.mp4, OUT/ladder.png, OUT/ladder-shine.mp4, OUT/small.png, OUT/rings.png

Run:  python3 rank_emblems.py OUT_DIR [rank ...]
Needs: numpy, scipy, Pillow, ffmpeg.
"""
import json
import math
import subprocess
import sys
from pathlib import Path

import numpy as np
from PIL import Image, ImageDraw, ImageFont
from scipy import ndimage as ndi

HERE = Path(__file__).resolve().parent
SRC = HERE / "ranks" / "source"
DST = HERE / "ranks"
ASSETS = HERE.parent / "HabitArena" / "Resources" / "Assets.xcassets"
NAVY = np.array([10, 15, 28], np.float32) / 255.0
LADDER = ["iron", "bronze", "silver", "gold", "platinum", "emerald", "diamond", "master",
          "grandmaster", "challenger"]
RING = 0.56          # the core ring's outer diameter, as a share of the canvas


def smoothstep(a, b, v):
    t = np.clip((v - a) / (b - a), 0, 1)
    return t * t * (3 - 2 * t)


# ---------------------------------------------------------------- cut out
def cut(path):
    """The painting as straight-alpha RGBA floats, same size, background removed."""
    rgb = np.asarray(Image.open(path).convert("RGB"), np.float32)
    h, w, _ = rgb.shape
    k = w / 2048.0
    edge = np.concatenate([rgb[:8].reshape(-1, 3), rgb[-8:].reshape(-1, 3),
                           rgb[:, :8].reshape(-1, 3), rgb[:, -8:].reshape(-1, 3)])
    bg = np.median(edge, axis=0)
    d = np.sqrt(((ndi.gaussian_filter(rgb, (1.2 * k, 1.2 * k, 0)) - bg) ** 2).sum(2))
    near = d < 17
    lab, n = ndi.label(near)
    border = np.unique(np.concatenate([lab[0], lab[-1], lab[:, 0], lab[:, -1]]))
    is_bg = np.isin(lab, border[border > 0])
    # enclosed gaps: flat, exactly the background colour, and not a speck
    idx = np.arange(1, n + 1)
    area = ndi.sum(near, lab, idx)
    mean = ndi.mean(d, lab, idx)
    for i in idx[(area > 500 * k * k) & (mean < 8.5)]:
        if i not in border:
            is_bg |= lab == i
    band = ndi.binary_dilation(is_bg, iterations=max(2, int(12 * k)))
    alpha = np.where(band, smoothstep(13, 40, d), 1.0)
    alpha[is_bg & (d < 13)] = 0
    # take the navy out of the half-transparent edge pixels
    a = alpha[..., None]
    out = np.where(a > 0.02, (rgb - (1 - a) * bg) / np.maximum(a, 0.02), rgb)
    # painted glows (the light around a gem): on navy they are "navy plus light". Keep
    # only the light, so the glow also works on a light page instead of being a dark blob.
    # A glow is smooth, brighter than the background, and joined to the background
    # without crossing an edge.
    soft = ndi.gaussian_filter(rgb, (2 * k, 2 * k, 0))
    slope = np.max([ndi.gaussian_gradient_magnitude(rgb[..., c], 2 * k) for c in range(3)], axis=0) * k
    lift = soft - bg
    maybe = (slope < 2.2) & (lift.min(2) > -5) & (d < 130) & ~is_bg
    lab2, _ = ndi.label(maybe | is_bg)
    joined = np.isin(lab2, np.unique(lab2[is_bg]))
    reach = ndi.distance_transform_edt(~is_bg) < 190 * k
    glow = joined & maybe & reach
    glow = ndi.binary_opening(glow, iterations=2)
    ga = np.clip(1.5 * (lift / (255 - bg)).max(2), 0, 1) * smoothstep(8, 30, d)
    w = ndi.gaussian_filter(glow.astype(np.float32), 1.5 * k)[..., None]      # no hard seam
    gcol = bg + lift / np.maximum(ga[..., None] / 1.0, 0.03)
    out = out * (1 - w) + gcol * w
    alpha = alpha * (1 - w[..., 0]) + ga * w[..., 0]
    return np.dstack([np.clip(out, 0, 255) / 255.0, alpha]).astype(np.float32)


def find_ring(alpha):
    """Centre and radius (in pixels) of the core ring's outer edge: the circle where the
    most angles go from solid just inside to empty just outside."""
    h, w = alpha.shape
    f = 4
    a = ndi.zoom((alpha > 0.5).astype(np.float32), 1 / f, order=1)
    hh, ww = a.shape
    ang = np.linspace(0, 2 * np.pi, 240, endpoint=False)
    ca, sa = np.cos(ang), np.sin(ang)

    def best(cxs, cys, rs, gap):
        top = (-1, 0, 0, 0)
        for cy in cys:
            for cx in cxs:
                x = cx + rs[:, None] * ca
                y = cy + rs[:, None] * sa
                prof = ndi.map_coordinates(a, [y.ravel(), x.ravel()], order=1, mode="constant").reshape(len(rs), -1)
                inner, outer = prof[:-2 * gap], prof[2 * gap:]
                score = (inner * (1 - outer)).mean(1)          # solid inside AND empty outside
                i = int(score.argmax())
                if score[i] > top[0]:
                    top = (float(score[i]), cx, cy, float(rs[i + gap]))
        return top

    rs = np.arange(0.20 * ww, 0.44 * ww, 1.0)
    c0 = (ww / 2, hh / 2)
    _, cx, cy, r = best(np.arange(c0[0] - 24, c0[0] + 25, 4), np.arange(c0[1] - 40, c0[1] + 41, 4), rs, 2)
    rs = np.arange(r - 8, r + 8, 0.5)
    score, cx, cy, r = best(np.arange(cx - 4, cx + 4.5, 1), np.arange(cy - 4, cy + 4.5, 1), rs, 3)
    return cx * f, cy * f, r * f, score


def line_up(rgba, ring, size=1024):
    """Scale and move so the ring is RING of the canvas and centred."""
    cx, cy, r, _ = ring
    s = RING * size / (2 * r)
    im = Image.fromarray((np.clip(rgba, 0, 1) * 255 + 0.5).astype(np.uint8), "RGBA")
    # premultiply so transparent pixels do not bleed colour when resampled
    pm = np.asarray(im, np.float32) / 255.0
    pm[..., :3] *= pm[..., 3:4]
    pm = Image.fromarray((pm * 255 + 0.5).astype(np.uint8), "RGBA")
    inv = 1 / s
    out = pm.transform((size, size), Image.AFFINE,
                       (inv, 0, cx - inv * size / 2, 0, inv, cy - inv * size / 2), resample=Image.BICUBIC)
    if s < 0.7:                                                 # a big reduction: go through LANCZOS
        big = pm.resize((round(pm.width * s * 2), round(pm.height * s * 2)), Image.LANCZOS)
        out = big.transform((size, size), Image.AFFINE,
                            (2, 0, cx * s * 2 - size, 0, 2, cy * s * 2 - size), resample=Image.BICUBIC)
    o = np.asarray(out, np.float32) / 255.0
    a = o[..., 3:4]
    o[..., :3] = np.where(a > 0.004, o[..., :3] / np.maximum(a, 0.004), 0)
    ys, xs = np.where(o[..., 3] > 0.03)
    box = (int(xs.min()), int(ys.min()), int(xs.max()), int(ys.max()))
    return Image.fromarray((np.clip(o, 0, 1) * 255 + 0.5).astype(np.uint8), "RGBA"), box


def shrink(im, size):
    """Resize an RGBA picture without dark or light fringes (colour is weighted by alpha)."""
    a = np.asarray(im, np.float32) / 255.0
    a[..., :3] *= a[..., 3:4]
    small = Image.fromarray((a * 255 + 0.5).astype(np.uint8), "RGBA").resize((size, size), Image.LANCZOS)
    o = np.asarray(small, np.float32) / 255.0
    al = o[..., 3:4]
    o[..., :3] = np.where(al > 0.004, o[..., :3] / np.maximum(al, 0.004), 0)
    return Image.fromarray((np.clip(o, 0, 1) * 255 + 0.5).astype(np.uint8), "RGBA")


# ---------------------------------------------------------------- shine
def star(r):
    """A four-point glint."""
    y, x = np.mgrid[-r:r + 1, -r:r + 1].astype(np.float32)
    d = np.hypot(x, y)
    core = np.exp(-(d / (0.16 * r)) ** 2)
    rays = np.exp(-(np.abs(x) / (0.05 * r)) ** 2) * np.exp(-(np.abs(y) / (0.55 * r)) ** 2) \
        + np.exp(-(np.abs(y) / (0.05 * r)) ** 2) * np.exp(-(np.abs(x) / (0.55 * r)) ** 2)
    return np.clip(core + 0.8 * rays, 0, 1)


class Shine:
    """Everything the animation needs, worked out once per emblem."""

    def __init__(self, emblem, size=512, seed=0):
        im = np.asarray(shrink(emblem, size), np.float32) / 255.0
        self.rgb, self.a, self.size = im[..., :3], im[..., 3], size
        mx, mn = self.rgb.max(2), self.rgb.min(2)
        self.lum = self.rgb @ np.array([0.3, 0.59, 0.11], np.float32)
        sat = (mx - mn) / (mx + 1e-4)
        # what catches a passing light: bright, smooth surfaces more than dark recesses
        self.gloss = (0.10 + 0.9 * smoothstep(0.18, 0.85, self.lum)) * self.a
        # what glows by itself: gems, embers, magic (bright and saturated)
        g = self.rgb * (smoothstep(0.45, 0.8, sat) * smoothstep(0.45, 0.85, mx) * self.a)[..., None]
        s = size / 512
        self.glow = sum(w * np.dstack([ndi.gaussian_filter(g[..., c], sig * s) for c in range(3)])
                        for w, sig in ((0.9, 3), (0.7, 9), (0.5, 22)))
        # glints sit on the brightest small highlights
        hl = ndi.gaussian_filter(self.lum * self.a, 1.5 * s)
        peaks = (hl == ndi.maximum_filter(hl, size=int(46 * s))) & (hl > max(0.6, np.quantile(hl[self.a > 0.5], 0.985)))
        ys, xs = np.where(peaks)
        order = np.argsort(-hl[ys, xs])[:9]
        rng = np.random.default_rng(seed)
        self.glints = [(int(xs[i]), int(ys[i]), rng.uniform(0, 1), rng.uniform(0.6, 1.0)) for i in order]
        self.star = star(int(26 * s))
        y, x = np.mgrid[0:size, 0:size].astype(np.float32) / size
        self.diag = 0.62 * x + 0.78 * y                           # the sheen travels down and right

    def frame(self, t):
        """t in 0..1, loops. Returns straight-alpha RGBA floats."""
        rgb = self.rgb.copy()
        # 1. a soft wide sheen, then a thin bright one just behind it
        pos = -0.35 + 2.1 * ((t * 1.0) % 1.0)
        for width, power, delay in ((0.16, 0.22, 0.0), (0.035, 0.46, 0.07)):   # as Crest.band in the app
            band = np.exp(-((self.diag - (pos - delay)) / width) ** 2)
            rgb += (band * self.gloss * power)[..., None] * (0.55 + 0.45 * self.rgb / (self.rgb.max(2, keepdims=True) + 1e-4))
        # 2. gems and glows breathe
        rgb += self.glow * (0.38 + 0.30 * math.sin(2 * math.pi * t))
        # 3. glints twinkle, each on its own beat
        r = self.star.shape[0] // 2
        halo = np.zeros((self.size, self.size), np.float32)
        for x, y, phase, amp in self.glints:
            k = max(0.0, math.sin(2 * math.pi * (t + phase))) ** 6 * amp
            if k < 0.02:
                continue
            x0, y0 = x - r, y - r
            xs0, ys0 = max(0, x0), max(0, y0)
            xs1, ys1 = min(self.size, x0 + 2 * r + 1), min(self.size, y0 + 2 * r + 1)
            halo[ys0:ys1, xs0:xs1] += k * self.star[ys0 - y0:ys1 - y0, xs0 - x0:xs1 - x0]
        rgb += halo[..., None] * np.array([1.0, 0.97, 0.9], np.float32)
        alpha = np.clip(self.a + 0.9 * halo + 0.5 * self.glow.max(2), 0, 1)
        return np.clip(rgb, 0, 1), alpha

    def on_navy(self, t):
        rgb, a = self.frame(t)
        out = rgb * a[..., None] + NAVY * (1 - a[..., None])
        return (np.clip(out, 0, 1) * 255 + 0.5).astype(np.uint8)


def encode(frames, path, fps=24):
    h, w, _ = frames[0].shape
    p = subprocess.Popen(["ffmpeg", "-loglevel", "error", "-y", "-f", "rawvideo", "-pix_fmt", "rgb24",
                          "-s", f"{w}x{h}", "-r", str(fps), "-i", "-", "-c:v", "libx264", "-preset", "veryfast",
                          "-crf", "18", "-pix_fmt", "yuv420p", str(path)], stdin=subprocess.PIPE)
    for f in frames:
        p.stdin.write(np.ascontiguousarray(f).tobytes())
    p.stdin.close()
    p.wait()


# ---------------------------------------------------------------- sheets
def font(size):
    try:
        return ImageFont.truetype("/usr/share/fonts/truetype/dejavu/DejaVuSans.ttf", size)
    except OSError:
        return ImageFont.load_default()


def imageset(name, im):
    """One picture as an asset-catalog image set."""
    d = ASSETS / f"{name}.imageset"
    d.mkdir(parents=True, exist_ok=True)
    im.save(d / f"{name}.png", optimize=True)
    (d / "Contents.json").write_text(json.dumps({
        "images": [{"filename": f"{name}.png", "idiom": "universal"}],
        "info": {"author": "xcode", "version": 1}}, indent=1) + "\n")


def app_assets(rank, emblem, seed):
    """What the Mac app draws for one rank. Returns the glint points for the Swift table."""
    tier = rank.capitalize()
    imageset(f"Rank{tier}", shrink(emblem, 512))
    imageset(f"Rank{tier}Small", shrink(emblem, 192))
    s = Shine(emblem, 256, seed=seed)
    # the gloss map: where a passing light shows, in the colour it shows there
    tint = 0.55 + 0.45 * s.rgb / (s.rgb.max(2, keepdims=True) + 1e-4)
    imageset(f"Rank{tier}Gloss", Image.fromarray(
        (np.dstack([tint, np.clip(s.gloss, 0, 1)]) * 255 + 0.5).astype(np.uint8), "RGBA"))
    # the glow map: light that gems and magic give off, to be added on top
    peak = np.clip(s.glow.max(2), 0, 1)
    colour = np.clip(s.glow / np.maximum(s.glow.max(2, keepdims=True), 1e-3), 0, 1)
    imageset(f"Rank{tier}Glow", Image.fromarray(
        (np.dstack([colour, peak]) * 255 + 0.5).astype(np.uint8), "RGBA"))
    big = Shine(emblem, 512, seed=seed)
    return [(x / 512, y / 512, ph, amp) for x, y, ph, amp in big.glints]


def swift_table(glints):
    lines = ["// Made by apple/Art/rank_emblems.py from the rank paintings. Do not edit by hand.",
             "// Where the small glints sit on each rank emblem: x and y are shares of the emblem",
             "// picture, phase is when the glint peaks in its loop, amp is how bright it gets.",
             "", "let RANK_GLINTS: [String: [RankGlint]] = ["]
    for rank, pts in glints:
        row = ", ".join(f".init(x: {x:.3f}, y: {y:.3f}, phase: {ph:.2f}, amp: {amp:.2f})" for x, y, ph, amp in pts)
        lines.append(f'    "{rank.capitalize()}": [{row}],')
    lines.append("]")
    (ASSETS.parent.parent / "Art" / "RankEmblemData.swift").write_text("\n".join(lines) + "\n")


def on(im, size, colour):
    t = shrink(im, size)
    back = Image.new("RGB", (size, size), colour)
    back.paste(t, (0, 0), t)
    return back


def main():
    out = Path(sys.argv[1] if len(sys.argv) > 1 else "/tmp/rank-emblems")
    out.mkdir(parents=True, exist_ok=True)
    DST.mkdir(exist_ok=True)
    want = [r.lower() for r in sys.argv[2:]] or LADDER
    navy = tuple(int(c * 255) for c in NAVY)
    done, glints, checks = [], [], []
    for i, rank in enumerate(want):
        srcs = sorted(SRC.glob(f"{rank}.*"))
        if not srcs:
            print(f"{rank}: no source, skipped")
            continue
        rgba = cut(srcs[0])
        ring = find_ring(rgba[..., 3])
        emblem, box = line_up(rgba, ring)
        emblem.save(DST / f"{rank}.png", optimize=True)
        edge = [n for n, hit in zip(("left", "top", "right", "bottom"),
                                    (box[0] <= 1, box[1] <= 1, box[2] >= 1022, box[3] >= 1022)) if hit]
        print(f"{rank}: ring {2 * ring[2] / rgba.shape[1]:.0%} of the painting, now {RING:.0%}; "
              f"emblem spans {(box[2] - box[0]) / 1024:.0%} x {(box[3] - box[1]) / 1024:.0%}"
              + (f"; CUT OFF at the {', '.join(edge)} edge" if edge else ""), flush=True)
        if ASSETS.exists():
            glints.append((rank, app_assets(rank, emblem, LADDER.index(rank) if rank in LADDER else i)))
        # the check picture: the cut-out on a loud colour with the ring that was found
        chk = on(emblem, 400, (200, 40, 160))
        ImageDraw.Draw(chk).ellipse([200 - RING * 200, 200 - RING * 200, 200 + RING * 200, 200 + RING * 200],
                                    outline=(0, 255, 0), width=2)
        checks.append(chk)
        done.append((rank, emblem))
    if glints and len(glints) == len(LADDER):
        swift_table(glints)

    cols = 5 if len(done) > 5 else len(done)
    rows = math.ceil(len(done) / cols)
    sheet = Image.new("RGB", (cols * 400, rows * 400))
    for j, c in enumerate(checks):
        sheet.paste(c, ((j % cols) * 400, (j // cols) * 400))
    sheet.save(out / "rings.png")

    n, fps = 72, 24
    cell = 384
    for i, (rank, e) in enumerate(done):
        s = Shine(e, 512, seed=i)
        encode([s.on_navy(k / n) for k in range(n)], out / f"{rank}-shine.mp4", fps)
    small = [(rank, Shine(e, cell, seed=i)) for i, (rank, e) in enumerate(done)]
    f = font(22)
    grid = []
    for i in range(n):
        sheet = Image.new("RGB", (cols * cell, rows * (cell + 44)), navy)
        d = ImageDraw.Draw(sheet)
        for j, (rank, s) in enumerate(small):
            x, y = (j % cols) * cell, (j // cols) * (cell + 44)
            sheet.paste(Image.fromarray(s.on_navy(((i / n) + 0.07 * j) % 1.0)), (x, y))
            label = rank.capitalize()
            d.text((x + (cell - d.textlength(label, font=f)) / 2, y + cell + 2), label, fill=(190, 198, 214), font=f)
        grid.append(np.asarray(sheet))
    encode(grid, out / "ladder-shine.mp4", fps)
    Image.fromarray(grid[int(n * 0.3)]).save(out / "ladder.png")

    # the sizes the app uses, on the dark page and on a light page
    sizes = (200, 92, 52, 26)
    w = 216
    sheet = Image.new("RGB", (len(done) * w, 2 * (sum(sizes) + 20 * len(sizes) + 10)), navy)
    half = sheet.height // 2
    ImageDraw.Draw(sheet).rectangle([0, half, sheet.width, sheet.height], fill=(242, 242, 238))
    for band, colour in ((0, navy), (half, (242, 242, 238))):
        for j, (rank, e) in enumerate(done):
            y = band + 14
            for sz in sizes:
                sheet.paste(on(e, sz, colour), (j * w + (w - sz) // 2, y))
                y += sz + 20
    sheet.save(out / "small.png")
    print("wrote", out)


if __name__ == "__main__":
    main()
