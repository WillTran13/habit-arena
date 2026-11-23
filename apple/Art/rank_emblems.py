"""Rank emblems from Will's finished paintings: cut out, squared, and made to shine.

Input: one painting per rank (ranks/source/<rank>.jpg or .png), an emblem on a dark
background with smoke and sparks.
Output, per rank:
  ranks/<rank>.png           the emblem alone, transparent, 1024 x 1024
  OUT/<rank>-shine.mp4       a 3-second loop on the app's navy: a sheen sweeps across,
                             the gems and glows pulse, glints twinkle on the highlights
and OUT/ladder.png, OUT/ladder-shine.mp4, OUT/small.png (128, 64, 32 px check).

The cut: rembg (isnet-general-use) finds the emblem. Its mask is soft inside dark
parts of an emblem, so the mask is hardened: strict at the outer edge (no background
haze), lenient inside the silhouette (dark plates stay solid, real gaps stay open).

Run:  python3 rank_emblems.py OUT_DIR [rank ...]
Needs: rembg, onnxruntime, numpy, scipy, Pillow, ffmpeg.
"""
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
NAVY = np.array([10, 15, 28], np.float32) / 255.0
LADDER = ["iron", "bronze", "silver", "gold", "platinum", "emerald", "diamond", "master",
          "grandmaster", "challenger"]


def smoothstep(a, b, v):
    t = np.clip((v - a) / (b - a), 0, 1)
    return t * t * (3 - 2 * t)


# ---------------------------------------------------------------- cut out
_session = None


def raw_mask(im):
    global _session
    from rembg import new_session, remove
    if _session is None:
        _session = new_session("isnet-general-use")
    return np.asarray(remove(im, session=_session, only_mask=True).convert("L"), np.float32) / 255.0


def refine(a):
    """Harden the model's soft mask (see the note at the top)."""
    k = a.shape[1] / 2576.0
    a = ndi.gaussian_filter(a, 1.2 * k)
    hard = ndi.binary_closing(a > 0.5, iterations=max(1, int(5 * k)))
    lab, n = ndi.label(hard)
    if n > 1:                                                   # drop stray specks of background
        sizes = ndi.sum(hard, lab, range(1, n + 1))
        hard = np.isin(lab, [i + 1 for i, s in enumerate(sizes) if s > 0.004 * sizes.max()])
    solid = ndi.binary_fill_holes(hard)
    inside = smoothstep(3 * k, 16 * k, ndi.distance_transform_edt(solid))
    strict = smoothstep(0.42, 0.72, a)
    lenient = smoothstep(0.10, 0.36, a)
    out = (strict * (1 - inside) + lenient * inside) * ndi.binary_dilation(solid, iterations=2)
    holes = (out < 0.5) & solid                                 # pinholes inside are not gaps
    lab, n = ndi.label(holes)
    if n:
        sizes = ndi.sum(holes, lab, range(1, n + 1))
        out[np.isin(lab, [i + 1 for i, s in enumerate(sizes) if s < 900 * k * k])] = 1.0
    return np.clip(out, 0, 1)


def cut(path, size=1024, margin=0.035):
    im = Image.open(path).convert("RGB")
    alpha = refine(raw_mask(im))
    rgba = np.dstack([np.asarray(im, np.float32) / 255.0, alpha])
    ys, xs = np.where(alpha > 0.05)
    x0, x1, y0, y1 = xs.min(), xs.max() + 1, ys.min(), ys.max() + 1
    side = int(max(x1 - x0, y1 - y0) * (1 + 2 * margin))
    canvas = np.zeros((side, side, 4), np.float32)
    ox, oy = (side - (x1 - x0)) // 2, (side - (y1 - y0)) // 2
    canvas[oy:oy + y1 - y0, ox:ox + x1 - x0] = rgba[y0:y1, x0:x1]
    out = Image.fromarray((canvas * 255 + 0.5).astype(np.uint8), "RGBA").resize((size, size), Image.LANCZOS)
    touches = [name for name, hit in (("top", y0 <= 6), ("bottom", y1 >= alpha.shape[0] - 6),
                                      ("left", x0 <= 6), ("right", x1 >= alpha.shape[1] - 6)) if hit]
    return out, touches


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
        im = np.asarray(emblem.resize((size, size), Image.LANCZOS), np.float32) / 255.0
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
        for width, power, delay in ((0.16, 0.30, 0.0), (0.035, 0.55, 0.07)):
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


def main():
    out = Path(sys.argv[1] if len(sys.argv) > 1 else "/tmp/rank-emblems")
    out.mkdir(parents=True, exist_ok=True)
    DST.mkdir(exist_ok=True)
    want = [r.lower() for r in sys.argv[2:]] or LADDER
    done = []
    for rank in want:
        srcs = sorted(SRC.glob(f"{rank}.*"))
        if not srcs:
            print(f"{rank}: no source, skipped")
            continue
        emblem, touches = cut(srcs[0])
        emblem.save(DST / f"{rank}.png")
        print(f"{rank}: cut" + (f" (the painting is cropped at the {', '.join(touches)} edge)" if touches else ""), flush=True)
        done.append((rank, emblem))

    n, fps = 72, 24
    cell = 384
    shines = [(rank, Shine(e, 512, seed=i)) for i, (rank, e) in enumerate(done)]
    for rank, s in shines:
        encode([s.on_navy(i / n) for i in range(n)], out / f"{rank}-shine.mp4", fps)
    small = [(rank, Shine(e, cell, seed=i)) for i, (rank, e) in enumerate(done)]
    cols = 5 if len(small) > 5 else len(small)
    rows = math.ceil(len(small) / cols)
    f = font(22)
    grid = []
    for i in range(n):
        sheet = Image.new("RGB", (cols * cell, rows * (cell + 44)), tuple(int(c * 255) for c in NAVY))
        d = ImageDraw.Draw(sheet)
        for j, (rank, s) in enumerate(small):
            x, y = (j % cols) * cell, (j // cols) * (cell + 44)
            sheet.paste(Image.fromarray(s.on_navy(((i / n) + 0.07 * j) % 1.0)), (x, y))
            label = rank.capitalize()
            d.text((x + (cell - d.textlength(label, font=f)) / 2, y + cell + 6), label, fill=(190, 198, 214), font=f)
        grid.append(np.asarray(sheet))
    encode(grid, out / "ladder-shine.mp4", fps)
    Image.fromarray(grid[int(n * 0.3)]).save(out / "ladder.png")

    sizes = (128, 64, 32)
    sheet = Image.new("RGB", (len(done) * 150, sum(sizes) + 70), tuple(int(c * 255) for c in NAVY))
    for j, (rank, e) in enumerate(done):
        y = 14
        for s in sizes:
            t = e.resize((s, s), Image.LANCZOS)
            sheet.paste(t, (j * 150 + (150 - s) // 2, y), t)
            y += s + 18
    sheet.save(out / "small.png")
    print("wrote", out)


if __name__ == "__main__":
    main()
