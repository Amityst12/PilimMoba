"""Signature props of the abilities: spirit wolves, giant fists, a chess king, a banquet table...
Every prop is one mesh, faces +Y and stands on z = 0. vfx/AbilityFx.gd animates them.
Run: blender --background --factory-startup --python tools/blender/build_fx.py"""
import sys, os
sys.path.insert(0, os.path.dirname(__file__))
from common import *
from props import garden_chair, pocket_knife

reset()
rng = random.Random(5)
WHITE, BLACK = (1, 1, 1), hexc("#14141c")
STEEL, IRON, GOLD = hexc("#c4ccd8"), hexc("#3a3f4e"), hexc("#e2ae48")
WOOD, WOOD_D, IVORY = hexc("#8a5a34"), hexc("#5c3a20"), hexc("#efe6d2")


def ring(n, r, off=0.0):
    return [(math.cos(off + math.tau * i / n) * r, math.sin(off + math.tau * i / n) * r, math.degrees(off + math.tau * i / n)) for i in range(n)]


def hoop(r, thick, z=0, n=24, segs=7):
    return tube([(math.cos(math.tau * i / n) * r, math.sin(math.tau * i / n) * r, z) for i in range(n + 1)], [thick] * (n + 1), segs, caps=False)


# --- Spirit wolf in full gallop ---------------------------------------------------------------
b = Builder("wolf")
b.add(ball(.17, .40, .19, 14, 10), T(0, 0, .58), WHITE, "cloth")
b.add(ball(.21, .24, .25, 14, 10), T(0, .24, .60), WHITE, "cloth")
b.add(tube([(0, .32, .66), (0, .50, .80), (0, .62, .86)], [.19, .16, .13], 10), None, WHITE, "cloth")
b.add(ball(.135, .17, .13, 12, 9), T(0, .68, .88), WHITE, "cloth")
b.add(tube([(0, .76, .86), (0, .98, .80)], [.085, .05], 9), None, WHITE, "cloth")
b.add(tube([(0, .76, .77), (0, .92, .69)], [.055, .03], 7), None, WHITE, "cloth")
for k in (-1, 1):
    b.add(lathe([(.065, 0), (.05, .1), (0, .25)], 5), T(.085 * k, .60, .97) @ R('X', 38) @ R('Y', 12 * k), WHITE, "cloth", angle=20)
    b.add(ball(.03), T(.075 * k, .795, .92), WHITE, "glow")
    b.add(tube([(.12 * k, .28, .52), (.13 * k, .54, .36), (.12 * k, .84, .22), (.12 * k, .96, .25)], [.085, .06, .04, .035], 7), None, WHITE, "cloth")
    b.add(tube([(.12 * k, -.26, .56), (.14 * k, -.46, .42), (.12 * k, -.66, .40), (.12 * k, -.92, .20)], [.11, .08, .045, .035], 7), None, WHITE, "cloth")
b.add(tube([(0, -.34, .64), (0, -.60, .74), (0, -.86, .72), (0, -1.12, .60)], [.05, .10, .09, .015], 8), None, WHITE, "cloth")
for i in range(9):
    b.add(lathe([(.05, 0), (0, .24)], 4), T(rng.uniform(-.1, .1), .50 - i * .085, .84 - i * .022) @ R('X', 62) @ R('Y', rng.uniform(-22, 22)), WHITE, "cloth", angle=10)
b.object()

# --- Sun ---
b = Builder("sun")
b.add(ball(.34, u=20, v=14), T(0, 0, 0), hexc("#fff1b0"), "glow")
for i, (x, y, a) in enumerate(ring(12, .36)):
    b.add(lathe([(.09, 0), (0, .34 if i % 2 else .52)], 4), T(x, y, 0) @ R('Z', a) @ R('Y', 90), GOLD, "armor", angle=20)
b.object()

# --- Lotus ---
b = Builder("lotus")
for n, r, tilt, size, col in ((9, .30, 62, 1.0, "#1f9e74"), (8, .22, 42, .95, "#38d69a"), (6, .12, 20, .85, "#a8ffd8")):
    for x, y, a in ring(n, r, n * .3):
        b.add(ball(.13, .045, .34, 10, 8), T(x, y, .10) @ R('Z', a - 90) @ R('X', -tilt) @ T(0, 0, .30) @ S(size), grad(hexc(col), WHITE, .05, .85), "cloth")
b.add(ball(.16), T(0, 0, .34), hexc("#d8ffe9"), "glow")
b.object()

# --- Music: a pair of notes, a stage speaker and a goblet drum ---
b = Builder("note")
for x, z in ((-.2, 0), (.22, .06)):
    b.add(ball(.15, .08, .11, 12, 8), T(x, 0, z + .1) @ R('Y', -20), WHITE, "glow")
    b.add(box(.05, .06, .62, .01), T(x + .125, 0, z + .1), WHITE, "glow")
b.add(box(.48, .07, .13, .01), T(.13, 0, .66) @ R('Y', -8), WHITE, "glow")
b.object()

b = Builder("speaker")
b.add(box(1.0, .72, 1.75, .05, 2), None, hexc("#1d1b28"), "cloth")
for w, z in ((1.06, .0), (1.06, 1.69)):
    b.add(box(w, .78, .07, .02), T(0, 0, z), GOLD, "armor")
for z, r in ((.58, .37), (1.28, .25)):
    M = T(0, .36, z) @ R('X', -90)
    b.add(lathe([(r, 0), (r * 1.04, .05), (r * .92, .07), (r * .3, -.08), (0, -.02)], 24), M, IRON, "cloth")
    b.add(hoop(r * .98, .028, .06), M, hexc("#ff7ae0"), "glow")
    b.add(ball(r * .30, u=12, v=8), M, hexc("#ffb8f0"), "glow")
b.object()

b = Builder("drum")
b.add(lathe([(.34, 0), (.36, .05), (.20, .26), (.15, .46), (.24, .66), (.42, .92), (.44, 1.12), (.40, 1.14)], 24), None,
      lambda p, n: GOLD if math.sin(math.atan2(p.y, p.x) * 8) * math.sin(p.z * 14) > .1 else hexc("#b0482a"), "armor")
b.add(lathe([(.405, 0), (.38, .03), (0, .05)], 24), T(0, 0, 1.12), hexc("#fff0c0"), "glow")
b.add(hoop(.42, .035, 1.11), None, GOLD, "armor")
b.add(hoop(.155, .035, .46, 16), None, GOLD, "armor")
b.object()

# --- Chess king and hourglass ---
b = Builder("king")
b.add(lathe([(.50, 0), (.52, .10), (.44, .18), (.46, .26), (.30, .40), (.21, .80), (.19, 1.12), (.34, 1.20), (.34, 1.27), (.22, 1.32), (.33, 1.66), (.30, 1.72), (.10, 1.80), (.08, 1.86), (0, 1.86)], 28), None,
      grad(hexc("#0c6b4c"), hexc("#7dffcf"), 0, 1.9), "armor")
b.add(box(.11, .11, .40, .015), T(0, 0, 1.84), GOLD, "armor")
b.add(box(.32, .11, .11, .015), T(0, 0, 2.00), GOLD, "armor")
for z, r in ((.14, .50), (1.235, .345)):
    b.add(hoop(r, .03, z), None, GOLD, "armor")
b.object()

b = Builder("hourglass")
for z in (0, .92):
    b.add(lathe([(.36, 0), (.38, .04), (.36, .09), (0, .09)], 20), T(0, 0, z), WOOD, "cloth")
for x, y, a in ring(3, .30, .5):
    b.add(tube([(x, y, .06), (x, y, .95)], [.028, .028], 7), None, GOLD, "armor")
b.add(lathe([(.25, .09), (.26, .28), (.045, .50), (.26, .72), (.25, .91)], 20), None, hexc("#a8dcff"), "mirror")
b.add(lathe([(.20, .10), (.15, .24), (0, .36)], 14), None, hexc("#ffd873"), "glow")
b.add(lathe([(0, .52), (.19, .68), (.19, .72), (0, .72)], 14), None, hexc("#ffd873"), "glow")
b.object()

# --- Coffee mug ---
b = Builder("mug")
b.add(lathe([(.42, 0), (.46, .04), (.48, .92), (.44, .95), (.41, .90), (.40, .78), (0, .78)], 28), None, lambda p, n: hexc("#1f9a63") if .30 < p.z < .62 and p.x * p.x + p.y * p.y > .2 else IVORY, "cloth")
b.add(lathe([(.41, 0), (0, .01)], 24), T(0, 0, .82), hexc("#5a2f12"), "mirror")
b.add(tube([(.46, 0, .76), (.70, 0, .74), (.80, 0, .50), (.68, 0, .26), (.46, 0, .24)], [.065] * 5, 9), None, IVORY, "cloth")
b.object()

# --- Giant iron fist: curled fingers face the camera, the forearm rises towards the back ---
b = Builder("fist")
F = T(0, 0, .42) @ R('Z', 180) @ R('X', 48)
LIGHT, HOT = hexc("#7d879e"), hexc("#ff5a1e")
b.add(box(1.16, .80, .84, .16, 2), F @ T(0, -.02, -.30), hexc("#565e74"), "armor")
b.add(box(1.02, .60, .50, .05), F @ T(0, .12, -.16), HOT, "glow")
for i in range(4):
    x = -.435 + i * .29
    b.add(box(.262, .34, .56, .09, 2), F @ T(x, .40, -.22), LIGHT, "armor")
    b.add(box(.262, .46, .26, .09, 2), F @ T(x, .22, -.44), LIGHT, "armor")
    b.add(lathe([(.10, 0), (.085, .07), (0, .20)], 7), F @ T(x, .56, .18) @ R('X', -58), GOLD, "armor", angle=20)
b.add(box(.74, .26, .28, .10, 2), F @ T(.16, .60, -.40) @ R('Y', -12), hexc("#949eb4"), "armor")
b.add(lathe([(.44, 0), (.50, .10), (.60, .55), (.68, .64), (.64, .74), (.5, .76), (0, .74)], 22), F @ T(0, -.05, .46), hexc("#4a5166"), "armor")
b.add(hoop(.60, .07, 1.04), F @ T(0, -.05, 0), GOLD, "armor")
b.add(hoop(.50, .045, .60), F @ T(0, -.05, 0), HOT, "glow")
for x, y, a in ring(6, .58):
    b.add(lathe([(.10, 0), (0, .40)], 6), F @ T(x, y - .05, .84) @ R('Z', a) @ R('Y', 62), GOLD, "armor", angle=20)
b.object()

# --- Iron plate and mirror ---
b = Builder("ironplate")
b.add(plate([(-.26, .0), (-.32, .5), (-.2, .74), (.2, .74), (.32, .5), (.26, .0), (0, -.12)], .09, .03), None, IRON, "armor")
b.add(ball(.11, .06, .11, 12, 8), T(0, .05, .36), GOLD, "armor")
b.object()

b = Builder("mirror")
OUT_L = [(-.34, 0), (-.46, .5), (-.46, 1.15), (-.28, 1.5), (0, 1.72), (.28, 1.5), (.46, 1.15), (.46, .5), (.34, 0), (0, -.14)]
b.add(plate(OUT_L, .10, .03), None, hexc("#f0b8a8"), "armor")
b.add(plate([(x * .80, .76 + (z - .76) * .84) for x, z in OUT_L], .15, .02), None, hexc("#f4e6f4"), "mirror")
b.add(crystal(.10, .34, 6, 3), T(0, 0, 1.62), hexc("#ff9ad0"), "glow")
b.object()

# --- Refreshments: can, pastry and the banquet table ---
b = Builder("can")
b.add(lathe([(.13, 0), (.17, .04), (.17, .50), (.135, .56), (.13, .57), (0, .55)], 20), T(0, 0, -.28), lambda p, n: STEEL if abs(p.z) > .235 else (WHITE if math.sin(math.atan2(p.y, p.x) * 2 + p.z * 9) > .55 else hexc("#19c860")), "armor")
b.object()


def pastry(b, M=None):
    M = M or Matrix()
    b.add(plate([(-.24, 0), (.24, 0), (0, .38)], .15, .05, 2), M @ R('X', 90), lambda p, n: mix(hexc("#e8a548"), hexc("#a85a1e"), n.z * -.5 + .3), "cloth")
    for i in range(7):
        b.add(ball(.017, .017, .012, 5, 4), M @ T(rng.uniform(-.1, .1), -rng.uniform(.05, .22), .08), hexc("#fff3d0"), "cloth")


b = Builder("pastry")
pastry(b, T(0, .18, 0))
b.object()

b = Builder("table")
b.add(box(3.6, 1.5, .10, .03), T(0, 0, .92), WOOD, "cloth")
b.add(box(3.66, 1.56, .52, .02, taper=.99), T(0, 0, .52), lambda p, n: WHITE if p.z > .66 else hexc("#22b46a"), "cloth")
b.add(box(3.7, .62, .03, .01), T(0, 0, 1.02), hexc("#1d8a52"), "cloth")
for sx in (-1.45, 1.45):
    for sy in (-.5, .5):
        b.add(lathe([(.10, 0), (.07, .1), (.09, .6), (0, .6)], 8), T(sx, sy, 0), WOOD_D, "cloth")
b.add(lathe([(.52, 0), (.56, .05), (.4, .05), (0, .04)], 20), T(0, 0, 1.05), STEEL, "armor")
b.add(ball(.36, .27, .24, 14, 10), T(0, 0, 1.28), hexc("#b5652a"), "cloth")
for k in (-1, 1):
    b.add(tube([(.25 * k, .1, 1.24), (.46 * k, .16, 1.36)], [.09, .04], 8), None, hexc("#c87a38"), "cloth")
    b.add(lathe([(.10, 0), (.11, .3), (.045, .42), (.045, .56), (0, .56)], 12), T(.78 * k, .32, 1.05), hexc("#1f9a4d"), "armor")
    b.add(lathe([(.10, 0), (.11, .3), (.045, .42), (.045, .56), (0, .56)], 12), T(1.0 * k, -.34, 1.05), hexc("#c23a3a"), "armor")
    b.add(lathe([(.30, 0), (.33, .04), (0, .03)], 16), T(1.3 * k, .12, 1.05), WHITE, "cloth")
    for i in range(4):
        pastry(b, T(1.3 * k + math.cos(i * 1.6) * .12, .12 + math.sin(i * 1.6) * .1 + .16, 1.16 + i * .05) @ R('Z', i * 80) @ S(.62))
    b.add(tube([(.55 * k, -.42, 1.05), (.55 * k, -.42, 1.34)], [.035, .035], 8), None, IVORY, "cloth")
    b.add(ball(.045, .045, .09, 8, 6), T(.55 * k, -.42, 1.44), hexc("#ffc35a"), "glow")
b.object()

# --- Eruptions from the ground ---
b = Builder("crystal")
b.add(crystal(.20, 1.5, 6, 2, .35), None, grad(hexc("#c9c9e8"), WHITE, 0, 1.4), "mirror", angle=10)
b.add(crystal(.12, .85, 6, 5, .35), T(.17, .05, 0) @ R('Y', 20), grad(hexc("#c9c9e8"), WHITE, 0, .8), "mirror", angle=10)
b.add(crystal(.10, .7, 5, 8, .35), T(-.15, -.06, 0) @ R('Y', -24), grad(hexc("#c9c9e8"), WHITE, 0, .7), "mirror", angle=10)
b.object()

b = Builder("spike")
b.add(crystal(.34, 1.35, 5, 4, .6), None, grad(hexc("#39404f"), hexc("#a3aebd"), 0, 1.3), "cloth", angle=10)
b.add(crystal(.20, .75, 5, 9, .6), T(.26, .08, 0) @ R('Y', 26), grad(hexc("#39404f"), hexc("#8e99a8"), 0, .8), "cloth", angle=10)
b.object()
# --- DuckDuck: a giant jachnun that turns around its own middle, the buffalo in him, a black feather ---
b = Builder("jachnun")
side = [(.545, -.93), (.575, -.80), (.585, -.45), (.60, 0), (.585, .45), (.575, .80), (.545, .93)]
rim = [0, .06, .12, .18, .24, .30, .36, .42, .48]
roll = lathe([(r, -.98 + .05 * r) for r in rim] + side + [(r, .98 - .05 * r) for r in reversed(rim)], 44)
for v in roll.verts:
    a, q = math.atan2(v.co.y, v.co.x) / math.tau + .5, math.hypot(v.co.x, v.co.y)
    if q > .5:  # The loose end of the dough and the folds of the thin sheet.
        k = 1 + .13 * a + .012 * math.sin(a * math.tau * 11 + 2.5 * v.co.z) + .010 * math.sin(7 * v.co.z + a * 9)
        v.co.x, v.co.y = v.co.x * k, v.co.y * k
    elif q > .01:
        v.co.z -= math.copysign(.055 * ((q / .12 - a) % 1), v.co.z)


def baked(p, n):
    a, q = math.atan2(p.z, p.y) / math.tau + .5, math.hypot(p.y, p.z)
    if abs(n.x) > .6:
        return mix(hexc("#7c3a0e"), hexc("#ffdf9a"), smooth(.05, .55, (q / .12 - a) % 1))
    brown = .5 + .5 * math.sin(a * math.tau * 3 + 2.2 * p.x + 1.4 * math.sin(3 * p.x))
    return mix(mix(hexc("#a8540f"), hexc("#f3a93c"), brown), hexc("#4a2006"), .8 * smooth(.10, .0, min(a, 1 - a)))


b.add(roll, R('Y', 90), baked, "leather", angle=60)
b.object()

b = Builder("buffalo")
HORN = [(.12, .98, .80), (.40, .93, .78), (.68, 1.00, .92), (.78, 1.10, 1.18), (.64, 1.20, 1.42)]
b.add(ball(.36, .66, .37, 16, 12), T(0, -.12, .80), WHITE, "cloth")
b.add(ball(.40, .40, .46, 16, 12), T(0, .30, .96), WHITE, "cloth")
b.add(tube([(0, .46, .98), (0, .78, .86), (0, .98, .70)], [.31, .26, .19], 12), None, WHITE, "cloth")
b.add(ball(.21, .27, .18, 12, 9), T(0, 1.04, .66) @ R('X', -30), WHITE, "cloth")
b.add(ball(.14, .15, .12, 10, 8), T(0, 1.26, .50), WHITE, "cloth")
for k in (-1, 1):
    b.add(limb([(x * k, y, z) for x, y, z in HORN], [.15, .145, .115, .065, .008], 9, 14), None, WHITE, "cloth")
    b.add(ball(.13, .05, .07, 8, 6), T(.30 * k, .90, .66) @ R('Y', 24 * k), WHITE, "cloth")
    b.add(ball(.034), T(.13 * k, 1.20, .72), WHITE, "glow")
    b.add(tube([(.18 * k, .34, .68), (.20 * k, .70, .52), (.18 * k, .94, .34), (.18 * k, 1.08, .24)], [.14, .10, .065, .085], 8), None, WHITE, "cloth")
    b.add(tube([(.18 * k, -.52, .68), (.21 * k, -.78, .54), (.18 * k, -.98, .46), (.18 * k, -1.20, .24)], [.18, .12, .065, .08], 8), None, WHITE, "cloth")
b.add(tube([(0, -.74, .92), (0, -.98, 1.02), (0, -1.22, .92), (0, -1.36, .78)], [.045, .035, .03, .075], 7), None, WHITE, "cloth")
b.object()

b = Builder("horns")
for k in (-1, 1):
    b.add(limb([(x * k, y - 1.0, z - .78) for x, y, z in HORN], [.15, .145, .115, .065, .008], 10, 16), None, WHITE, "cloth")
b.add(tube([(-.14, -.02, .02), (0, 0, .05), (.14, -.02, .02)], [.09, .11, .09], 9), None, WHITE, "cloth")
b.object()

b = Builder("feather")
b.add(limb([(0, -.30, 0), (0, -.08, .025), (0, .18, .03), (0, .44, 0)], [.03, .105, .085, .004], 8, 12, flat=.16, ref=(0, 0, 1)), None, lambda p, n: mix(hexc("#130d24"), hexc("#a55cff"), smooth(.12, .44, p.y)), "leather")
b.add(tube([(0, -.50, -.01), (0, -.28, 0)], [.007, .013], 6), None, hexc("#cbb8ff"), "cloth")
b.object()

# --- The golden peanut of the peanut rain: two bulbs, eight ridges along it and the little pits between them -----------
def shell(p):
    """How far a point of the shell stands out: 1 on a ridge, 0 in a pit."""
    a = math.atan2(p.z, p.x)
    return (.5 + .5 * math.cos(8 * a)) * .6 + (.5 + .5 * math.cos(p.y * 52 + 2.0 * math.sin(4 * a))) * .4


b = Builder("peanut")
nut = limb([(0, -.44, 0), (0, -.40, 0), (.01, -.27, 0), (0, -.12, 0), (0, .02, 0), (-.01, .15, 0), (0, .28, 0), (0, .37, 0), (0, .41, 0)],
           [.02, .11, .205, .195, .145, .185, .19, .10, .02], 48, 52)
for v in nut.verts:
    out = Vector((v.co.x, 0, v.co.z))
    v.co += out * (.13 * shell(v.co) - .05)
b.add(nut, T(0, 0, .2), lambda p, n: mix(hexc("#9c5f12"), hexc("#ffd978"), smooth(.12, .75, shell(Vector((p.x, p.y, p.z - .2))))), "armor", angle=60)
b.object()

# --- Oran: a wrench that flies, a nut, a propeller, the drone with ears, the elephant that is an airplane ---
ORANGE, SILVER, HIDE, HIDE_D, PINK = hexc("#ff8a2a"), hexc("#d5dce6"), hexc("#7d8698"), hexc("#4d5565"), hexc("#c48f8c")
b = Builder("wrench")
L = R('X', 90)
jaw = [(-.09, .52), (-.25, .68), (-.29, .90), (-.21, 1.10), (-.10, 1.14), (-.10, .86), (.10, .86), (.10, 1.14), (.21, 1.10), (.29, .90), (.25, .68), (.09, .52)]
b.add(plate([(-.10, -.58), (.10, -.58), (.075, -.2), (.075, .2), (.10, .58), (-.10, .58), (-.075, .2), (-.075, -.2)], .12, .03), L, SILVER, "armor", angle=50)
b.add(plate([(-.03, -.42), (.03, -.42), (.03, .42), (-.03, .42)], .135, .01), L, ORANGE, "glow")
for turn, k in ((0, 1.0), (180, .74)):
    b.add(plate(list(reversed(jaw)), .17, .035), L @ R('Y', turn) @ T(0, 0, .52) @ S(k) @ T(0, 0, -.52), SILVER, "armor", angle=50)
b.object()

b = Builder("nut")
b.add(lathe([(.11, -.08), (.21, -.08), (.23, -.05), (.23, .05), (.21, .08), (.11, .08), (.11, -.08)], 6, cap=False), None, GOLD, "armor", angle=25)
b.object()

b = Builder("propeller")  # Stands like the one of an airplane and turns around Y.
b.add(lathe([(.075, -.06), (.08, 0), (.05, .07), (0, .10)], 12), R('X', -90), IRON, "armor")
for i in range(3):
    b.add(plate([(-.03, .04), (.05, .10), (.085, .42), (.01, .66), (-.06, .58), (-.055, .20)], .028, .008), R('Y', 120 * i), lambda p, n: ORANGE if math.hypot(p.x, p.z) > .54 else hexc("#3b3f4a"), "armor")
b.object()

b = Builder("drone")
b.add(ball(.34, .44, .24, 20, 14), T(0, 0, .40), lambda p, n: mix(HIDE, HIDE_D, .7 * smooth(.2, -1, n.z)), "armor", angle=70)
b.add(hoop(.35, .035, 0, 26), T(0, 0, .42) @ S(1, 1.28, 1), GOLD, "armor")
b.add(ball(.23, .24, .22, 16, 12), T(0, .44, .42), HIDE, "armor", angle=70)
b.add(tube([(0, .62, .40), (0, .80, .30), (0, .86, .12), (0, .98, .02)], [.09, .075, .06, .05], 10), None, HIDE, "armor")
b.add(ball(.065, .045, .065, 10, 8), T(0, 1.0, .01), hexc("#ff3b2e"), "glow")
b.add(ball(.15, .15, .08, 14, 8), T(0, -.02, .16), hexc("#8ff2ff"), "glow")
for s in (1, -1):
    b.add(ball(.25, .05, .23, 16, 10), T(.34 * s, .40, .52) @ R('Z', -18 * s), mix(HIDE, PINK, .35), "armor", angle=70)
    b.add(tube([(.10 * s, .62, .34), (.15 * s, .78, .28), (.15 * s, .90, .34)], [.032, .026, .006], 8), None, IVORY, "cloth")
    b.add(ball(.055, .04, .06, 10, 8), T(.12 * s, .63, .50), hexc("#8ff2ff"), "glow")
    b.add(tube([(.30 * s, -.30, .16), (.34 * s, -.34, .02), (.34 * s, .30, .02), (.30 * s, .26, .16)], [.025] * 4, 7), None, IRON, "armor")
    for f in (1, -1):
        b.add(tube([(.20 * s, .18 * f, .44), (.66 * s, .56 * f, .50)], [.055, .045], 8), None, GOLD, "armor")
        b.add(lathe([(.09, .42), (.10, .46), (.10, .56), (.06, .60), (0, .60)], 14), T(.66 * s, .56 * f, 0), IRON, "armor", angle=50)
b.object()

b = Builder("jumbo")
hide = lambda p, n: mix(HIDE, HIDE_D, .65 * smooth(.1, -1, n.z))
b.add(ball(.52, 1.02, .47, 28, 20), T(0, -.10, .60), hide, "cloth", angle=80)
b.add(ball(.40, .42, .40, 24, 16), T(0, .92, .88), hide, "cloth", angle=80)
way = spline([(0, 1.18, .86), (0, 1.52, .74), (0, 1.86, .84), (0, 2.02, 1.12), (0, 1.94, 1.36)], [.19, .155, .12, .095, .085], 20)
b.add(tube([p for p, _ in way], [r * (1.04 if i % 2 else .96) for i, (_, r) in enumerate(way)], 14), None, hide, "cloth", angle=80)
for s in (1, -1):
    def fan(u, v, s=s):
        a, far = math.radians(118 - 200 * v), .74 * (.35 + .65 * smooth(0, .2, v)) * (.86 + .26 * math.sin(v * math.pi) ** .8)
        return Vector((s * (.33 + max(-.02, math.cos(a) * far * u + .05)), .86 - .30 * u * u, .98 + math.sin(a) * far * u))
    b.add(sheet(fan, 10, 24, .045), None, lambda p, n: mix(HIDE, PINK, .5) if n.y > .15 else mix(HIDE, HIDE_D, .3), "cloth", angle=85)
    b.add(tube([(.17 * s, 1.20, .72), (.25 * s, 1.46, .62), (.26 * s, 1.72, .72)], [.06, .048, .008], 10), None, IVORY, "cloth")
    b.add(tube([(.19 * s, 1.26, .70), (.21 * s, 1.33, .67)], [.072, .069], 10, caps=False), None, GOLD, "armor")
    M = T(.17 * s, 1.20, 1.10) @ R('Z', -14 * s) @ R('X', -62)
    b.add(lathe([(.09, -.02), (.125, 0), (.13, .03), (.10, .05), (.095, .02)], 18), M, GOLD, "armor", angle=50)
    b.add(lathe([(.10, .02), (.06, .045), (0, .052)], 16), M, hexc("#58c8ff"), "glow")
    b.add(ball(.045, .035, .05, 10, 8), T(.25 * s, 1.22, .93), BLACK, "armor")
    wing = [(.36, -.34), (1.72, -.16), (1.96, .04), (1.84, .26), (.36, .50)]
    b.add(plate(wing if s > 0 else [(-x, y) for x, y in reversed(wing)], .085, .03), T(0, 0, .66) @ R('Y', -5 * s) @ R('X', -90), lambda p, n: ORANGE if abs(p.x) > 1.5 else SILVER, "armor", angle=50)
    b.add(lathe([(.09, -.34), (.17, -.26), (.20, -.05), (.20, .12), (.15, .20), (0, .21)], 18), T(1.0 * s, .40, .74) @ R('X', -90), lambda p, n: hexc("#d23a2c") if p.y > .48 else SILVER, "armor", angle=50)
    fin = [(.05, -.16), (.62, -.10), (.66, .06), (.05, .20)]
    b.add(plate(fin if s > 0 else [(-x, y) for x, y in reversed(fin)], .06, .02), T(0, -1.06, .90) @ R('X', -90), SILVER, "armor", angle=50)
    for y in (.48, -.62):
        b.add(tube([(.30 * s, y, .46), (.33 * s, y - .10, .22), (.33 * s, y - .26, .08)], [.19, .165, .17], 12), None, hide, "cloth", angle=70)
b.add(plate([(-1.34, .80), (-.78, .92), (-.98, 1.62), (-1.36, 1.66)], .07, .025), R('Z', 90), lambda p, n: ORANGE if p.z > 1.3 else SILVER, "armor", angle=50)
b.add(ball(.40, .42, .10, 18, 8), T(0, -.02, 1.06), hexc("#7a4a2c"), "cloth", angle=70)
b.add(hoop(.41, .035, 0, 26), T(0, -.02, 1.07) @ S(1, 1.05, 1), GOLD, "armor")
for y, rx, rz in ((.36, .475, .43), (-.44, .50, .455)):
    b.add(tube([(math.cos(math.tau * i / 26) * rx, y, .60 + math.sin(math.tau * i / 26) * rz) for i in range(27)], [.045] * 27, 7, caps=False), None, hexc("#5a3a24"), "cloth")
b.object()

# --- Aria, the black rabbit: sitting, jumping and as the Great Aria, whose ears are her wings ---
FUR, FUR_L, SNOW, INNER = hexc("#0d0d1a"), hexc("#20203a"), hexc("#e9e6ea"), hexc("#b9b1bd")
LEMON, LEMON_D, PITH = hexc("#ffd92a"), hexc("#eda21a"), hexc("#fff6cf")


def coat(p, n):
    """Black, a little lighter where the light falls, with a pale stripe along the underside."""
    return mix(mix(FUR, FUR_L, .55 * smooth(.2, 1, n.z)), hexc("#9c97a2"), .75 * smooth(-.45, -.85, n.z))


def lock(b, way, w, col=FUR, tip=FUR_L, ref=(0, 0, 1)):
    a, d = Vector(way[0]), Vector(way[-1]) - Vector(way[0])
    b.add(limb(way, [w * .8, w, w * .05], 4, 4, flat=.5, ref=ref), None, lambda p, n: mix(col, tip, smooth(.2, 1, (p - a).dot(d) / d.length_squared)), "cloth", angle=80)


def rabbit_head(b, M, wide=1.0):
    """The head around the origin of M: white around the eye, at the nostrils, the lips, the chin and along the jaw."""
    up = lambda x, y, z: M @ Vector((x, y, z))
    b.add(ball(.185 * wide, .215, .180, 24, 16), M, coat, "cloth", angle=80)
    b.add(ball(.128 * wide, .140, .105, 18, 12), M @ T(0, .150, -.045), coat, "cloth", angle=80)
    b.add(ball(.020, .014, .013, 8, 6), M @ T(0, .288, -.012), hexc("#4a2f35"), "armor")
    for k in (-1, 1):
        b.add(ball(.072 * wide, .078, .062, 14, 10), M @ T(.052 * k, .205, -.072), coat, "cloth", angle=80)
        b.add(limb([up(.004 * k, .294, -.026), up(.024 * k, .288, -.052), up(.052 * k, .270, -.078), up(.074 * k, .240, -.090)], [.006, .011, .010, .003], 6, 8), None, SNOW, "cloth", angle=80)
        b.add(limb([up(.012 * k, .296, .002), up(.028 * k, .286, .008), up(.040 * k, .272, .002)], [.004, .007, .002], 5, 5), None, SNOW, "cloth", angle=80)
        b.add(limb([up(.030 * k, .238, -.128), up(.090 * k * wide, .170, -.136), up(.140 * k * wide, .070, -.118), up(.176 * k * wide, -.030, -.060)], [.010, .016, .014, .003], 6, 9), None, SNOW, "cloth", angle=80)
        at = M @ T(.142 * k * wide, .110, .042) @ R('Z', -58 * k)
        b.add(ball(.052, .022, .045, 14, 8), at, SNOW, "cloth", angle=80)
        b.add(ball(.042, .026, .036, 14, 8), at @ T(0, .004, 0), hexc("#24120c"), "armor", angle=180)
        b.add(ball(.011, .008, .011, 7, 5), at @ T(.012, .028, .013), WHITE, "glow")
        for i in range(4):
            b.add(limb([up(.070 * k, .235, -.050 - .013 * i), up(.190 * k, .230, -.030 - .035 * i), up(.330 * k, .170, -.030 - .065 * i)], [.0035, .0030, .0012], 4, 5), None, SNOW, "cloth")
        for i in range(3):
            lock(b, [up(.150 * k * wide, .02 - .03 * i, -.05 - .02 * i), up(.200 * k * wide, -.02 - .03 * i, -.10 - .02 * i), up(.205 * k * wide, -.06 - .03 * i, -.17 - .02 * i)], .034, ref=(k, 0, 0))
    b.add(ball(.040, .026, .016, 10, 6), M @ T(0, .238, -.128), SNOW, "cloth", angle=80)


def rabbit_ear(b, root, tip, w, front):
    """A short ear, dark outside and pale inside."""
    root, tip, front = Vector(root), Vector(tip), Vector(front).normalized()
    way = [root, root.lerp(tip, .35) - front * .012, root.lerp(tip, .72) - front * .010, tip]
    b.add(limb(way, [w * .62, w, w * .80, w * .10], 12, 10, flat=.36, ref=front), None, lambda p, n: mix(FUR, FUR_L, .5 * smooth(0, 1, n.z)), "cloth", angle=80)
    way = [p + front * w * .22 for p in (root.lerp(tip, .10), root.lerp(tip, .38), root.lerp(tip, .70), root.lerp(tip, .92))]
    b.add(limb(way, [w * .34, w * .66, w * .50, w * .06], 10, 8, flat=.28, ref=front), None, lambda p, n: mix(INNER, SNOW, .5), "cloth", angle=80)


def collar(b, M, r):
    b.add(tube([(math.cos(math.tau * i / 22) * r, math.sin(math.tau * i / 22) * r, 0) for i in range(23)], [.017] * 23, 7, 1.5, caps=False), M, LEMON, "cloth", angle=80)
    N = M @ T(0, r + .012, -.045)
    b.add(ball(.032, .026, .040, 12, 8), N, LEMON, "armor", angle=80)
    b.add(ball(.010, .010, .014, 7, 5), N @ T(0, 0, -.042), LEMON_D, "armor")
    b.add(plate([(0, 0), (.022, .018), (.060, .006), (.030, -.012)], .008, .002), N @ T(.004, .004, .036), hexc("#58b83a"), "cloth")


def white_hairs(b, places):
    for x, y, z in places:
        p = Vector((x, y, z))
        b.add(limb([p, p + Vector((x * .06, -.035, .012)), p + Vector((x * .08, -.075, .004))], [.003, .003, .001], 4, 3), None, SNOW, "cloth")


b = Builder("aria")
b.add(ball(.292, .375, .300, 28, 18), T(0, -.10, .300), coat, "cloth", angle=80)
b.add(ball(.225, .235, .245, 22, 14), T(0, .150, .272), coat, "cloth", angle=80)
rabbit_head(b, T(0, .335, .490) @ R('X', -6), 1.06)
for k in (-1, 1):
    b.add(ball(.150, .225, .200, 18, 12), T(.185 * k, -.185, .200), coat, "cloth", angle=80)
    b.add(ball(.062, .165, .046, 14, 8), T(.215 * k, .020, .046), lambda p, n: mix(FUR, SNOW, smooth(.09, .15, p.y)), "cloth", angle=80)
    b.add(limb([(.090 * k, .255, .260), (.092 * k, .310, .130), (.090 * k, .345, .034)], [.066, .046, .044], 10, 7), None, lambda p, n: mix(SNOW, FUR, smooth(.030, .085, p.z)), "cloth", angle=80)
    b.add(ball(.044, .062, .030, 10, 6), T(.090 * k, .370, .030), lambda p, n: mix(FUR, SNOW, smooth(.36, .41, p.y)), "cloth", angle=80)
    b.add(limb([(.235 * k, -.30, .10), (.262 * k, -.12, .085), (.225 * k, .08, .105)], [.010, .024, .008], 6, 8), None, hexc("#a7a2ad"), "cloth", angle=80)
    rabbit_ear(b, (.074 * k, .270, .625), (.150 * k, .195, .855), .066, (.42 * k, 1, .10))
    for i in range(3):
        lock(b, [(.05 * k + .04 * (i - 1), .365, .33), (.055 * k + .045 * (i - 1), .405, .26), (.045 * k + .04 * (i - 1), .385, .17)], .040, ref=(0, 1, 0))
b.add(ball(.075, .070, .080, 12, 8), T(0, -.455, .215), lambda p, n: mix(FUR_L, SNOW, smooth(.1, -.8, n.z)), "cloth", angle=80)
collar(b, T(0, .205, .425) @ R('X', -36), .238)
white_hairs(b, [(rng.uniform(-.17, .17), y, .305 + .295 * math.sqrt(max(0, 1 - ((y + .10) / .36) ** 2 - .35))) for y in (rng.uniform(-.36, .12) for _ in range(16))])
b.object()


def stretched(b, head):
    """She flies: paws in front, paws behind."""
    b.add(ball(.250, .440, .245, 26, 18), T(0, -.04, .40), coat, "cloth", angle=80)
    b.add(ball(.225, .240, .225, 20, 14), T(0, -.270, .405), coat, "cloth", angle=80)
    b.add(ball(.205, .210, .205, 20, 14), T(0, .250, .420), coat, "cloth", angle=80)
    rabbit_head(b, head)
    for k in (-1, 1):
        b.add(limb([(.095 * k, .27, .34), (.110 * k, .47, .27), (.100 * k, .68, .26)], [.070, .048, .040], 10, 8), None, lambda p, n: mix(FUR, SNOW, smooth(.62, .68, p.y)), "cloth", angle=80)
        b.add(ball(.044, .062, .034, 10, 6), T(.100 * k, .705, .258), SNOW, "cloth", angle=80)
        b.add(limb([(.130 * k, -.30, .36), (.160 * k, -.52, .30), (.140 * k, -.70, .33), (.125 * k, -.96, .27)], [.118, .086, .050, .040], 12, 10), None, lambda p, n: mix(FUR, SNOW, smooth(-.90, -.97, p.y)), "cloth", angle=80)
        b.add(ball(.044, .095, .030, 10, 6), T(.125 * k, -1.02, .255), SNOW, "cloth", angle=80)
        for i in range(3):
            lock(b, [(.14 * k, -.06 - .15 * i, .27), (.17 * k, -.12 - .15 * i, .21), (.16 * k, -.20 - .15 * i, .17)], .044, tip=hexc("#8d8894"), ref=(k, 0, 0))
    b.add(ball(.078, .080, .080, 12, 8), T(0, -.540, .485), lambda p, n: mix(FUR_L, SNOW, smooth(.1, -.8, n.z)), "cloth", angle=80)
    collar(b, T(0, .345, .455) @ R('X', 66), .192)
    white_hairs(b, [(rng.uniform(-.12, .12), rng.uniform(-.36, .22), .628) for _ in range(14)])


b = Builder("aria_leap")
stretched(b, T(0, .520, .535) @ R('X', 2))
for k in (-1, 1):
    rabbit_ear(b, (.070 * k, .440, .680), (.135 * k, .235, .850), .060, (.55 * k, .5, 1))
b.object()

b = Builder("aria_great")
stretched(b, T(0, .520, .540) @ S(1.12))
b.object()

for side, k in (("aria_wing_l", 1), ("aria_wing_r", -1)):
    b, M = Builder(side), S(k, 1, 1)  # An ear like a wing: it hangs on the origin and reaches to the side.
    def wing(u, v):
        """u from the root to the tip, v from the front edge to the back."""
        w = .235 * (.34 + .66 * smooth(0, .34, u)) * math.sqrt(max(0, 1 - max(0, (u - .52) / .48) ** 2.4))
        return Vector((-.84 * u, (.5 - v) * 2 * w - .16 * u * u, .10 * math.sin(u * 2.2) - .055 * (1 - (2 * v - 1) ** 2) * (1 - u * .5)))
    b.add(sheet(wing, 16, 12, .040), M, lambda p, n: mix(INNER, hexc("#c89aa8"), .45) if n.z > .25 else mix(FUR, FUR_L, .5), "cloth", angle=80)
    for v in (0, 1):
        b.add(limb([wing(u / 12, v) for u in range(12)] + [wing(.985, v)], [.046] * 11 + [.022, .008], 7, 22), M, FUR, "cloth", angle=80)
    for i in range(13):  # Long hairs along the back edge, like feathers.
        p = wing(.20 + .06 * i, 1)
        lock(b, [M @ (p + Vector((0, .04, 0))), M @ (p + Vector((-.03, -.10, -.005))), M @ (p + Vector((-.08, -.23 + .009 * i, -.03)))], .036, tip=hexc("#4a4860"))
    b.object()

# --- A ball of fur ---
b = Builder("furball")
b.add(ball(.36, .36, .33, 18, 12), T(0, 0, .37), FUR, "cloth", angle=80)
for i in range(120):
    q, a = 1 - 2 * (i + .5) / 120, i * 2.39996
    f = math.sqrt(1 - q * q)
    c = Vector((math.cos(a) * f, math.sin(a) * f, q * .92))
    side = c.cross(Vector((math.sin(i * 1.3), math.cos(i * 1.3), .6))).normalized()
    p, l = Vector((0, 0, .37)) + c * .32, rng.uniform(.16, .24)
    if p.z < .10:
        continue
    lock(b, [p, p + c * .11 + side * l * .5, p + c * .12 + side * l], .048, FUR_L, SNOW if i % 7 == 0 else hexc("#8a83a2"), c)
b.object()

b = Builder("tuft")
for i in range(5):
    a = (i - 2) * .32
    lock(b, [(0, 0, 0), (math.sin(a) * .16, .03 * (i % 2), .15), (math.sin(a) * .40, .02, .27 - .02 * abs(i - 2))], .055, FUR_L, SNOW if i == 1 else hexc("#8a83a2"), (0, 1, 0))
b.object()

# --- What Rotem throws: his quills, with and without a lemon ---
def lemon(b, M, s):
    b.add(lathe([(0, -.02), (.10, 0), (.13, .06), (.27, .17), (.345, .34), (.355, .50), (.31, .68), (.19, .83), (.11, .90), (.075, .98), (0, 1.0)], 20), M @ S(s), lambda p, n: mix(LEMON, LEMON_D, .45 * smooth(.2, -1, n.z)), "armor", angle=80)


def quill(b, y0, y1, w):
    span = y1 - y0
    def bands(p, n):
        t = (p.y - y0) / span
        return mix(mix(mix(mix(hexc("#3a281f"), hexc("#f8e8c0"), smooth(.16, .20, t)), hexc("#3a281f"), smooth(.40, .44, t)), hexc("#f8e8c0"), smooth(.62, .66, t)), hexc("#fff3a0"), smooth(.86, .94, t))
    b.add(limb([(0, y0, 0), (0, y0 + span * .3, 0), (0, y0 + span * .7, 0), (0, y1, 0)], [w * .55, w, w * .85, w * .05], 9, 24), None, bands, "armor", angle=80)


b = Builder("quill")
quill(b, -.62, .62, .040)
b.object()

b = Builder("lemon_quill")
quill(b, -.80, .95, .050)
lemon(b, T(0, -.10, 0) @ R('X', -90), .56)
for a in (0, 125, 245):
    b.add(plate([(0, 0), (-.07, .10), (-.075, .19), (0, .32), (.075, .19), (.07, .10)], .018, .005), T(0, -.10, 0) @ R('Y', a) @ R('X', 62), hexc("#58b83a"), "cloth", angle=50)
b.object()

b = Builder("lemon_slice")  # Stands like a coin on its edge, its middle on the origin.
b.add(lathe([(0, -.03), (.27, -.03), (.30, -.015), (.30, .015), (.27, .03), (0, .03)], 26), R('X', -90), lambda p, n: LEMON if math.hypot(p.x, p.z) > .275 else PITH, "armor", angle=50)
for i in range(8):
    a = math.tau * i / 8
    wedge = [(math.cos(a + o) * .30 * q, math.sin(a + o) * .30 * q) for q, o in ((.14, .36), (.76, .06), (.80, .20), (.81, .39), (.80, .58), (.76, .72))]
    b.add(plate(wedge, .078, .008), None, hexc("#ffe34a"), "glow")
b.object()

# --- What Luria brings along: the chair of every garden and his pocket knife ---
b = Builder("chair")
garden_chair(b, T(), hexc("#eef3fc"), None, "plastic", 1.7)
b.object()

b = Builder("knife")
pocket_knife(b, R('X', -90))
b.object()
export("fx.glb")
