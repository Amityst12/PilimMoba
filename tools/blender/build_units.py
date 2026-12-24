"""Lane minions (little elephant soldiers) and the baby mammoths that roam the bridge.
Every moving part is its own mesh with the origin at its joint; the scripts in Godot swing them.
Units face +Y. Run: blender --background --python tools/blender/build_units.py"""
import sys, os
sys.path.insert(0, os.path.dirname(__file__))
from common import *
from elephants import *

reset()
random.seed(11)
SKIN, SKIN_D, SKIN_L = hexc("#8b97ab"), hexc("#566179"), hexc("#b4bfd0")
PINK, WHITE, CLOTH_D = hexc("#d99aa0"), (1, 1, 1), (.55, .55, .55)
STEEL, GOLD, WOOD, LEATHER = hexc("#aeb8c6"), hexc("#d9a648"), hexc("#7a5334"), hexc("#5b3d2a")
FACE = R('Z', 180)


def small_head(b, z, y, s, skin, skin_d, ears=True, ear_size=.42):
    M = T(0, y, z) @ S(s)
    b.add(ball(.30, .29, .30, 16, 11), M, skin, "cloth")
    b.add(ball(.20, .2, .16, 12, 7), M @ T(0, .0, .2), skin, "cloth")
    b.add(ball(.13, .1, .1, 10, 7), M @ T(.13, .2, -.06), skin, "cloth", mirror=True)
    trunk(b, [(0, .2, .02), (0, .36, -.10), (0, .40, -.30), (0, .50, -.44), (0, .64, -.40)], .115, .06, skin, M, 9, "cloth", n=11)
    tusk(b, smooth_path([(.13, .2, -.10), (.19, .38, -.17), (.21, .54, -.10), (.18, .60, .04)], 8), .045, M, 7, mat="cloth")
    b.add(ball(.052, .035, .062, 10, 7), M @ T(.135, .255, .07) @ R('Z', -20), hexc("#15161f"), "cloth", mirror=True)
    b.add(ball(.018, .015, .02, 6, 5), M @ T(.142, .287, .095), WHITE, "cloth", mirror=True)
    if ears:
        for f in (1, -1):
            b.add(ear(Matrix(), ear_size, 0, .09), M @ S(f, 1, 1) @ T(.22, -.02, .06) @ S(1, -1, 1) @ R('Z', 14),
                  lambda p, n: mix(PINK, skin_d, .25) if n.y > .25 else skin_d, "cloth")


# --- Melee: armoured guard with a war hammer and a round shield ---
b = Builder("melee_body")
b.add(ball(.35, .31, .36, 18, 12), T(0, 0, .60), SKIN, "cloth")
b.add(lathe([(.30, .80), (.365, .64), (.385, .46), (.42, .27), (.39, .26)], 18, 1, .9), None, grad(CLOTH_D, WHITE, .25, .6), "team_char")
b.add(lathe([(.385, .47), (.405, .5), (.405, .55), (.38, .58)], 18, 1, .9), None, LEATHER, "cloth")
b.add(ball(.07, .03, .07, 10, 7), T(0, .355, .525), GOLD, "armor")
b.add(lathe([(.36, .66), (.345, .78), (.27, .90), (.18, .94)], 18, 1, .92), None, STEEL, "armor")
b.add(ball(.18, .18, .13, 12, 7), T(.34, 0, .82) @ R('Y', 24), WHITE, "team_char", mirror=True)
b.add(tube([(.36, 0, .78), (.43, .12, .62), (.36, .30, .56)], [.10, .095, .09], 9), S(-1, 1, 1), SKIN, "cloth")
b.add(lathe([(.33, 0), (.33, .04), (.24, .09), (.1, .12), (0, .13)], 18), T(-.36, .36, .58) @ R('Z', 28) @ R('X', -84), WHITE, "team_char")
b.add(tube([(math.cos(a / 18 * math.tau) * .33, math.sin(a / 18 * math.tau) * .33, .03) for a in range(19)], [.03] * 19, 6, caps=False), T(-.36, .36, .58) @ R('Z', 28) @ R('X', -84), STEEL, "armor")
b.add(ball(.085, .05, .085, 10, 7), T(-.36, .36, .58) @ R('Z', 28) @ T(0, .13, 0), GOLD, "armor")
small_head(b, 1.10, .08, 1.0, SKIN, SKIN_D)
b.add(lathe([(.325, 0), (.32, .10), (.25, .24), (.12, .33), (0, .36)], 16, 1, .97), T(0, .06, 1.17) @ R('X', -6), grad(CLOTH_D, WHITE, 1.15, 1.35), "team_char")
b.add(lathe([(.345, 0), (.35, .05), (.33, .07)], 16, 1, .97), T(0, .06, 1.15) @ R('X', -6), GOLD, "armor")
b.add(tube([(0, .39, 1.2), (0, .34, 1.4), (0, .12, 1.54), (0, -.12, 1.5), (0, -.26, 1.3)], [.03] * 5, 6), None, GOLD, "armor")
for i in range(6):
    b.add(plate([(-.10, 0), (.10, 0), (.06, .21), (-.05, .24)], .055, .012), T(0, .20 - i * .075, 1.42 + .07 * math.sin(i * .62 + .5)) @ R('X', 28 - i * 22) @ R('Z', 90), grad(CLOTH_D, WHITE, 1.4, 1.6), "team_char")
b.shade(ao=.6, dist=.35).object()

b = Builder("melee_arm")  # origin at the right shoulder
b.add(tube([(0, 0, 0), (.09, .06, -.16), (.05, .24, -.23)], [.10, .095, .09], 9), None, SKIN, "cloth")
b.add(tube([(.05, .24, -.60), (.05, .24, .42)], [.032, .032], 8), None, WOOD, "cloth")
b.add(box(.24, .46, .25, bevel=.045, seg=2), T(.05, .24, .32), STEEL, "armor")
b.add(box(.27, .10, .28, bevel=.03), T(.05, .24, .305), GOLD, "armor")
b.add(lathe([(.07, 0), (.05, .1), (0, .2)], 7), T(.05, .47, .445) @ R('X', -90), STEEL, "armor")
b.shade(ao=.5, dist=.3).object()

b = Builder("unit_leg")  # origin at the hip
b.add(lathe([(.10, .08), (.135, 0), (.13, -.14), (.145, -.29), (.15, -.32), (0, -.32)], 12), None, grad(SKIN_D, SKIN, -.3, .05), "cloth")
for k in (-1, 0, 1):
    b.add(ball(.04, .03, .035, 8, 5), R('Z', k * 34) @ T(0, .135, -.285), IVORY, "cloth")
b.shade(ao=.5, dist=.25).object()

# --- Caster: hooded elephant mage with a crystal staff ---
b = Builder("caster_body")
def robe(u, v):
    a = math.tau * u
    r = (.40 - .19 * v ** .8) * (1 + .06 * math.cos(a * 8) * (1 - v))
    return Vector((math.cos(a) * r, math.sin(a) * r * .92, .05 + v * .80))
b.add(sheet(robe, 40, 7, .03), None, grad(CLOTH_D, WHITE, .05, .7), "team_char")
b.add(tube([(math.cos(a / 20 * math.tau) * .40, math.sin(a / 20 * math.tau) * .37, .07) for a in range(21)], [.025] * 21, 6, caps=False), None, GOLD, "armor")
b.add(sheet(lambda u, v: Vector((math.cos(math.radians(-60 + 300 * u) + 1.047 + 1.571) * (.20 + .20 * v), math.sin(math.radians(-60 + 300 * u) + 1.047 + 1.571) * (.18 + .18 * v), .96 - .26 * v)), 20, 4, .03), None, CLOTH_D, "team_char")
b.add(tube([(.26, 0, .80), (.36, .10, .66), (.22, .30, .62)], [.09, .10, .075], 9), S(-1, 1, 1), WHITE, "team_char")
b.add(ball(.08, .08, .08, 10, 7), T(-.18, .34, .62), SKIN, "cloth")
small_head(b, 1.06, .07, .93, SKIN, SKIN_D)
b.add(lathe([(.315, 0), (.30, .12), (.22, .30), (.10, .47), (0, .60)], 14, 1, .98), T(0, .03, 1.14) @ R('X', 10), grad(CLOTH_D, WHITE, 1.15, 1.45), "team_char")
b.add(lathe([(.34, 0), (.345, .045), (.32, .06)], 14, 1, .98), T(0, .03, 1.13) @ R('X', 10), GOLD, "armor")
b.add(ball(.05), T(0, .345, 1.24), WHITE, "team_glow")
b.shade(ao=.6, dist=.35).object()

b = Builder("caster_arm")
b.add(tube([(0, 0, 0), (.10, .08, -.13), (.06, .26, -.16)], [.09, .10, .08], 9), None, WHITE, "team_char")
b.add(ball(.08, .08, .08, 10, 7), T(.06, .29, -.16), SKIN, "cloth")
b.add(tube([(.06, .30, -.72), (.06, .30, .1), (.06, .30, .52)], [.03, .034, .03], 8), None, WOOD, "cloth")
tusk(b, smooth_path([(.02, 0, 0), (.15, 0, .07), (.17, 0, .22), (.09, 0, .34)], 7), .038, T(.06, .30, .50), 6, mat="cloth")
b.add(lathe([(0, -.15), (.085, 0), (0, .19)], 6), T(.06, .30, .74), WHITE, "team_glow", angle=15)
b.shade(ao=.5, dist=.3).object()

# --- War elephant: leads the wave on four legs, soaks up the tower and rams it ---
b = Builder("siege_body")
b.add(ball(.60, .90, .56, 24, 15), T(0, 0, 1.14), grad(SKIN_D, SKIN, .65, 1.2), "cloth")
b.add(ball(.50, .42, .52, 18, 11), T(0, .56, 1.18), SKIN, "cloth")
b.add(ball(.53, .42, .50, 18, 11), T(0, -.54, 1.12), SKIN, "cloth")
b.add(tube([(0, -.93, 1.30), (0, -1.06, 1.12), (0, -1.08, .82)], [.05, .035, .025], 7), None, SKIN_D, "cloth")
b.add(ball(.05, .05, .11, 8, 6), T(0, -1.08, .76), hexc("#2b2d3a"), "cloth")
def rug(u, v):
    a, y = math.radians(-118 + 236 * u), -.72 + 1.22 * v
    w = .80 + .20 * math.sqrt(max(0.0, 1 - (y / .95) ** 2))
    out = 1 + .035 * math.cos(u * math.tau * 9) * abs(2 * u - 1) ** 2
    return Vector((math.sin(a) * .665 * w * out, y, 1.14 + math.cos(a) * .63 * w))
b.add(sheet(rug, 44, 12, .035), None, grad(CLOTH_D, WHITE, .8, 1.6), "team_char")
for v in (0, 1):
    b.add(tube([rug(i / 32, v) for i in range(33)], [.032] * 33, 6), None, GOLD, "armor")
for u in (0, 1):
    b.add(tube([rug(u, i / 10) for i in range(11)], [.032] * 11, 6), None, GOLD, "armor")
    for k in range(5):
        at = rug(u, .1 + k * .2)
        b.add(lathe([(.045, 0), (.05, -.06), (0, -.15)], 7), T(at.x, at.y, at.z), GOLD, "armor")
b.add(lathe([(.30, 0), (.30, .05), (.22, .09), (.09, .12), (0, .13)], 20), T(0, .93, 1.06) @ R('X', -84), STEEL, "armor")
b.add(ball(.09, .06, .09, 10, 7), T(0, 1.05, 1.07), WHITE, "team_glow")
b.add(box(.74, .80, .10, bevel=.03), T(0, -.08, 1.76), LEATHER, "cloth")
for x, y, w, d in ((.35, -.08, .07, .80), (-.35, -.08, .07, .80), (0, .30, .74, .07), (0, -.46, .74, .07)):
    b.add(box(w, d, .30, bevel=.02), T(x, y, 1.95), WOOD, "cloth")
    b.add(box(w + .04, d + .04, .05, bevel=.015), T(x, y, 2.11), GOLD, "armor")
for x in (-.35, .35):
    for y in (-.46, .30):
        b.add(box(.13, .13, .50, bevel=.03), T(x, y, 2.0), WOOD, "cloth")
        b.add(lathe([(.085, 0), (.05, .07), (0, .18)], 8), T(x, y, 2.25), STEEL, "armor")
for f in (1, -1):
    b.add(lathe([(.17, 0), (.17, .025), (.12, .05), (0, .07)], 16), T(f * .385, -.08, 1.96) @ R('Y', f * 90), WHITE, "team_char")
    b.add(ball(.045, .045, .045, 8, 6), T(f * .46, -.08, 1.96), GOLD, "armor")
b.add(tube([(0, -.42, 1.8), (0, -.46, 3.0)], [.028, .024], 7), None, WOOD, "cloth")
b.add(lathe([(0, -.08), (.05, 0), (0, .14)], 6), T(0, -.46, 3.05), GOLD, "armor", angle=15)
b.add(plate([(.02, .28), (.62, .20), (.46, .02), (.60, -.18), (.02, -.26)], .02, .006), T(0, -.45, 2.70) @ R('Z', -90), grad(CLOTH_D, WHITE, 2.4, 3.0), "team_char")
b.shade(ao=.6, dist=.45).object()

b = Builder("siege_leg")  # origin at the hip
b.add(lathe([(.17, .18), (.235, 0), (.205, -.30), (.215, -.60), (.245, -.74), (.245, -.80), (0, -.80)], 16), None, grad(SKIN_D, SKIN, -.8, .0), "cloth")
b.add(lathe([(.21, -.30), (.24, -.33), (.24, -.44), (.215, -.47)], 16), None, GOLD, "armor")
for k in (-1, 0, 1):
    b.add(ball(.07, .045, .06, 9, 6), R('Z', k * 34) @ T(0, .215, -.735), IVORY, "cloth")
b.shade(ao=.5, dist=.35).object()

b = Builder("siege_head")  # origin at the neck
b.add(ball(.42, .42, .46, 22, 14), T(0, .24, .08), SKIN, "cloth")
b.add(ball(.31, .29, .25, 16, 10), T(0, .20, .40), SKIN, "cloth")
b.add(ball(.19, .16, .16, 12, 8), T(.19, .50, -.12), SKIN, "cloth", mirror=True)
trunk(b, [(0, .54, .04), (0, .78, -.14), (0, .84, -.50), (0, .92, -.78), (0, 1.14, -.76)], .175, .085, SKIN, None, 12, "cloth", n=18)
horns = smooth_path([(.21, .50, -.18), (.32, .82, -.38), (.36, 1.18, -.30), (.29, 1.46, .02)], 12)
tusk(b, horns, .088, None, 10, mat="cloth")
for k in (2, 5):
    b.add(tube([horns[k], horns[k] + (horns[k + 1] - horns[k]) * .75], [.092 - k * .004] * 2, 10), None, GOLD, "armor", mirror=True)
b.add(ball(.07, .045, .075, 12, 8), T(.215, .575, .12) @ R('Z', -22), hexc("#15161f"), "cloth", mirror=True)
b.add(ball(.024, .018, .026, 7, 5), T(.225, .618, .15), WHITE, "cloth", mirror=True)
b.add(ball(.13, .05, .04, 10, 6), T(.21, .575, .215) @ R('Y', 20) @ R('Z', -22), SKIN_D, "cloth", mirror=True)
for f in (1, -1):
    b.add(ear(Matrix(), .66, 0, .08), S(f, 1, 1) @ T(.32, .06, .14) @ S(1, -1, 1) @ R('Z', 18),
          lambda p, n: mix(PINK, SKIN_D, .25) if n.y > .25 else SKIN_D, "cloth")
b.add(lathe([(.445, 0), (.43, .12), (.34, .28), (.16, .40), (0, .43)], 20, 1, .97), T(0, .20, .27) @ R('X', -12), grad(CLOTH_D, WHITE, .3, .6), "team_char")
b.add(lathe([(.465, 0), (.475, .05), (.45, .075)], 20, 1, .97), T(0, .20, .25) @ R('X', -12), GOLD, "armor")
b.add(plate([(-.17, .20), (.17, .20), (.14, -.10), (0, -.34), (-.14, -.10)], .06, .02), T(0, .655, .20) @ R('X', -10), STEEL, "armor")
b.add(lathe([(0, -.13), (.075, 0), (0, .13)], 6), T(0, .70, .20), WHITE, "team_glow", angle=15)
b.add(lathe([(.07, 0), (.045, .14), (0, .34)], 8), T(0, .22, .66) @ R('X', -14), GOLD, "armor")
b.shade(ao=.55, dist=.4).object()

# --- Baby mammoth: the bridge's fluffy companion ---
FUR, FUR_D, FUR_L = hexc("#a8744c"), hexc("#6b4430"), hexc("#d9b48a")
rng = random.Random(5)
def tufts(b, c, r, n, lo, hi, l0, l1, col, tilt=0):
    """Overlapping locks of fur that follow an ellipsoid."""
    for k in range(n):
        a, h = math.tau * k * .618, lo + (hi - lo) * (k + .5) / n
        w = math.sqrt(max(0.0, 1 - h * h))
        l = rng.uniform(l0, l1)
        b.add(lathe([(.055, 0), (.045, -l * .5), (0, -l)], 5, 1, .6), T(c[0] + math.cos(a) * w * r[0], c[1] + math.sin(a) * w * r[1], c[2] + h * r[2]) @ R('Z', math.degrees(a) + 90) @ R('X', tilt + 38 * h + rng.uniform(-10, 10)), mix(col, FUR_D, rng.random() * .45), "cloth", angle=60)
b = Builder("pilon_body")
b.add(ball(.36, .44, .34, 18, 12), T(0, -.08, .46), grad(FUR_L, FUR, .2, .5), "cloth")
tufts(b, (0, -.08, .46), (.35, .43, .33), 120, -.55, .95, .13, .20, FUR)
b.add(tube([(0, -.48, .52), (0, -.60, .44), (0, -.62, .32)], [.035, .028, .02], 6), None, FUR_D, "cloth")
b.add(ball(.05, .05, .07, 8, 6), T(0, -.62, .28), FUR_D, "cloth")
b.shade(ao=.5, dist=.3).object()
b = Builder("pilon_leg")
b.add(lathe([(.10, .1), (.125, 0), (.12, -.14), (.135, -.25), (.13, -.28), (0, -.28)], 11), None, FUR, "cloth")
for k in (-1, 0, 1):
    b.add(ball(.036, .026, .032, 8, 5), R('Z', k * 34) @ T(0, .12, -.245), IVORY, "cloth")
b.shade(ao=.45, dist=.25).object()
b = Builder("pilon_head")  # origin at the neck
b.add(ball(.31, .29, .31, 18, 12), T(0, .14, .08), FUR, "cloth")
b.add(ball(.12, .09, .09, 10, 7), T(.14, .35, -.02), FUR_L, "cloth", mirror=True)
trunk(b, [(0, .36, .06), (0, .54, -.04), (0, .60, -.20), (0, .70, -.28), (0, .82, -.20)], .10, .055, FUR_L, None, 9, "cloth", n=11)
tusk(b, smooth_path([(.12, .36, -.06), (.17, .48, -.12), (.18, .58, -.06)], 6), .035, None, 7, mat="cloth")
b.add(ball(.062, .04, .075, 12, 8), T(.145, .385, .12) @ R('Z', -20), hexc("#17120f"), "cloth", mirror=True)
b.add(ball(.022, .015, .025, 6, 5), T(.158, .422, .15), WHITE, "cloth", mirror=True)
b.add(ball(.045, .02, .03, 8, 5), T(.21, .355, .02) @ R('Z', -35), PINK, "cloth", mirror=True)
for k in range(17):
    a = k * 2.4
    b.add(lathe([(.05, 0), (.045, .1), (0, .24)], 5), T(math.cos(a) * .012 * k, .10 + math.sin(a) * .010 * k, .34) @ R('Z', math.degrees(a)) @ R('Y', 12 + k * 3), mix(FUR_D, FUR, rng.random() * .6), "cloth", angle=60)
b.shade(ao=.5, dist=.3).object()
b = Builder("pilon_ear")  # origin at the hinge, spreads towards +X
b.add(ear(Matrix(), .36, 0, .10), S(1, -1, 1), lambda p, n: mix(PINK, FUR, .2) if n.y > .25 else FUR, "cloth")
b.shade(ao=.35, dist=.2).object()
export("units.glb")
