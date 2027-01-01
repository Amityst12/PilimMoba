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


# --- Round shapes: no corners in an outline, whatever the distance ---

def turn(profile, segs=32, steps=14, sx=1.0, sy=1.0):
    """A lathe whose profile is a smooth curve through the given points."""
    line = smooth_path([(r, 0, z) for r, z in profile], steps)
    return lathe([(0 if k in (0, steps) and q.x < 1e-4 else max(q.x, .004), q.z) for k, q in enumerate(line)], segs, sx, sy)


def soft(points, radii, segs=14, n=14, folds=0, depth=.05):
    """A sleeve, trunk or horn: a smooth bend with round ends. `folds` soft rings run around it."""
    path = smooth_path(points, n)
    m, r = len(radii) - 1, []
    for i in range(n + 1):
        t = i / n * m
        k = min(int(t), m - 1)
        r.append((radii[k] + (radii[k + 1] - radii[k]) * smooth(0, 1, t - k)) * (1 + depth * math.cos(math.tau * folds * i / n) * min(1, 4 * i / n)))
    d0, d1 = (path[0] - path[1]).normalized(), (path[-1] - path[-2]).normalized()
    bow = [math.radians(a) for a in (78, 52, 26)]
    return tube([path[0] + d0 * r[0] * math.sin(a) for a in bow] + path + [path[-1] + d1 * r[-1] * math.sin(a) for a in reversed(bow)],
                [r[0] * math.cos(a) for a in bow] + r + [r[-1] * math.cos(a) for a in reversed(bow)], segs, caps=False)


def band(rx, ry, r, high=1.0, segs=40, sides=8):
    """A ring that lies flat. `high` stretches its section upwards."""
    bm = tube([(math.cos(a / segs * math.tau) * rx, math.sin(a / segs * math.tau) * ry, 0) for a in range(segs + 1)], [r] * (segs + 1), sides, caps=False)
    for v in bm.verts:
        v.co.z *= high
    return bm


def soft_ear(s, droop, thick):
    """The ear of elephants.py with a round rim: thick at the head, thin and soft outside."""
    def at(u, v):
        a = math.radians(112 - 200 * v)
        r = s * (.98 + .16 * math.sin(v * math.pi) - .30 * smooth(.55, 1.0, v)) * (1 + .018 * math.sin(v * 22))
        return Vector((math.cos(a) * r * u + .1 * s * u, .26 * s * u * u + .035 * s * u * math.sin(u * 3 + v * 7) - droop * u, math.sin(a) * r * .95 * u))
    nu, nv, bm = 9, 30, bmesh.new()
    rows = []
    for side in (1, -1):
        rows.append([[bm.verts.new(at(u, v) + Vector((0, side * thick * s * .5 * math.sqrt(max(0.0, 1 - u ** 5)), 0))) for u in [math.sin(i / nu * math.pi / 2) * .999 + .001 for i in range(nu + 1)]]
                     for v in [j / nv for j in range(nv + 1)]])
    for side, g in enumerate(rows):
        for j in range(nv):
            for i in range(nu):
                f = (g[j][i], g[j][i + 1], g[j + 1][i + 1], g[j + 1][i])
                bm.faces.new(f if side else f[::-1])
    for e in (0, nv):
        for i in range(nu):
            bm.faces.new((rows[0][e][i], rows[0][e][i + 1], rows[1][e][i + 1], rows[1][e][i]))
    bmesh.ops.remove_doubles(bm, verts=bm.verts[:], dist=s * .004)
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces[:])
    return bm


def horn(b, pts, r, M=None, segs=12, n=16, mirror=True):
    """Ivory that thins to a round tip and is darker at the root."""
    a, z = Vector(pts[0]), Vector(pts[-1])
    far = (z - a).length * .5
    back = M.inverted() if M else Matrix()
    b.add(soft(pts, [r, r * .9, r * .62, r * .16], segs, n), M, lambda p, q: mix(IVORY_D, IVORY, ((back @ p) - a).length / far), "cloth", mirror=mirror)


def small_head(b, z, y, s, skin, skin_d, ears=True, ear_size=.42):
    M = T(0, y, z) @ S(s)
    b.add(ball(.30, .29, .30, 26, 17), M, skin, "cloth")
    b.add(ball(.20, .2, .16, 18, 11), M @ T(0, .0, .2), skin, "cloth")
    b.add(ball(.13, .1, .1, 16, 11), M @ T(.13, .2, -.06), skin, "cloth", mirror=True)
    b.add(soft([(0, .2, .02), (0, .36, -.10), (0, .40, -.30), (0, .50, -.44), (0, .64, -.40)], [.118, .105, .082, .066, .06], 16, 36, 7, .035), M, skin, "cloth")
    horn(b, [(.13, .2, -.10), (.19, .38, -.17), (.21, .54, -.10), (.18, .60, .04)], .045, M)
    b.add(ball(.052, .035, .062, 10, 7), M @ T(.135, .255, .07) @ R('Z', -20), hexc("#15161f"), "cloth", mirror=True)
    b.add(ball(.018, .015, .02, 6, 5), M @ T(.142, .287, .095), WHITE, "cloth", mirror=True)
    if ears:
        for f in (1, -1):
            b.add(soft_ear(ear_size, 0, .12), M @ S(f, 1, 1) @ T(.22, -.02, .06) @ S(1, -1, 1) @ R('Z', 14),
                  lambda p, n: mix(PINK, skin_d, .25) if n.y > .25 else skin_d, "cloth")


# --- Melee: armoured guard with a war hammer and a round shield ---
b = Builder("melee_body")
b.add(ball(.35, .31, .36, 28, 18), T(0, 0, .60), SKIN, "cloth")
def skirt(u, v):
    a = math.tau * u
    r = (.425 - .09 * v ** 1.3) * (1 + .030 * math.cos(a * 9) * (1 - v) ** 1.2)
    return Vector((math.cos(a) * r, math.sin(a) * r * .9, .255 + v * .30))
b.add(sheet(skirt, 72, 6, .03), None, grad(CLOTH_D, WHITE, .25, .6), "team_char")
b.add(turn([(.345, .50), (.365, .62), (.345, .72), (.29, .82)], 32, 8, 1, .9), None, grad(CLOTH_D, WHITE, .25, .6), "team_char")
b.add(band(.385, .347, .036, 1.35), T(0, 0, .525), LEATHER, "cloth")
b.add(ball(.07, .03, .07, 16, 10), T(0, .375, .525), GOLD, "armor")
b.add(turn([(.372, .655), (.36, .74), (.31, .85), (.18, .94)], 32, 10, 1, .92), None, STEEL, "armor")
b.add(band(.372, .342, .016), T(0, 0, .655), STEEL, "armor")
b.add(ball(.18, .18, .13, 20, 12), T(.34, 0, .82) @ R('Y', 24), WHITE, "team_char", mirror=True)
b.add(soft([(.36, 0, .78), (.43, .12, .62), (.36, .30, .56)], [.10, .095, .09]), S(-1, 1, 1), SKIN, "cloth")
SHIELD = T(-.36, .36, .58) @ R('Z', 28)
b.add(turn([(.33, 0), (.31, .045), (.21, .095), (.1, .12), (0, .13)], 40, 10), SHIELD @ R('X', -84), WHITE, "team_char")
b.add(band(.33, .33, .03), SHIELD @ R('X', -84) @ T(0, 0, .03), STEEL, "armor")
b.add(ball(.085, .05, .085, 18, 12), SHIELD @ T(0, .13, 0), GOLD, "armor")
small_head(b, 1.10, .08, 1.0, SKIN, SKIN_D)
HELMET = T(0, .06, 1.255) @ R('X', 1)      # The brim stays above the eyes.
b.add(turn([(.325, 0), (.32, .10), (.25, .24), (.12, .33), (0, .355)], 32, 14, 1, .97), HELMET, grad(CLOTH_D, WHITE, 1.15, 1.35), "team_char")
b.add(band(.338, .328, .026, 1.5), HELMET @ T(0, 0, .01), GOLD, "armor")
b.add(soft([(0, .39, 1.2), (0, .34, 1.4), (0, .12, 1.54), (0, -.12, 1.5), (0, -.26, 1.3)], [.03] * 5, 10, 22), HELMET @ R('X', 6) @ T(0, -.06, -1.17), GOLD, "armor")
def comb(a, r):      # A fin from the brow to the neck, highest in front of the middle.
    return (-math.cos(a) * (.30 + r), .02 + math.sin(a) * (.33 + r))
arc = [math.radians(38 + 124 * i / 22) for i in range(23)]
b.add(plate([comb(a, -.02) for a in arc] + [comb(a, .05 + .15 * math.sin((a - arc[0]) / (arc[-1] - arc[0]) * math.pi) ** .7) for a in reversed(arc)], .06, .016, 2),
      HELMET @ T(0, 0, 0) @ R('Z', -90), grad(CLOTH_D, WHITE, 1.4, 1.6), "team_char")
b.shade(ao=.6, dist=.35).object()

b = Builder("melee_arm")  # origin at the right shoulder
b.add(soft([(0, 0, 0), (.09, .06, -.16), (.05, .24, -.23)], [.10, .095, .09]), None, SKIN, "cloth")
b.add(tube([(.05, .24, -.60), (.05, .24, .42)], [.032, .032], 12), None, WOOD, "cloth")
b.add(box(.24, .46, .25, bevel=.045, seg=3), T(.05, .24, .32), STEEL, "armor")
b.add(box(.27, .10, .28, bevel=.03, seg=2), T(.05, .24, .305), GOLD, "armor")
b.add(lathe([(.075, 0), (.052, .1), (0, .2)], 14), T(.05, .47, .445) @ R('X', -90), STEEL, "armor")
b.shade(ao=.5, dist=.3).object()

b = Builder("unit_leg")  # origin at the hip
b.add(lathe([(max(q.x, .004), q.z) for q in smooth_path([(.10, 0, .08), (.132, 0, 0), (.13, 0, -.14), (.147, 0, -.27), (.138, 0, -.32)], 12)], 22), None, grad(SKIN_D, SKIN, -.3, .05), "cloth")
for k in (-1, 0, 1):
    b.add(ball(.04, .03, .035, 12, 8), R('Z', k * 34) @ T(0, .135, -.285), IVORY, "cloth")
b.shade(ao=.5, dist=.25).object()

# --- Caster: hooded elephant mage with a crystal staff ---
b = Builder("caster_body")
def robe(u, v):
    a = math.tau * u
    r = (.40 - .19 * v ** .8) * (1 + .05 * math.cos(a * 8) * (1 - v) ** 1.3)
    return Vector((math.cos(a) * r, math.sin(a) * r * .92, .05 + v * .80))
b.add(sheet(robe, 80, 12, .03), None, grad(CLOTH_D, WHITE, .05, .7), "team_char")
b.add(tube([robe(i / 80, .02) for i in range(81)], [.025] * 81, 8, caps=False), None, GOLD, "armor")
b.add(sheet(lambda u, v: Vector((math.cos(math.radians(-60 + 300 * u) + 1.047 + 1.571) * (.20 + .20 * v), math.sin(math.radians(-60 + 300 * u) + 1.047 + 1.571) * (.18 + .18 * v), .96 - .26 * v)), 44, 6, .03), None, CLOTH_D, "team_char")
b.add(soft([(.26, 0, .80), (.36, .10, .66), (.22, .30, .62)], [.09, .10, .082]), S(-1, 1, 1), WHITE, "team_char")
b.add(ball(.08, .08, .08, 16, 11), T(-.18, .34, .62), SKIN, "cloth")
small_head(b, 1.06, .07, .93, SKIN, SKIN_D)
b.add(turn([(.315, 0), (.30, .12), (.22, .30), (.10, .47), (0, .60)], 32, 16, 1, .98), T(0, .03, 1.14) @ R('X', 10), grad(CLOTH_D, WHITE, 1.15, 1.45), "team_char")
b.add(band(.330, .323, .024, 1.4), T(0, .03, 1.16) @ R('X', 10), GOLD, "armor")
b.add(ball(.05), T(0, .345, 1.24), WHITE, "team_glow")
b.shade(ao=.6, dist=.35).object()

b = Builder("caster_arm")
b.add(soft([(0, 0, 0), (.10, .08, -.13), (.06, .26, -.16)], [.09, .10, .088]), None, WHITE, "team_char")
b.add(ball(.08, .08, .08, 16, 11), T(.06, .29, -.16), SKIN, "cloth")
b.add(soft([(.06, .30, -.72), (.06, .30, .1), (.06, .30, .52)], [.03, .034, .03], 12, 10), None, WOOD, "cloth")
for f in (1, -1):
    horn(b, [(.02, 0, 0), (.15, 0, .07), (.17, 0, .22), (.09, 0, .34)], .038, T(.06, .30, .50) @ S(f, 1, 1), 10, 14, False)
b.add(lathe([(0, -.15), (.085, 0), (0, .19)], 6), T(.06, .30, .74), WHITE, "team_glow", angle=15)
b.shade(ao=.5, dist=.3).object()

# --- War elephant: leads the wave on four legs, soaks up the tower and rams it ---
b = Builder("siege_body")
b.add(ball(.60, .90, .56, 38, 24), T(0, 0, 1.14), grad(SKIN_D, SKIN, .65, 1.2), "cloth")
b.add(ball(.50, .42, .52, 28, 18), T(0, .56, 1.18), SKIN, "cloth")
b.add(ball(.53, .42, .50, 28, 18), T(0, -.54, 1.12), SKIN, "cloth")
b.add(soft([(0, -.93, 1.30), (0, -1.06, 1.12), (0, -1.08, .82)], [.05, .035, .025], 10, 12), None, SKIN_D, "cloth")
b.add(ball(.05, .05, .11, 8, 6), T(0, -1.08, .76), hexc("#2b2d3a"), "cloth")
def rug(u, v):
    a, y = math.radians(-118 + 236 * u), -.72 + 1.22 * v
    w = .80 + .20 * math.sqrt(max(0.0, 1 - (y / .95) ** 2))
    out = 1 + .035 * math.cos(u * math.tau * 9) * abs(2 * u - 1) ** 2
    return Vector((math.sin(a) * .665 * w * out, y, 1.14 + math.cos(a) * .63 * w))
b.add(sheet(rug, 90, 16, .035), None, grad(CLOTH_D, WHITE, .8, 1.6), "team_char")
for v in (0, 1):
    b.add(tube([rug(i / 64, v) for i in range(65)], [.032] * 65, 8), None, GOLD, "armor")
for u in (0, 1):
    b.add(tube([rug(u, i / 16) for i in range(17)], [.032] * 17, 8), None, GOLD, "armor")
    for k in range(5):
        at = rug(u, .1 + k * .2)
        b.add(turn([(.040, .01), (.052, -.06), (.02, -.13), (0, -.15)], 12, 8), T(at.x, at.y, at.z), GOLD, "armor")
b.add(turn([(.30, 0), (.295, .05), (.22, .09), (.09, .12), (0, .13)], 32, 10), T(0, .93, 1.06) @ R('X', -84), STEEL, "armor")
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
    b.add(turn([(.17, 0), (.165, .025), (.12, .05), (0, .07)], 26, 8), T(f * .385, -.08, 1.96) @ R('Y', f * 90), WHITE, "team_char")
    b.add(ball(.045, .045, .045, 8, 6), T(f * .46, -.08, 1.96), GOLD, "armor")
b.add(tube([(0, -.42, 1.8), (0, -.46, 3.0)], [.028, .024], 7), None, WOOD, "cloth")
b.add(lathe([(0, -.08), (.05, 0), (0, .14)], 6), T(0, -.46, 3.05), GOLD, "armor", angle=15)
b.add(sheet(lambda u, v: Vector((.02 + u * (.60 - .16 * (1 - abs(2 * v - 1))), .05 * u * math.sin(u * 6.5 + v), (.28 - .54 * v) * (1 - .22 * u))), 18, 10, .014), T(0, -.45, 2.70) @ R('Z', -90), grad(CLOTH_D, WHITE, 2.4, 3.0), "team_char")
b.shade(ao=.6, dist=.45).object()

b = Builder("siege_leg")  # origin at the hip
b.add(lathe([(max(q.x, .004), q.z) for q in smooth_path([(.17, 0, .18), (.232, 0, 0), (.205, 0, -.30), (.215, 0, -.60), (.245, 0, -.73), (.230, 0, -.80)], 16)], 28), None, grad(SKIN_D, SKIN, -.8, .0), "cloth")
b.add(band(.212, .212, .034, 2.2, 32), T(0, 0, -.385), GOLD, "armor")
for k in (-1, 0, 1):
    b.add(ball(.07, .045, .06, 14, 9), R('Z', k * 34) @ T(0, .215, -.735), IVORY, "cloth")
b.shade(ao=.5, dist=.35).object()

b = Builder("siege_head")  # origin at the neck
b.add(ball(.42, .42, .46, 34, 22), T(0, .24, .08), SKIN, "cloth")
b.add(ball(.31, .29, .25, 24, 15), T(0, .20, .40), SKIN, "cloth")
b.add(ball(.19, .16, .16, 20, 13), T(.19, .50, -.12), SKIN, "cloth", mirror=True)
b.add(soft([(0, .54, .04), (0, .78, -.14), (0, .84, -.50), (0, .92, -.78), (0, 1.14, -.76)], [.18, .155, .125, .098, .088], 20, 56, 11, .035), None, SKIN, "cloth")
horns = smooth_path([(.21, .50, -.18), (.32, .82, -.38), (.36, 1.18, -.30), (.29, 1.46, .02)], 12)
horn(b, [(.21, .50, -.18), (.32, .82, -.38), (.36, 1.18, -.30), (.29, 1.46, .02)], .088, None, 16, 24)
for k in (2, 5):
    b.add(tube([horns[k], horns[k] + (horns[k + 1] - horns[k]) * .75], [.106 - k * .0035] * 2, 16), None, GOLD, "armor", mirror=True)
b.add(ball(.07, .045, .075, 12, 8), T(.215, .575, .12) @ R('Z', -22), hexc("#15161f"), "cloth", mirror=True)
b.add(ball(.024, .018, .026, 7, 5), T(.225, .618, .15), WHITE, "cloth", mirror=True)
b.add(ball(.13, .05, .04, 10, 6), T(.21, .575, .215) @ R('Y', 20) @ R('Z', -22), SKIN_D, "cloth", mirror=True)
for f in (1, -1):
    b.add(soft_ear(.66, 0, .11), S(f, 1, 1) @ T(.32, .06, .14) @ S(1, -1, 1) @ R('Z', 18),
          lambda p, n: mix(PINK, SKIN_D, .25) if n.y > .25 else SKIN_D, "cloth")
b.add(turn([(.445, 0), (.43, .12), (.34, .28), (.16, .40), (0, .43)], 40, 16, 1, .97), T(0, .20, .27) @ R('X', -12), grad(CLOTH_D, WHITE, .3, .6), "team_char")
b.add(band(.458, .444, .030, 1.5, 48), T(0, .20, .285) @ R('X', -12), GOLD, "armor")
b.add(plate([(-.17, .20), (.17, .20), (.14, -.10), (0, -.34), (-.14, -.10)], .06, .02), T(0, .655, .20) @ R('X', -10), STEEL, "armor")
b.add(lathe([(0, -.13), (.075, 0), (0, .13)], 6), T(0, .70, .20), WHITE, "team_glow", angle=15)
b.add(turn([(.075, -.02), (.045, .14), (0, .34)], 16, 8), T(0, .22, .66) @ R('X', -14), GOLD, "armor")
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
        b.add(turn([(.03, .03), (.062, -l * .25), (.046, -l * .65), (0, -l)], 8, 6, 1, .55), T(c[0] + math.cos(a) * w * r[0], c[1] + math.sin(a) * w * r[1], c[2] + h * r[2]) @ R('Z', math.degrees(a) + 90) @ R('X', tilt + (38 * h if h < 0 else -math.degrees(math.asin(h))) - 5 + rng.uniform(-5, 5)), mix(col, FUR_D, rng.random() * .35), "cloth", angle=100)
b = Builder("pilon_body")
b.add(ball(.36, .44, .34, 28, 18), T(0, -.08, .46), grad(FUR_L, FUR, .2, .5), "cloth")
tufts(b, (0, -.08, .46), (.345, .425, .33), 120, -.55, .93, .15, .22, FUR)
b.add(soft([(0, -.48, .52), (0, -.60, .44), (0, -.62, .32)], [.035, .028, .02], 10, 10), None, FUR_D, "cloth")
b.add(ball(.05, .05, .07, 8, 6), T(0, -.62, .28), FUR_D, "cloth")
b.shade(ao=.5, dist=.3).object()
b = Builder("pilon_leg")
b.add(lathe([(max(q.x, .004), q.z) for q in smooth_path([(.10, 0, .1), (.123, 0, 0), (.12, 0, -.14), (.137, 0, -.24), (.126, 0, -.28)], 10)], 20), None, FUR, "cloth")
for k in (-1, 0, 1):
    b.add(ball(.036, .026, .032, 12, 8), R('Z', k * 34) @ T(0, .12, -.245), IVORY, "cloth")
b.shade(ao=.45, dist=.25).object()
b = Builder("pilon_head")  # origin at the neck
b.add(ball(.31, .29, .31, 28, 18), T(0, .14, .08), FUR, "cloth")
b.add(ball(.12, .09, .09, 16, 11), T(.14, .35, -.02), FUR_L, "cloth", mirror=True)
b.add(soft([(0, .36, .06), (0, .54, -.04), (0, .60, -.20), (0, .70, -.28), (0, .82, -.20)], [.103, .09, .072, .06, .055], 16, 36, 7, .035), None, FUR_L, "cloth")
horn(b, [(.12, .36, -.06), (.17, .48, -.12), (.18, .58, -.06)], .035, None, 10, 12)
b.add(ball(.062, .04, .075, 12, 8), T(.145, .385, .12) @ R('Z', -20), hexc("#17120f"), "cloth", mirror=True)
b.add(ball(.022, .015, .025, 6, 5), T(.158, .422, .15), WHITE, "cloth", mirror=True)
b.add(ball(.045, .02, .03, 8, 5), T(.21, .355, .02) @ R('Z', -35), PINK, "cloth", mirror=True)
for k in range(17):
    a = k * 2.4
    b.add(turn([(.045, -.02), (.055, .07), (.035, .16), (0, .25)], 9, 7), T(math.cos(a) * .012 * k, .10 + math.sin(a) * .010 * k, .34) @ R('Z', math.degrees(a)) @ R('Y', 12 + k * 3), mix(FUR_D, FUR, rng.random() * .6), "cloth", angle=100)
b.shade(ao=.5, dist=.3).object()
b = Builder("pilon_ear")  # origin at the hinge, spreads towards +X
b.add(soft_ear(.36, 0, .13), S(1, -1, 1), lambda p, n: mix(PINK, FUR, .2) if n.y > .25 else FUR, "cloth")
b.shade(ao=.35, dist=.2).object()
export("units.glb")
