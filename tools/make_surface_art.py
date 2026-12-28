"""Turns painted materials (tools/surface_src/*.jpg, made with the Gemini image model) into tileable textures.
Run: python -X utf8 tools/make_surface_art.py

hero_paint.png   R cloth, G leather, B metal, A hair: brightness only, 0.5 means "leave the colour alone"
rock_paint.png   RG the slope, B brightness: the layout of rock_detail.png
hide_paint.png, cloth_paint.png, leather_paint.png   the same for minions, pets and what they wear"""
import os
import numpy as np
from PIL import Image

ROOT = os.path.abspath(os.path.join(os.path.dirname(__file__), ".."))
SRC = os.path.join(ROOT, "tools", "surface_src")
OUT = os.path.join(ROOT, "assets", "textures")


def blur(a, sigma):
    """Gaussian blur of a picture that repeats."""
    f = np.fft.fftfreq(a.shape[0])
    g = np.exp(-2.0 * (np.pi * sigma) ** 2 * (f[None] ** 2 + f[:, None] ** 2))
    return np.fft.ifft2(np.fft.fft2(a) * g).real


def tile(name, n=512, broad=0.16):
    """A painted material as a repeating height of mean 0 and deviation 1, without the light that fell across it."""
    a = np.asarray(Image.open(os.path.join(SRC, name + ".jpg")).convert("L").resize((n, n), Image.LANCZOS)) / 255.0
    pad = np.pad(a, n // 2, mode="reflect")
    a = a - blur(pad, broad * n)[n // 2:-(n - n // 2), n // 2:-(n - n // 2)]
    # Each pair of edges is crossed over with the middle of the same picture. The sum keeps its contrast.
    x = np.clip((np.abs(np.linspace(-1.0, 1.0, n)) - 0.62) / 0.36, 0, 1)
    w = 1.0 - x * x * (3 - 2 * x)
    for axis, ww in ((1, w[None]), (0, w[:, None])):
        a = (ww * a + (1 - ww) * np.roll(a, n // 2, axis)) / np.sqrt(ww ** 2 + (1 - ww) ** 2)
    a -= a.mean()
    return a / a.std()


def level(a, spread=0.19):
    """Mean one half; very bright and very dark spots are eased in instead of cut off."""
    b = 0.5 + 0.5 * np.tanh(a * spread * 2.0)
    return np.clip(b + 0.5 - b.mean(), 0, 1)


def slope(a, strength):
    h = blur(a, 1.2)
    dx = (np.roll(h, -1, 1) - np.roll(h, 1, 1)) * 0.5 * strength
    dy = (np.roll(h, -1, 0) - np.roll(h, 1, 0)) * 0.5 * strength
    long = np.sqrt(dx * dx + dy * dy + 1.0)
    return 0.5 - 0.5 * dx / long, 0.5 + 0.5 * dy / long


def save(name, layers):
    a = (np.clip(np.stack(layers, -1), 0, 1) * 255 + 0.5).astype(np.uint8)
    Image.fromarray(a).save(os.path.join(OUT, name), optimize=True)
    print(name, a.shape, "mean", (a.reshape(-1, a.shape[-1]).mean(0) / 255).round(3), "deviation", (a.reshape(-1, a.shape[-1]).std(0) / 255).round(3))


save("hero_paint.png", [level(tile(m)) for m in ("cloth", "leather", "metal", "hair")])
for source in ("rock", "hide", "cloth", "leather"):
    t = tile(source)
    save(source + "_paint.png", [*slope(t, 1.5), level(t, 0.21)])
