# Season art for the Mac app (SeasonLook.swift). Two jobs:
#
#   python3 tools/season_art.py tiles   Art/SeasonTextures/raw -> Art/SeasonTiles
#   python3 tools/season_art.py scenes  build-output/breakshots -> Art/SeasonScenes
#
# tiles: ComfyUI photos of 18 materials (Juggernaut XL v9, 768 px; the raw photos stay on this
# Mac in Art/SeasonTextures/raw, not in Git) become seamless grey tiles centred on mid grey.
# A high-pass first (the photo's uneven light would show as blocks when tiled), then the same
# strength for every texture, then the half-shift blend that makes the edges meet. The app turns
# the grey into light and shade (SeasonTiles.emboss).
#
# scenes: a wide band from each painted break scene (./build.sh breakshots, 2880 x 1800), for
# the Season page. A scene can give two bands (its sky, its ground); the middle of each is
# where its subject sits.
import os
import sys

import numpy as np
from PIL import Image, ImageFilter

# band name: (scene, the band's middle as a share of the height)
BANDS = {
    "petals": ("petals", 0.60), "shore": ("shore", 0.38), "shore-sea": ("shore", 0.56),
    "rain": ("rain", 0.50), "aurora": ("aurora", 0.42), "fireflies": ("fireflies", 0.56),
    "deep": ("deep", 0.42), "dunes": ("dunes", 0.38), "dunes-low": ("dunes", 0.64),
    "koi": ("koi", 0.50), "hearth": ("hearth", 0.68), "snow": ("snow", 0.52),
}


def tiles(src, dst):
    os.makedirs(dst, exist_ok=True)
    for f in sorted(os.listdir(src)):
        if not f.endswith(".png"):
            continue
        im = Image.open(os.path.join(src, f)).convert("L")
        a = np.asarray(im).astype(np.float32)
        low = np.asarray(im.filter(ImageFilter.GaussianBlur(40))).astype(np.float32)
        a = a - low                                  # high-pass: no slow light changes
        a = a / (a.std() + 1e-6) * 34.0              # the same strength for every texture
        h, w = a.shape
        b = np.roll(np.roll(a, h // 2, axis=0), w // 2, axis=1)
        y = np.minimum(np.arange(h), h - 1 - np.arange(h)) / (h / 2)
        x = np.minimum(np.arange(w), w - 1 - np.arange(w)) / (w / 2)
        wy = np.clip((y - 0.15) / 0.55, 0, 1)
        wx = np.clip((x - 0.15) / 0.55, 0, 1)
        wy = wy * wy * (3 - 2 * wy)
        wx = wx * wx * (3 - 2 * wx)
        m = np.outer(wy, wx)
        c = np.clip(a * m + b * (1 - m) + 128.0, 0, 255)
        out = Image.fromarray(c.astype(np.uint8)).resize((512, 512), Image.LANCZOS)
        name = os.path.splitext(f)[0]
        path = os.path.join(dst, name + ".jpg")
        out.save(path, quality=82, optimize=True)
        o = np.asarray(out).astype(np.float32)
        r1 = np.abs(o[:, 0] - o[:, -1]).mean() / np.abs(np.diff(o, axis=1)).mean()
        r2 = np.abs(o[0] - o[-1]).mean() / np.abs(np.diff(o, axis=0)).mean()
        print(f"{name:10} seam ratio lr {r1:4.2f} tb {r2:4.2f} std {o.std():5.1f} kb {os.path.getsize(path) // 1024}")


def scenes(src, dst):
    os.makedirs(dst, exist_ok=True)
    for name, (theme, mid) in BANDS.items():
        im = Image.open(os.path.join(src, f"break-{theme}-163.png")).convert("RGB")
        w, h = im.size
        band = round(w * 0.2222)                     # 4.5 : 1
        top = int(min(max(0, mid * h - band / 2), h - band))
        out = im.crop((0, top, w, top + band)).resize((2400, 533), Image.LANCZOS)
        path = os.path.join(dst, name + ".jpg")
        out.save(path, quality=80, optimize=True, progressive=True)
        print(f"{name:10} rows {top}-{top + band} kb {os.path.getsize(path) // 1024}")


if __name__ == "__main__":
    job = sys.argv[1] if len(sys.argv) > 1 else ""
    if job == "tiles":
        tiles(sys.argv[2] if len(sys.argv) > 2 else "Art/SeasonTextures/raw", sys.argv[3] if len(sys.argv) > 3 else "Art/SeasonTiles")
    elif job == "scenes":
        scenes(sys.argv[2] if len(sys.argv) > 2 else "build-output/breakshots", sys.argv[3] if len(sys.argv) > 3 else "Art/SeasonScenes")
    else:
        print(__doc__ or "usage: season_art.py tiles|scenes [src] [dst]")
        sys.exit(1)
