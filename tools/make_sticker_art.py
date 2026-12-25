"""Cuts a sheet of 4 x 2 stickers on plain green into assets/ui/stickers/<name>.webp.
python tools/make_sticker_art.py <sheet> [names in reading order]"""
import os, sys
import numpy as np
from PIL import Image

OUT = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "assets", "ui", "stickers")
NAMES = sys.argv[2:] or ["laugh", "well_played", "cry", "angry", "love", "huh", "sleepy", "cool"]
im = np.asarray(Image.open(sys.argv[1]).convert("RGB")).astype(float)
green = np.median(im[:12].reshape(-1, 3), axis=0)
far = green[1] - max(green[0], green[2])
a = np.clip(1.06 - 1.12 * np.clip((im[..., 1] - im[..., [0, 2]].max(-1)) / far, 0, 1), 0, 1)
rgb = np.clip((im - (1 - a[..., None]) * green) / np.maximum(a[..., None], .02), 0, 255)
h, w = a.shape
for i, name in enumerate(NAMES):
    y0, x0 = h // 2 * (i // 4), w // 4 * (i % 4)
    cell = np.dstack([rgb, a * 255])[y0:y0 + h // 2, x0:x0 + w // 4]
    ys, xs = np.where(cell[..., 3] > 40)
    cell = cell[ys.min():ys.max() + 1, xs.min():xs.max() + 1]
    side = max(cell.shape[:2]) + 6
    full = np.zeros((side, side, 4)); full[..., :3] = 255
    oy, ox = side - 3 - cell.shape[0], (side - cell.shape[1]) // 2
    full[oy:oy + cell.shape[0], ox:ox + cell.shape[1]] = cell
    Image.fromarray(full.astype(np.uint8), "RGBA").resize((256, 256), Image.LANCZOS).save(os.path.join(OUT, name + ".webp"), quality=92, method=6)
    print(name, cell.shape[:2], os.path.getsize(os.path.join(OUT, name + ".webp")) // 1024, "KB")
