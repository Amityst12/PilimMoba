"""Tileable arena textures made with numpy. Run: blender --background --python tools/blender/build_textures.py"""
import numpy as np, zlib, struct, os
ROOT = os.path.abspath(os.path.join(os.path.dirname(__file__), "..", ".."))
OUT = os.path.join(ROOT, "assets", "textures")
os.makedirs(OUT, exist_ok=True)

IMPORT = '''[remap]

importer="texture"
type="CompressedTexture2D"

[deps]

source_file="res://assets/textures/%s"

[params]

compress/mode=%d
compress/high_quality=%s
compress/normal_map=%d
mipmaps/generate=true
detect_3d/compress_to=0
'''


def save(name, a, mode=2, normal=False, hq=True):
    a = (np.clip(a, 0, 1) * 255 + 0.5).astype(np.uint8)
    h, w, c = a.shape
    raw = np.concatenate([np.zeros((h, 1), np.uint8), a.reshape(h, w * c)], axis=1).tobytes()
    ch = lambda t, d: struct.pack(">I", len(d)) + t + d + struct.pack(">I", zlib.crc32(t + d))
    with open(os.path.join(OUT, name), "wb") as f:
        f.write(b"\x89PNG\r\n\x1a\n" + ch(b"IHDR", struct.pack(">IIBBBBB", w, h, 8, {3: 2, 4: 6}[c], 0, 0, 0)) + ch(b"IDAT", zlib.compress(raw, 6)) + ch(b"IEND", b""))
    imp = os.path.join(OUT, name + ".import")
    if not os.path.exists(imp):
        open(imp, "w", newline="\n").write(IMPORT % (name, mode, "true" if hq else "false", 1 if normal else 2))


def fbm(n, beta, seed, lo=1, hi=1e9):
    rng = np.random.default_rng(seed)
    f = np.fft.fftfreq(n) * n
    r = np.sqrt(f[None] ** 2 + f[:, None] ** 2)
    r[0, 0] = 1
    amp = r ** (-beta) * (r >= lo) * (r <= hi)
    amp[0, 0] = 0
    x = np.fft.ifft2(np.fft.fft2(rng.normal(size=(n, n))) * amp).real
    x = (x - x.mean()) / x.std()
    return x


def unit(x, k=2.2):
    return np.clip(x / (2 * k) + 0.5, 0, 1)


def worley(n, cells, seed):
    rng = np.random.default_rng(seed)
    p = rng.random((cells, 2)) * n
    y, x = np.mgrid[0:n, 0:n].astype(np.float32)
    d1 = np.full((n, n), 1e9, np.float32)
    d2 = d1.copy()
    for q in p:
        dx = np.abs(x - q[0]); dx = np.minimum(dx, n - dx)
        dy = np.abs(y - q[1]); dy = np.minimum(dy, n - dy)
        d = np.sqrt(dx * dx + dy * dy)
        near = d < d1
        d2 = np.where(near, d1, np.minimum(d2, d))
        d1 = np.where(near, d, d1)
    return d1, d2


def normal(h, strength):
    dx = (np.roll(h, -1, 1) - np.roll(h, 1, 1)) * strength
    dy = (np.roll(h, -1, 0) - np.roll(h, 1, 0)) * strength
    l = np.sqrt(dx * dx + dy * dy + 1)
    return np.stack([-dx / l * .5 + .5, dy / l * .5 + .5, 1 / l * .5 + .5], -1)


ss = lambda a, b, x: (lambda t: t * t * (3 - 2 * t))(np.clip((x - a) / (b - a), 0, 1))

# --- Bridge paving: irregular ashlar blocks, 8 m per tile ---
N, M = 1024, 8.0
rng = np.random.default_rng(11)
y, x = np.mgrid[0:N, 0:N] / N * M
wx, wy = fbm(N, 1.8, 1, 2, 40) * 0.028, fbm(N, 1.8, 2, 2, 40) * 0.028
x, y = (x + wx) % M, (y + wy) % M
rows = np.cumsum(rng.uniform(0.75, 1.3, 8)); rows = np.concatenate([[0], rows / rows[-1] * M])
dist = np.full((N, N), 9.0); sid = np.zeros((N, N)); tx = np.zeros((N, N)); ty = np.zeros((N, N))
for r in range(8):
    m = (y >= rows[r]) & (y < rows[r + 1])
    k = rng.integers(5, 8)
    w = np.cumsum(rng.uniform(0.8, 1.7, k)); w = np.concatenate([[0], w / w[-1] * M])
    off = rng.random() * M
    xx = (x + off) % M
    idx = np.clip(np.searchsorted(w, xx, side="right") - 1, 0, k - 1)
    d = np.minimum(np.minimum(xx - w[idx], w[idx + 1] - xx), np.minimum(y - rows[r], rows[r + 1] - y))
    dist = np.where(m, d, dist); sid = np.where(m, idx + r * 10, sid)
    tx = np.where(m, xx - (w[idx] + w[idx + 1]) / 2, tx); ty = np.where(m, y - (rows[r] + rows[r + 1]) / 2, ty)
rnd = rng.random((100, 4)); s = sid.astype(int)
f1, f2 = worley(N, 70, 5)
crack = 1 - ss(0.0, 5.0, (f2 - f1) + fbm(N, 1.4, 6) * 1.6)
crack *= rnd[s, 3] > 0.55
grain, big = fbm(N, 1.0, 3), fbm(N, 1.9, 4)
edge = ss(0.012, 0.085 + 0.03, dist + fbm(N, 1.2, 9) * 0.008)
h = edge * (0.72 + 0.28 * rnd[s, 0]) + (tx * (rnd[s, 1] - .5) + ty * (rnd[s, 2] - .5)) * 0.16 * edge + grain * 0.022 + big * 0.05 - crack * 0.22 * edge
h = (h - h.min()) / (h.max() - h.min())
lum = (0.60 + 0.26 * (rnd[s, 0] - .5) + big * 0.05 + grain * 0.035) * (0.42 + 0.58 * edge) * (1 - 0.45 * crack)
rim = np.clip(1 - np.abs(dist - 0.10) / 0.05, 0, 1) * edge * 0.10
warm = (rnd[s, 1] - 0.5) * 0.09
alb = np.stack([lum * (0.86 + warm) + rim, lum * 0.94 + rim, lum * (1.08 - warm) + rim], -1)
save("paving_albedo.png", np.concatenate([alb, h[..., None]], -1))
save("paving_normal.png", normal(h, 7.0), normal=True)

# --- Rock detail for props: normal in RG, brightness in B ---
n = 512
f1, f2 = worley(n, 46, 21)
ridge = 1 - np.abs(fbm(n, 1.7, 22)) * 0.7
hh = fbm(n, 1.9, 23) * 0.10 + ridge * 0.16 + fbm(n, 1.1, 24) * 0.035 - (1 - ss(0, 4, f2 - f1)) * 0.10
nn = normal(hh, 6.0)
lumi = unit(fbm(n, 1.6, 25) * 0.6 + (hh - hh.mean()) / hh.std() * 0.8, 2.6)
save("rock_detail.png", np.stack([nn[..., 0], nn[..., 1], lumi], -1))
# --- General purpose noise: R broad, G medium, B fine, A cells ---
f1, f2 = worley(n, 90, 31)
save("noise_pack.png", np.stack([unit(fbm(n, 2.0, 32)), unit(fbm(n, 1.5, 33)), unit(fbm(n, 0.8, 34)), np.clip((f2 - f1) / 22, 0, 1)], -1))

# --- Elephant crest for the bridge floor: carved outlines from a signed distance field ---
n = 512
gx, gy = np.meshgrid((np.arange(n) + .5) / n * 2.4 - 1.2, (np.arange(n) + .5) / n * 2.4 - 1.2)
gy = -gy - .12
ax = np.abs(gx)


def ell(cx, cy, rx, ry, rot=0.0):
    c, s_ = np.cos(rot), np.sin(rot)
    x, y = (ax - cx) * c + (gy - cy) * s_, -(ax - cx) * s_ + (gy - cy) * c
    k = np.sqrt((x / rx) ** 2 + (y / ry) ** 2)
    return (k - 1) * min(rx, ry)


def stroke(pts, r0, r1, xs):
    P = [np.array(p, float) for p in pts]; P = [2 * P[0] - P[1]] + P + [2 * P[-1] - P[-2]]; pts = []
    for u in np.linspace(0, len(P) - 3 - 1e-6, 30):  # Catmull-Rom, so the lines bend smoothly
        k, f = int(u), u % 1; a, b, c_, e = P[k:k + 4]
        pts.append(.5 * (2 * b + (c_ - a) * f + (2 * a - 5 * b + 4 * c_ - e) * f ** 2 + (3 * b - a - 3 * c_ + e) * f ** 3))
    d = np.full((n, n), 9.0)
    m_ = len(pts) - 1
    for i in range(m_):
        (x0, y0), (x1, y1) = pts[i], pts[i + 1]
        t = np.clip(((xs - x0) * (x1 - x0) + (gy - y0) * (y1 - y0)) / ((x1 - x0) ** 2 + (y1 - y0) ** 2), 0, 1)
        d = np.minimum(d, np.hypot(xs - x0 - t * (x1 - x0), gy - y0 - t * (y1 - y0)) - (r0 + (r1 - r0) * (i + t) / m_))
    return d


head = np.minimum(ell(0, .38, .34, .40), ell(0, .10, .27, .34))
nose = stroke([(0, .1), (.02, -.25), (0, -.55), (-.06, -.8), (-.2, -.93), (-.34, -.86)], .19, .075, gx)
ears = np.minimum(ell(.62, .30, .36, .46, -.25), ell(.50, .02, .24, .26))
tusks = stroke([(.24, -.12), (.36, -.38), (.55, -.52), (.74, -.46), (.82, -.26)], .075, .012, ax)
out = lambda d, w=.018: 1 - ss(w, w + .012, np.abs(d))
face = np.minimum(head, nose)
em = np.maximum(out(face), out(ears) * (face > .015))
em = np.maximum(em, (1 - ss(-.006, .008, tusks)) * (face > .02))
em = np.maximum(em, (1 - ss(-.006, .008, ell(.15, .22, .045, .03))))
wr = np.abs(((gy + 2) * 9) % 1 - .5) < .06
em = np.maximum(em, wr * (nose < -.02) * (gy < -.02) * (gy > -.78) * .8)
em = np.maximum(em, out(ell(.60, .28, .22, .30, -.25), .008) * (face > .02) * .7)
save("emblem.png", np.repeat(em[..., None], 3, -1).astype(float))
print("TEXTURES OK")
