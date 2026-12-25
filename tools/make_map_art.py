"""Makes the picture behind the minimap out of a photo of the arena from straight above.
1. godot --path . -- --visual-shots=<folder> --shot-list=map     (writes map.png, 144 x 81 metres)
2. python tools/make_map_art.py <folder>/map.png"""
import os, sys
import numpy as np
from PIL import Image, ImageFilter

W, H, SPAN = 864, 486, 144.0  # Six pixels for a metre.
OUT = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "assets", "ui", "minimap.webp")

im = np.asarray(Image.open(sys.argv[1]).convert("RGB").resize((W, H), Image.LANCZOS)).astype(float) / 255
x = (np.arange(W) + .5) / W * SPAN - SPAN / 2; z = ((np.arange(H) + .5) / H - .5) * SPAN * H / W; X, Z = np.meshgrid(np.abs(x), np.abs(z))
land = ((X < 51) & (Z < 14.8)) | ((X > 49) & (X < 68.5) & (Z < 20.6))  # Arena.DECK_HALF_WIDTH + 0.7, BASE_HALF_Z + 3.5
soft = lambda m, r: np.asarray(Image.fromarray((m * 255).astype(np.uint8)).filter(ImageFilter.GaussianBlur(r))).astype(float) / 255
inside = soft(land, 1.2)[..., None]
grey = im @ [.3, .59, .11]
# The bridge: calm enough for signs and faces on top of it, with a cold tint. The abyss: only a hint.
bridge = grey[..., None] + (im - grey[..., None]) * .75
bridge = np.clip(.10 + (bridge - .10) * .74, 0, 1) ** 1.05 * [.84, .94, 1.12]
deep = (grey[..., None] + (im - grey[..., None]) * .8) * [.40, .42, .46]
shade = 1 - .55 * np.clip(soft(land, 9)[..., None] * 1.6, 0, 1) * (1 - inside)  # The bridge throws a shadow into the depth.
out = bridge * inside + deep * shade * (1 - inside)
rim = np.clip(soft(land, 1.4) - soft(land, .3) * 1.0, 0, 1)[..., None] * 1.6 + np.clip(soft(land, 2.2) * (1 - soft(land, .4)) * 1.7, 0, 1)[..., None]
out = out * (1 - np.clip(rim, 0, 1)) + np.array([.62, .80, .98]) * np.clip(rim, 0, 1)
edge = np.minimum(np.clip((SPAN / 2 - X) / 5, 0, 1), np.clip((SPAN / 2 * H / W - Z) / 14, 0, 1)); edge = edge * edge * (3 - 2 * edge)
rgba = np.dstack([np.clip(out, 0, 1), np.maximum(edge, soft(land, 1.0))])
Image.fromarray((rgba * 255 + .5).astype(np.uint8), "RGBA").save(OUT, quality=88, method=6)
print("map art", os.path.getsize(OUT) // 1024, "KB")
