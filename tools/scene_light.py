"""
The break scenes' light (docs/BREAK_THEMES.md, "How to check it"). docs/BREAK_RESEARCH.md,
section 1: the brightest area of a scene stays below about 85% white, so the break screen suits a
dim room.

Reads the break shots (./build.sh breakshots) and prints, for each scene, its brightest area (the
luminance averaged over squares about 20 points wide, so a star or a spark does not count) and its
mean luminance, with PASS or FAIL against the limit. Needs numpy and Pillow.

Usage: python3 tools/scene_light.py apple/build-output/breakshots
"""
import sys
from pathlib import Path

LIMIT = 0.85


def brightest_area(lum, box):
    """The largest mean of `lum` (a 2-D array of 0 to 1) over box-by-box squares."""
    import numpy as np
    h, w = lum.shape
    if h < box or w < box:
        return float(lum.mean())
    c = np.cumsum(np.cumsum(np.pad(lum, ((1, 0), (1, 0))), axis=0), axis=1)
    sums = c[box:, box:] - c[:-box, box:] - c[box:, :-box] + c[:-box, :-box]
    return float(sums.max() / (box * box))


def luminance(path):
    """A picture's luminance, 0 to 1 (ITU-R BT.601 weights)."""
    import numpy as np
    from PIL import Image
    rgb = np.asarray(Image.open(path).convert("RGB"), dtype=float) / 255
    return rgb[..., 0] * 0.299 + rgb[..., 1] * 0.587 + rgb[..., 2] * 0.114


def main(argv):
    if len(argv) < 2:
        print(__doc__.strip())
        return 2
    folder = Path(argv[1])
    shots = sorted(folder.glob("break-*.png"))
    if not shots:
        print(f"no break shots in {folder}")
        return 1
    worst = {}
    for p in shots:
        theme = p.stem.split("-")[1]
        lum = luminance(p)
        box = max(8, lum.shape[1] // 72)   # about 20 points on a 1440-point-wide shot
        bright, mean = brightest_area(lum, box), float(lum.mean())
        if theme not in worst or bright > worst[theme][0]:
            worst[theme] = (bright, mean, p.name)
    failed = 0
    print("theme\tbrightest\tmean\tshot\tresult")
    for theme, (bright, mean, name) in worst.items():
        ok = bright < LIMIT
        failed += 0 if ok else 1
        print(f"{theme}\t{bright * 100:.1f}%\t{mean * 100:.1f}%\t{name}\t{'PASS' if ok else 'FAIL'}")
    return 1 if failed else 0


if __name__ == "__main__":
    sys.exit(main(sys.argv))
