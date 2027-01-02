"""Cuts a painted sheet of square icons on black into files.

    python tools/cut_icon_sheet.py <sheet.jpg> <columns> <rows> <folder> <name of the first icon> <name of the second> ...
"""
import os
import sys

import numpy as np
from PIL import Image

SIDE = 192


def runs(lit, count):
    """The `count` longest stretches of a profile in which something is painted, in their order."""
    edges = np.flatnonzero(np.diff(np.concatenate(([0], lit.astype(int), [0]))))
    found = sorted(zip(edges[::2], edges[1::2]), key=lambda run: run[0] - run[1])[:count]
    return sorted(found)


def main():
    path, columns, rows, folder = sys.argv[1], int(sys.argv[2]), int(sys.argv[3]), sys.argv[4]
    names = sys.argv[5:]
    image = Image.open(path).convert("RGB")
    light = np.asarray(image).max(axis=2)
    painted = light > 14
    xs, ys = runs(painted.mean(axis=0) > 0.12, columns), runs(painted.mean(axis=1) > 0.12, rows)
    assert len(xs) == columns and len(ys) == rows and len(names) == columns * rows, (xs, ys, len(names))
    os.makedirs(folder, exist_ok=True)
    for number, name in enumerate(names):
        (left, right), (top, bottom) = xs[number % columns], ys[number // columns]
        inset = round((right - left) * 0.03)  # The soft edge of the painting stays outside.
        cut = image.crop((left + inset, top + inset, right - inset, bottom - inset))
        cut.resize((SIDE, SIDE), Image.LANCZOS).save(os.path.join(folder, name + ".png"), optimize=True)
        print(name, (left, top, right, bottom))


main()
