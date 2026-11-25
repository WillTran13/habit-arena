# Layers that hold only part of the painting are stored cropped to what they hold, with their
# place in the painting (frame pixels: x, y, width, height) in <scene>/place.json, and drawn
# there (PaintedScenes: Painter.at). A cropped layer keeps a clear margin of 4 pixels, so drawn
# scaled it reads the same pixels the whole layer would. Used by fronts.py and lights.py.
import json, os
import numpy as np
from PIL import Image

W, H = 2624, 1632
MARGIN = 4


def _book(folder):
    p = os.path.join(folder, 'place.json')
    return (json.load(open(p)) if os.path.exists(p) else {}), p


def save(rgba, path):
    """Saves a layer the size of the painting (H x W x 4, uint8): cropped when what it holds
    covers under three quarters of it, else whole."""
    folder, name = os.path.split(path)
    book, where = _book(folder)
    ys, xs = np.where(rgba[..., 3] > 0)
    x0, y0, x1, y1 = 0, 0, W, H
    if len(xs):
        x0, x1 = max(0, xs.min() - MARGIN), min(W, xs.max() + 1 + MARGIN)
        y0, y1 = max(0, ys.min() - MARGIN), min(H, ys.max() + 1 + MARGIN)
    if (x1 - x0) * (y1 - y0) < 0.75 * W * H:
        Image.fromarray(np.ascontiguousarray(rgba[y0:y1, x0:x1]), 'RGBA').save(path, optimize=True)
        book[name] = [int(x0), int(y0), int(x1 - x0), int(y1 - y0)]
    else:
        Image.fromarray(rgba, 'RGBA').save(path, optimize=True)
        book.pop(name, None)
    with open(where, 'w') as f:
        json.dump(dict(sorted(book.items())), f)
        f.write('\n')


def load(path):
    """A layer at the painting's size (RGBA, uint8), wherever it is stored."""
    folder, name = os.path.split(path)
    book, _ = _book(folder)
    im = np.asarray(Image.open(path).convert('RGBA'))
    if name not in book:
        return im
    x, y, w, h = book[name]
    whole = np.zeros((H, W, 4), np.uint8)
    whole[y:y + h, x:x + w] = im
    return whole
