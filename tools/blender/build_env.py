"""Frozen bridge arena kit. Run: blender --background --python tools/blender/build_env.py"""
import sys, os
sys.path.insert(0, os.path.dirname(__file__))
from common import *
from elephants import *

reset()
random.seed(3)
STONE, STONE_D, STONE_L = hexc("#7d8797"), hexc("#4c5566"), hexc("#a3adbb")
ROCK, ROCK_D = hexc("#5a6578"), hexc("#2c3446")
IRON, GOLD, WOOD = hexc("#3b4150"), hexc("#c79a4b"), hexc("#5a4030")
ICE, ICE_D, WHITE = hexc("#bfe9ff"), hexc("#4a9ed0"), (1, 1, 1)


def blocks(b, length, height, depth, course=0.45, z0=0.0, y=0.0, seed=1, col=STONE):
    """Masonry: rows of individually jittered, bevelled stones."""
    rng = random.Random(seed)
    z, row = z0, 0
    while z < z0 + height - 0.05:
        ch = min(course * rng.uniform(0.85, 1.15), z0 + height - z)
        x = -length / 2
        first = rng.uniform(0.35, 1.0)
        while x < length / 2 - 0.05:
            w = min((first if x == -length / 2 else rng.uniform(0.7, 1.35)), length / 2 - x)
            if length / 2 - x - w < 0.3:
                w = length / 2 - x
            b.add(box(w - 0.025, depth * rng.uniform(0.95, 1.03), ch - 0.02, bevel=0.045), T(x + w / 2, y, z) @ R('Z', rng.uniform(-1, 1)), mix(col, STONE_D, rng.random() * 0.45))
            x += w
        z += ch
        row += 1


def flame(b, z, r=0.3, y=0.0):
    for i in range(5):
        a = i * 1.256
        b.add(lathe([(0, 0), (r * .55, r * .5), (r * .5, r * 1.1), (0, r * (2.3 + (i % 2) * .7))], 6), T(math.cos(a) * r * .45, y + math.sin(a) * r * .45, z) @ R('Z', i * 40) @ R('X', 9), grad(hexc("#ffd070"), hexc("#ff5a10"), z, z + r * 2.4), "flame")


# --- Railings ---
b = Builder("rail_low")
blocks(b, 5.6, 0.62, 1.15, 0.36, seed=2)
b.add(box(5.6, 1.45, 0.24, bevel=0.07, seg=2), T(0, 0, 0.62), STONE_L)
b.shade(dist=0.5).object()

b = Builder("rail_high")
blocks(b, 5.6, 0.5, 1.2, 0.5, seed=5)
for i in range(6):
    x = -2.35 + i * 0.94
    b.add(lathe([(.24, 0), (.24, .1), (.13, .2), (.2, .5), (.12, .82), (.22, .92), (.22, 1.0)], 8), T(x, 0, .5), STONE)
b.add(box(5.6, 1.1, 0.28, bevel=0.08, seg=2), T(0, 0, 1.48), STONE_L)
b.shade(dist=0.7).object()

b = Builder("post_low")
blocks(b, 1.5, 1.0, 1.7, 0.5, seed=8)
b.add(box(1.8, 1.95, .26, bevel=.08, seg=2), T(0, 0, 1.0), STONE_L)
b.add(lathe([(.2, 0), (.28, .08), (.5, .3), (.56, .42), (.5, .42), (.4, .3), (0, .26)], 10), T(0, 0, 1.24), IRON, "metal")
flame(b, 1.5, .27)
b.shade(dist=0.6).object()

b = Builder("post_high")
blocks(b, 1.7, 1.7, 1.8, 0.55, seed=9)
b.add(box(2.0, 2.05, .3, bevel=.09, seg=2), T(0, 0, 1.7), STONE_L)
b.add(box(1.05, 1.05, 2.3, bevel=.12, seg=2, taper=.72, cuts=2), T(0, 0, 2.0), STONE)
for a in range(4):
    b.add(plate([(-.2, 0), (.2, 0), (.26, 1.1), (0, 1.6), (-.26, 1.1)], .1, .03), R('Z', a * 90) @ T(0, .46, 2.3) @ R('X', 4), STONE_D)
b.add(box(1.15, 1.15, .22, bevel=.07, seg=2), T(0, 0, 4.25), STONE_L)
b.add(lathe([(.22, 0), (.3, .1), (.6, .36), (.68, .52), (.6, .52), (.45, .36), (0, .3)], 12), T(0, 0, 4.45), IRON, "metal")
tusk(b, smooth_path([(.5, 0, 4.1), (1.15, 0, 4.4), (1.42, 0, 5.2), (1.1, 0, 6.1), (.62, 0, 6.6)], 12), .2, bands=2)
flame(b, 4.78, .36)
b.shade(dist=0.8).object()

b = Builder("banner")
b.add(tube([(-.75, 0, 0), (.75, 0, 0)], [.05, .05], 6), None, GOLD, "metal")
b.add(sheet(lambda u, v: Vector(((u - .5) * 1.2, -.06 - .10 * math.sin(v * 3.0 + u * 2) * v, -v * (2.5 - .45 * abs(u * 2 - 1) * (v > .99)))), 6, 8, .03), None, grad((.55,) * 3, WHITE, -2.6, -.3), "team_cloth")
crest(b, T(0, -.24, -1.08) @ R('X', -3), .56, GOLD)
b.shade(ao=.4).object()

# --- Bridge flank: one 13 m bay with a pier, arch, corbels and icicles (origin at deck level, outer face +Y side) ---
b = Builder("bridge_bay")
arc = [(5.0 * math.cos(math.pi * i / 14), -9.5 + 6.6 * math.sin(math.pi * i / 14)) for i in range(15)]
b.add(plate([(-6.5, -.5), (6.5, -.5), (6.5, -9.5)] + arc + [(-6.5, -9.5)], 1.3, .1), T(0, -.3, 0), grad(ROCK_D, STONE_D, -9, -1))
for i in range(15):
    a = math.pi * (i + .5) / 15
    b.add(box(1.0, .5, .9, bevel=.07), T(5.35 * math.cos(a), .35, -9.5 + 6.95 * math.sin(a)) @ R('Y', 90 - math.degrees(a)) @ T(0, 0, -.45), STONE, jitter=.12)
blocks(b, 13, .55, 1.2, .55, z0=-.62, y=.15, seed=12, col=STONE_L)
for i in range(13):
    b.add(box(.42, .7, .6, bevel=.06, taper=1.25), T(-6 + i, .45, -1.2), STONE_D, jitter=.1)
b.add(box(3.4, 3.4, 9.0, bevel=.16, taper=.94, cuts=2), T(6.5, -.2, -9.6), grad(ROCK_D, STONE, -9, 0))
b.add(box(4.0, 4.0, .6, bevel=.12), T(6.5, -.2, -9.9), STONE_D)
b.add(box(3.9, 3.9, 34, bevel=.2, taper=.92, cuts=3), T(6.5, -.2, -43.6), grad(ROCK_D, STONE_D, -40, -10))
rng = random.Random(4)
for i in range(26):
    x, l = rng.uniform(-6.2, 6.2), rng.uniform(.4, 1.7)
    b.add(lathe([(.1, 0), (.07, -l * .5), (0, -l)], 5), T(x, rng.uniform(.55, .8), -.62 - rng.random() * .4), ICE, "ice")
b.shade(dist=1.2).object()

# --- Stone mammoth: stands on a corbel beside the bridge and holds a fire bowl over the railing, faces -Y (the lane) ---
b = Builder("mammoth")
b.add(box(1.5, 1.5, 7.0, bevel=.16, taper=2.5, cuts=2), T(0, .6, -7.0), grad(ROCK_D, STONE_D, -7, 0))
b.add(box(4.1, 4.3, .7, bevel=.14, seg=2), T(0, .6, 0), STONE_D)
b.add(box(3.7, 3.9, .5, bevel=.12, seg=2), T(0, .6, .7), STONE)
FUR = grad(STONE_D, STONE_L, 1.6, 6.0)
b.add(ball(1.5, 1.85, 1.55, 22, 14), T(0, 1.0, 3.5), FUR)
b.add(ball(1.15, 1.15, 1.0, 18, 11), T(0, .5, 4.7), FUR)
b.add(tube([(1.0, -.35, 3.4), (1.05, -.5, 2.2), (1.05, -.55, 1.5), (1.05, -.58, 1.2)], [.72, .58, .5, .6], 12), None, FUR, mirror=True)
b.add(tube([(1.0, 1.9, 3.2), (1.05, 2.0, 2.0), (1.05, 2.0, 1.2)], [.75, .58, .58], 12), None, FUR, mirror=True)
for k in range(4):
    b.add(ball(.15, .12, .17, 8, 6), T(.62 + k * .29, -1.1 + .07 * abs(k - 1.5), 1.32), IVORY_D, mirror=True)
b.add(ball(.98, .92, 1.08, 20, 13), T(0, -1.05, 4.95), FUR)
b.add(ball(.66, .62, .62, 16, 9), T(0, -.8, 5.95), FUR)
for f in (1, -1):
    b.add(ear(Matrix(), 1.45, .1), S(f, 1, 1) @ T(.72, -.75, 5.1) @ R('Z', -14) @ R('Y', 8), grad(STONE_D, STONE, 3.8, 6.4))
b.add(ball(.13, .1, .12, 10, 7), T(.52, -1.78, 5.1), ICE, "glow", mirror=True)
b.add(ball(.34, .2, .13, 10, 6), T(.5, -1.72, 5.32) @ R('Y', 14), STONE_L, mirror=True)
trunk(b, [(0, -1.7, 4.95), (0, -2.1, 4.4), (0, -2.5, 4.45), (0, -2.85, 5.0), (0, -3.05, 5.7)], .46, .2, STONE, n=18, segs=12)
b.add(lathe([(.2, 0), (.26, .06), (.52, .26), (.6, .42), (.53, .42), (.4, .26), (0, .2)], 12), T(0, -3.05, 5.75), GOLD, "metal")
flame(b, 6.0, .36, -3.05)
tusk(b, smooth_path([(.55, -1.6, 4.45), (1.05, -2.05, 3.95), (1.7, -2.4, 4.1), (2.15, -2.85, 4.9), (2.05, -3.2, 5.9), (1.55, -3.2, 6.7)], 18), .32, segs=10, bands=3)
# Carved caparison: forehead plate, gem and a saddle cloth with a gold hem.
b.add(plate([(-.4, .5), (0, .72), (.4, .5), (.32, -.1), (0, -.62), (-.32, -.1)], .14, .04), T(0, -1.72, 5.72) @ R('X', 26), GOLD, "metal")
b.add(crystal(.17, .5, 6, 5), T(0, -1.78, 5.48) @ R('X', 26), ICE, "crystal", angle=15)
b.add(sheet(lambda u, v: Vector((math.sin((u - .5) * 3.6) * 1.62, .2 + 1.9 * v, 3.55 + math.cos((u - .5) * 3.6) * 1.68)), 16, 5, .12), None, hexc("#5c6f92"))
for y in (.2, 2.1):
    b.add(tube([(math.sin((u / 12 - .5) * 3.6) * 1.68, y, 3.55 + math.cos((u / 12 - .5) * 3.6) * 1.74) for u in range(13)], [.07] * 13, 6), None, GOLD, "metal")
# Shaggy locks along the belly, chest and brow.
rng = random.Random(12)
for k in range(46):
    a = math.tau * k / 46
    l = rng.uniform(.6, 1.15)
    b.add(lathe([(.2, 0), (.16, -l * .5), (0, -l)], 5, 1, .7), T(math.cos(a) * 1.42, 1.0 + math.sin(a) * 1.75, rng.uniform(2.7, 3.2)) @ R('Z', math.degrees(a)) @ R('Y', rng.uniform(-10, 6)), mix(STONE, STONE_D, rng.random()), angle=50)
for k in range(9):
    b.add(lathe([(.15, 0), (.12, -.3), (0, -.62)], 5, 1, .7), T((k - 4) * .15, -1.35 - .1 * (4 - abs(k - 4)) * .5, 6.15 - abs(k - 4) * .05) @ R('X', -35 + rng.uniform(-9, 9)), STONE_L, angle=50)
b.shade(dist=1.0, samples=22).object()

# --- Giant tusk: rises from a banded socket at the railing and leans over the bridge towards -Y ---
b = Builder("tusk_arch")
blocks(b, 2.6, 1.3, 2.4, .5, seed=71)
b.add(box(2.9, 2.7, .3, bevel=.09, seg=2), T(0, 0, 1.3), STONE_L)
b.add(lathe([(1.0, 0), (1.05, .3), (.9, .5), (.86, .7)], 14), T(0, .1, 1.55), GOLD, "metal")
arc = smooth_path([(0, .1, 1.5), (0, .75, 3.6), (0, .7, 6.2), (0, -.4, 8.6), (0, -2.2, 10.0), (0, -4.0, 10.4)], 24)
tusk(b, arc, .8, segs=14, mirror=False)
for k in (4, 8):
    d = (arc[k + 1] - arc[k]).normalized()
    b.add(tube([arc[k] - d * .16, arc[k] + d * .16], [.9 - .03 * k] * 2, 14), None, GOLD, "metal")
b.shade(dist=1.0).object()

# --- Rocks, spires, crystals, drifts, reeds ---
for i, (rx, ry, rz) in enumerate([(1, .85, .8), (1.1, .8, .6), (.8, .8, 1.1)]):
    b = Builder("rock_%s" % "abc"[i])
    b.add(rock(rx, ry, rz, seed=20 + i, sub=3), None, grad(ROCK_D, STONE, -.6, .9), angle=25)
    b.shade(dist=.5, ao=.4, edge=.6).object()
for i in range(3):
    b = Builder("spire_%s" % "abc"[i])
    rng = random.Random(40 + i)
    for k in range(7):
        a, d = rng.random() * 6.28, (0 if k == 0 else rng.uniform(1.6, 4.4))
        h = 40 * (1 if k == 0 else rng.uniform(.45, .85))
        r = 3.6 if k == 0 else rng.uniform(1.4, 2.6)
        prof = [(r * (1.25 - .95 * t ** 1.3) * rng.uniform(.86, 1.12), h * t) for t in [j / 9 for j in range(9)]] + [(0, h * 1.03)]
        b.add(lathe(prof, 7), T(math.cos(a) * d, math.sin(a) * d, 0) @ R('X', rng.uniform(-5, 5)) @ R('Z', rng.random() * 90), grad(ROCK_D, STONE, 8, 40), angle=20)
    for k in range(5):
        a = rng.random() * 6.28
        b.add(crystal(.55, rng.uniform(3, 6), 6, k), T(math.cos(a) * 2.6, math.sin(a) * 2.6, rng.uniform(16, 27)) @ R('Z', math.degrees(a)) @ R('Y', rng.uniform(25, 55)), ICE_D, "crystal", angle=20)
    b.shade(dist=4, samples=16, edge=.7).object()
for i in range(2):
    b = Builder("crystals_%s" % "ab"[i])
    rng = random.Random(60 + i)
    for k in range(9):
        a = rng.random() * 6.28
        t = 0 if k == 0 else rng.uniform(12, 48)
        b.add(crystal(rng.uniform(.14, .3), rng.uniform(.7, 1.3) if k else 2.1, 6, k + i * 9), T(math.cos(a) * .2, math.sin(a) * .2, -.1) @ R('Z', math.degrees(a)) @ R('Y', t), grad(ICE_D, ICE, 0, 1.6), "crystal", angle=15)
    b.object()
b = Builder("drift")
b.add(ball(1.6, .75, .34, 18, 8), T(0, 0, -.06), hexc("#e6f0fb"), "snow")
b.add(ball(.8, .55, .28, 14, 7), T(.9, .25, -.05), hexc("#e6f0fb"), "snow")
b.object()
b = Builder("reeds")
rng = random.Random(77)
for i in range(16):
    a, d, h = rng.random() * 6.28, rng.random() ** .5 * .5, rng.uniform(.8, 1.55)
    bend, w = rng.uniform(.15, .5), rng.uniform(.045, .075)
    tmp = bmesh.new()
    rows = []
    for j in range(5):
        t = j / 4
        ww = w * (1 - t ** 2.2)
        rows.append([tmp.verts.new((s * ww, bend * t * t, h * t)) for s in ((-1, 1) if j < 4 else (0,))])
    for p, q in zip(rows, rows[1:]):
        tmp.faces.new((p[0], p[1], q[1], q[0]) if len(q) == 2 else (p[0], p[1], q[0]))
    b.add(tmp, T(math.cos(a) * d, math.sin(a) * d, 0) @ R('Z', math.degrees(a) - 90 + rng.uniform(-40, 40)), grad(hexc("#0f3a4e"), hexc("#a6ecff"), 0, 1.35), "reed")
b.object()

# --- Base walls and the fortress gate ---
b = Builder("wall_high")
blocks(b, 5.4, 3.7, 1.9, .6, seed=30)
b.add(box(5.4, 2.4, .34, bevel=.09, seg=2), T(0, 0, 3.7), STONE_L)
for i in range(3):
    b.add(box(1.0, .75, .95, bevel=.08, seg=2), T(-1.8 + i * 1.8, -.75, 4.04), STONE)
b.add(box(.95, .9, 3.7, bevel=.12, seg=2, taper=.7, cuts=1), T(-2.7, -1.1, 0), STONE_D)
b.shade(dist=1.0).object()
b = Builder("gate")
for s in (-1, 1):
    b.add(box(3.0, 3.4, 9.0, bevel=.2, seg=2, taper=.86, cuts=3), T(s * 4.2, 0, 0), grad(STONE_D, STONE, 0, 8))
    for z in (2.6, 5.4):
        b.add(box(3.1, 3.5, .35, bevel=.1), T(s * 4.2, 0, z), STONE_L)
    b.add(box(3.4, 3.8, .6, bevel=.12, seg=2), T(s * 4.2, 0, 9.0), STONE_L)
    for i, j in ((-1, -1), (1, -1), (-1, 1), (1, 1)):
        b.add(box(.8, .8, 1.0, bevel=.1), T(s * 4.2 + i * 1.2, j * 1.4, 9.6), STONE)
    b.add(plate([(-.12, 0), (.12, 0), (.12, 4.6), (0, 5.0), (-.12, 4.6)], .12, .02), T(s * 4.2, -1.78, 1.7) @ R('X', -2), WHITE, "team_glow")
b.add(plate([(-3, 4.6), (-3, 7.6), (3, 7.6), (3, 4.6)] + [(2.7 * math.cos(math.pi * i / 10), 4.6 + 2.1 * math.sin(math.pi * i / 10)) for i in range(11)], 2.2, .12), None, STONE)
b.add(box(6.2, 2.7, .4, bevel=.1), T(0, 0, 7.5), STONE_L)
b.add(box(5.6, .3, 6.6, bevel=.02), T(0, .4, 0), hexc("#0c1018"), "metal")
for i in range(6):
    b.add(tube([(-2.25 + i * .9, 0, 0), (-2.25 + i * .9, 0, 6.4)], [.09, .09], 6), None, IRON, "metal")
for z in (1.2, 2.8, 4.4):
    b.add(tube([(-2.7, 0, z), (2.7, 0, z)], [.08, .08], 6), None, IRON, "metal")
mask(b, T(0, -1.5, 6.9), 1.75, STONE_L, STONE)
b.shade(dist=1.6).object()

# --- Tower ---
def oct_ring(b, r, z, h, col, mat="stone", bev=.06):
    b.add(lathe([(r * .97, 0), (r, h * .25), (r, h * .75), (r * .95, h)], 8), T(0, 0, z) @ R('Z', 22.5), col, mat, angle=30)

b = Builder("tower")
oct_ring(b, 1.75, 0, .4, STONE_D); oct_ring(b, 1.5, .4, .34, STONE)
rng = random.Random(90)
for i in range(7):
    z, r = .74 + i * .46, 1.12 - i * .055
    for k in range(8):
        a = math.tau * (k + (i % 2) * .5) / 8
        b.add(box(r * .84, .5, .44, bevel=.05), R('Z', math.degrees(a)) @ T(0, r - .22, z), mix(STONE, STONE_D, rng.random() * .5))
for k in range(4):
    M = R('Z', k * 90 + 45)
    b.add(plate([(0, 0), (.95, 0), (.75, .5), (.3, 2.4), (0, 3.4)], .34, .06), M @ T(.72, 0, .7), STONE_L)
    tusk(b, smooth_path([(1.0, 0, 4.2), (1.55, 0, 4.75), (1.62, 0, 5.6), (1.2, 0, 6.5), (.8, 0, 6.9)], 10), .25, M, 7, mirror=False, bands=1)
    mask(b, R('Z', k * 90) @ T(0, -.92, 3.35), .66, STONE_L, STONE)
    for x in (-.42, .42):
        b.add(plate([(-.05, 0), (.05, 0), (.05, 1.0), (0, 1.15), (-.05, 1.0)], .08, .015), R('Z', k * 90) @ T(x, -1.16, 1.25) @ R('X', -6.5), WHITE, "team_glow")
oct_ring(b, 1.0, 3.9, .2, GOLD, "metal"); oct_ring(b, 1.38, 4.08, .36, STONE_L)
b.add(lathe([(1.0, 0), (.7, .15), (.45, .5), (.3, .52), (0, .4)], 8), T(0, 0, 4.4), IRON, "metal")
b.shade(dist=.8, samples=24).object()
b = Builder("tower_crystal")
b.add(lathe([(0, -.85), (.46, -.1), (.42, .2), (0, 1.0)], 6), None, WHITE, "team_crystal", angle=15)
for k in range(3):
    b.add(lathe([(0, -.25), (.12, 0), (0, .3)], 5), R('Z', k * 120) @ T(.72, 0, .1 - .1 * k), WHITE, "team_crystal", angle=15)
b.object()

def debris(b, n, r0, r1, seed, s=.45):
    rng = random.Random(seed)
    for i in range(n):
        a, d = rng.random() * 6.28, rng.uniform(r0, r1)
        b.add(box(rng.uniform(.6, 1.5) * s, rng.uniform(.6, 1.2) * s, rng.uniform(.5, 1.1) * s, bevel=.05), T(math.cos(a) * d, math.sin(a) * d, -.03) @ R('Z', rng.random() * 360) @ R('X', rng.uniform(-30, 30)), mix(STONE, STONE_D, rng.random()))
b = Builder("tower_rubble")
oct_ring(b, 1.75, 0, .4, STONE_D); oct_ring(b, 1.5, .4, .34, STONE)
for i in range(3):
    r = 1.12 - i * .055
    for k in range(8):
        if rng.random() < .85 - i * .28:
            b.add(box(r * .84, .5, .44, bevel=.05), R('Z', 45 * (k + (i % 2) * .5)) @ T(0, r - .22, .74 + i * .46) @ R('Y', rng.uniform(-6, 6)), hexc("#3d4350"))
debris(b, 16, 1.3, 2.5, 5)
b.shade(dist=.8).object()

# --- Nexus ---
b = Builder("nexus")
b.add(lathe([(3.4, 0), (3.4, .3), (3.1, .42)], 12), None, STONE_D, angle=30)
b.add(lathe([(2.85, 0), (2.85, .3), (2.6, .4)], 12), T(0, 0, .42), STONE, angle=30)
b.add(lathe([(2.45, 0), (2.45, .1), (0, .1)], 24), T(0, 0, .74), WHITE, "team_glow")
b.add(lathe([(2.2, 0), (2.2, .3), (1.6, .42), (0, .42)], 12), T(0, 0, .8), STONE_D, angle=30)
for k in range(5):
    M = R('Z', k * 72 + 18)
    tusk(b, smooth_path([(2.75, 0, .7), (3.2, 0, 1.9), (3.05, 0, 3.4), (2.25, 0, 4.8), (1.5, 0, 5.5)], 14), .42, M, 9, mirror=False)
    for z, x in ((1.5, 3.12), (2.7, 3.12)):
        b.add(box(.95, .72, .2, bevel=.05), M @ T(x - .02, 0, z), GOLD, "metal")
    b.add(crystal(.2, .9, 6, k), M @ R('Z', 36) @ T(2.3, 0, 1.0) @ R('Y', 14), WHITE, "team_crystal", angle=15)
b.shade(dist=1.0, samples=24).object()
b = Builder("nexus_crystal")
b.add(lathe([(0, -1.5), (.85, -.2), (.95, .35), (.62, 1.2), (0, 2.3)], 7), None, WHITE, "team_crystal", angle=15)
for k in range(5):
    b.add(lathe([(0, -.5), (.2, 0), (0, .65)], 5), R('Z', k * 72) @ T(1.45, 0, (k % 2) * .5) @ R('Y', 12), WHITE, "team_crystal", angle=15)
b.object()
b = Builder("nexus_rubble")
b.add(lathe([(3.4, 0), (3.4, .3), (3.1, .42)], 12), None, STONE_D, angle=30)
b.add(lathe([(2.85, 0), (2.85, .3), (2.6, .4), (0, .4)], 12), T(0, 0, .42), STONE, angle=30)
for k in range(5):
    b.add(tube([(2.75, 0, .7), (3.1, 0, 1.4 + (k % 3) * .3)], [.42, .36], 7, .75), R('Z', k * 72 + 18), STONE_D, angle=30)
debris(b, 20, .6, 3.0, 8, .5)
for k in range(9):
    b.add(crystal(.28, .5 + .12 * k, 6, k + 50), R('Z', k * 40) @ T(.3 + .2 * k, 0, .75) @ R('Y', 25 + 6 * k), hexc("#3c4660"), angle=15)
b.shade(dist=1.0).object()

# --- Frostgate portal and relic pedestal ---
b = Builder("frostgate")
b.add(lathe([(2.3, 0), (2.3, .06), (2.1, .1), (0, .1)], 20), None, STONE_D, angle=30)
for s in (-1, 1):
    b.add(tube([(s * 1.95, 0, 0), (s * 2.3, 0, 1.3), (s * 1.9, 0, 2.7), (s * .75, 0, 3.6)], [.42, .36, .27, .05], 7, .8), T(0, 1.3, 0), grad(STONE_D, STONE_L, 0, 3.4), angle=30)
    b.add(crystal(.22, 1.2, 6, 3 + s), T(s * 2.2, 1.0, .05) @ R('Y', s * 18), ICE, "crystal", angle=15)
    for z in (.8, 1.9):
        b.add(box(.95, .85, .16, bevel=.04), T(s * (2.18 if z < 1 else 2.2), 1.3, z), GOLD, "metal")
b.add(lathe([(0, -.4), (.24, 0), (0, .5)], 6), T(0, 1.3, 3.6), ICE, "crystal", angle=15)
b.shade(dist=.8).object()
b = Builder("relic_base")
b.add(lathe([(.95, 0), (.95, .1), (.7, .2), (.62, .32), (.42, .34), (0, .26)], 10), None, STONE, angle=30)
for k in range(5):
    b.add(tube([(.72, 0, .1), (.86, 0, .42), (.6, 0, .78)], [.1, .08, .015], 5), R('Z', k * 72), STONE_L)
b.shade(dist=.4).object()
b = Builder("relic_crystal")
b.add(lathe([(0, -.42), (.27, -.02), (.25, .12), (0, .62)], 6), None, WHITE, "crystal", angle=15)
for k in range(4):
    b.add(lathe([(0, -.16), (.075, 0), (0, .2)], 5), R('Z', k * 90) @ T(.44, 0, -.08 + .1 * (k % 2)), WHITE, "crystal", angle=15)
b.object()
export("env.glb")
