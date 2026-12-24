"""Cuts the mammoth out of the logo and sets it on a round shield: icon.png, the icon of the window and of the EXE."""
from pathlib import Path

import numpy as np
from PIL import Image, ImageDraw, ImageFilter

ROOT = Path(__file__).resolve().parent.parent
SIZE = 1024  # Drawn large, saved at 256.

logo = Image.open(ROOT / "assets/ui/logo.png").convert("RGBA")
# The outline of head, tusks and trunk. The left half is mirrored, only the tip of the trunk is not the same on both sides.
TUSK = [(507, 229), (495, 233), (470, 247), (440, 254), (412, 252), (386, 239), (366, 217), (354, 188), (354, 152), (365, 118),
        (383, 88), (407, 67), (434, 58), (500, 42), (540, 22)]
TRUNK = [(572, 231), (566, 245), (563, 262), (564, 284), (570, 297), (582, 299), (585, 318), (576, 334), (560, 339), (543, 328),
         (529, 307), (521, 285), (515, 262), (510, 240)]
mask = Image.new("L", logo.size)
ImageDraw.Draw(mask).polygon(TRUNK + TUSK + [(1079 - px, py) for px, py in reversed(TUSK)], fill=255)
mask = mask.filter(ImageFilter.GaussianBlur(1.3))
pixels = np.asarray(logo).copy()
pixels[..., 3] = (pixels[..., 3] * (np.asarray(mask) / 255.0)).astype(np.uint8)
head = Image.fromarray(pixels).crop((345, 5, 735, 340))
head = head.resize((int(SIZE * .98), int(SIZE * .98 * head.height / head.width)), Image.LANCZOS)

u, v = np.meshgrid(np.linspace(-1, 1, SIZE), np.linspace(-1, 1, SIZE))
r = np.hypot(u, v)
shield = np.zeros((SIZE, SIZE, 4))
glow = np.clip(1 - np.hypot(u, v + .25) / 1.15, 0, 1)[..., None]
shield[..., :3] = np.array([9, 16, 38]) + glow ** 1.4 * np.array([40, 120, 205])
light = np.clip(.62 - .5 * v - .22 * u, 0, 1.15)[..., None]
bevel = np.clip(1 - np.abs(r - .915) / .062, 0, 1)[..., None]
gold = np.array([96, 58, 14]) + light * bevel ** .6 * np.array([165, 142, 92])
rim = (np.abs(r - .915) < .062)[..., None]
shield[..., :3] = np.where(rim, gold, shield[..., :3])
shield[..., 3] = np.clip((.985 - r) * SIZE / 3, 0, 1) * 255
icon = Image.fromarray(np.clip(shield, 0, 255).astype(np.uint8))

at = ((SIZE - head.width) // 2, int(SIZE * .10))
shade = Image.new("RGBA", icon.size)
shade.paste((0, 0, 10, 190), at, head.getchannel("A"))
icon.alpha_composite(shade.filter(ImageFilter.GaussianBlur(20)), (0, 18))
icon.alpha_composite(head, at)
icon.resize((256, 256), Image.LANCZOS).save(ROOT / "icon.png")
