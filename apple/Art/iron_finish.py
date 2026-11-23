"""Iron mask: from a ComfyUI render to the rank emblem.

The render (896 x 1152) was drawn on the design lines of iron_design.py, so the design's
own outline and eye holes cut it out exactly:
  - outside the outline: gone (the foundation face never shows, nor any background);
  - the eye holes: opened, so they show darkness, never eyes or stone;
  - a soft shadow just inside each eye hole and along the edge, for thickness.
Outputs:
  iron-emblem.png        the mask alone, transparent, 1024 x 1024 (the rank emblem)
  iron-emblem-navy.png   the same on the app's navy, with small sizes beside it (128, 64)
  iron-on-face.png       fit check: the mask on the foundation face it was designed on

Run:  python3 iron_finish.py RENDER.png OUT_DIR
"""
import sys
from pathlib import Path

import numpy as np
from PIL import Image, ImageDraw
from scipy.ndimage import distance_transform_edt, gaussian_filter

import iron_design as D

NAVY = (10, 15, 28)


def polygon_mask(polys, size, k, grow=0.0):
    """The polygons (design pixels) drawn at k times the design size."""
    im = Image.new("L", size, 0)
    d = ImageDraw.Draw(im)
    for p in polys:
        g = p.buffer(grow, join_style=2) if grow else p
        for part in getattr(g, "geoms", [g]):
            d.polygon([(float(x) * k, float(y) * k) for x, y in part.exterior.coords], fill=255)
    return np.asarray(im, np.float32) / 255.0


def finish(render_path, out):
    out.mkdir(parents=True, exist_ok=True)
    src = Image.open(render_path).convert("RGB")
    k = src.width / D.W                                       # 1 for a render, 4 after the upscale
    size = (round(D.W * k), round(D.H * k))
    rgb = np.asarray(src.resize(size, Image.LANCZOS), np.float32) / 255.0

    body = polygon_mask([D.OUTLINE], size, k, grow=2.0)
    eyes = polygon_mask([D.EYE_L, D.EYE_R], size, k, grow=-1.5)
    alpha = np.clip(body - eyes, 0, 1)
    alpha = gaussian_filter(alpha, 0.7 * k)                   # a clean, slightly soft cut

    # Thickness: shade the stone just inside every cut edge (eye holes and outline), more
    # on the side away from the light (light from the upper left).
    inside = alpha > 0.5
    dist = distance_transform_edt(inside) / k
    shade = np.exp(-dist / 5.0)
    gy, gx = np.gradient(gaussian_filter(inside.astype(np.float32), 2.0 * k))
    away = np.clip(0.5 - 0.7 * (gx * -0.7 + gy * -0.7) / (np.hypot(gx, gy) + 1e-6), 0.2, 1.0)
    rgb = rgb * (1 - 0.45 * (shade * away)[..., None])

    rgba = np.dstack([rgb, alpha])
    full = Image.fromarray((np.clip(rgba, 0, 1) * 255 + 0.5).astype(np.uint8), "RGBA")

    # The emblem: crop to the mask with a margin, square, 1024.
    ys, xs = np.where(alpha > 0.02)
    x0, x1, y0, y1 = xs.min(), xs.max(), ys.min(), ys.max()
    side = int(max(x1 - x0, y1 - y0) * 1.12)
    W, H = size
    cx, cy = (x0 + x1) // 2, (y0 + y1) // 2
    box = (cx - side // 2, cy - side // 2, cx - side // 2 + side, cy - side // 2 + side)
    canvas = Image.new("RGBA", (side, side), (0, 0, 0, 0))
    canvas.paste(full.crop((max(box[0], 0), max(box[1], 0), min(box[2], W), min(box[3], H))),
                 (max(-box[0], 0), max(-box[1], 0)))
    emblem = canvas.resize((1024, 1024), Image.LANCZOS)
    emblem.save(out / "iron-emblem.png")
    if side >= 2048:
        canvas.resize((2048, 2048), Image.LANCZOS).save(out / "iron-emblem-2048.png")

    # On the app's navy, with the small sizes it must survive.
    sheet = Image.new("RGB", (1024 + 40 + 128 + 40 + 64 + 40, 1024), NAVY)
    big = Image.new("RGB", (1024, 1024), NAVY)
    big.paste(emblem, (0, 0), emblem)
    sheet.paste(big, (0, 0))
    for s, x in ((128, 1064), (64, 1232)):
        small = Image.new("RGB", (s, s), NAVY)
        e = emblem.resize((s, s), Image.LANCZOS)
        small.paste(e, (0, 0), e)
        sheet.paste(small, (x, 512 - s // 2))
    sheet.save(out / "iron-emblem-navy.png")

    # Fit check: the mask on the face it was designed on.
    face = Image.open(D.FACE).convert("RGBA").resize(size, Image.LANCZOS)
    face.alpha_composite(full)
    face.convert("RGB").resize((D.W, D.H), Image.LANCZOS).save(out / "iron-on-face.png")
    return out


if __name__ == "__main__":
    finish(Path(sys.argv[1]), Path(sys.argv[2] if len(sys.argv) > 2 else "/tmp/iron-final"))
    print("done")
