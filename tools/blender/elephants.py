"""Elephant and mammoth parts shared by the arena kit and the small units. Everything here faces -Y unless noted."""
from common import *

IVORY, IVORY_D = hexc("#efe6d0"), hexc("#a8906a")


def ear(M, s=1.0, droop=0.0, thick=0.07):
    """One big fan-shaped ear, hinged at the origin and spreading towards +X."""
    def fn(u, v):
        a = math.radians(108 - 190 * v)
        r = s * (0.98 + 0.16 * math.sin(v * math.pi) - 0.30 * max(0.0, v - 0.62)) * (1 + 0.05 * math.sin(v * 22))
        x, z = math.cos(a) * r * u, math.sin(a) * r * 0.95 * u
        return M @ Vector((x + 0.1 * s * u, 0.26 * s * u * u + 0.05 * s * math.sin(u * 3 + v * 7) - droop * u, z))
    return sheet(fn, 6, 12, thick * s)


def tusk(b, pts, r, M=None, segs=8, mirror=True, mat="stone", bone=None, bands=0):
    """Ivory tusk that thins towards the tip, with optional gold bands."""
    n = len(pts)
    radii = [r * (1 - (i / (n - 1)) ** 1.6 * 0.88) for i in range(n)]
    P = [Vector(p) for p in pts]
    L = (P[-1] - P[0]).length
    b.add(tube(pts, radii, segs), M, lambda p, nn: mix(IVORY_D, IVORY, ((M.inverted() @ p if M else p) - P[0]).length / (L * 0.5)), mat, bone, mirror=mirror)
    for k in range(bands):
        a, c = P[k], P[k + 1]
        d = (c - a).normalized()
        b.add(tube([a + d * r * 0.5, a + d * r * 1.1], [radii[k] * 1.22] * 2, segs), M, hexc("#c79a4b"), "metal", bone, mirror=mirror)


def smooth_path(pts, n=14):
    """Catmull-Rom resampling, so trunks and tusks bend smoothly."""
    P = [Vector(p) for p in pts]
    P = [P[0] * 2 - P[1]] + P + [P[-1] * 2 - P[-2]]
    out = []
    for i in range(n + 1):
        t = i / n * (len(P) - 3)
        k = min(int(t), len(P) - 4)
        f = t - k
        a, b, c, d = P[k:k + 4]
        out.append(0.5 * ((2 * b) + (c - a) * f + (2 * a - 5 * b + 4 * c - d) * f * f + (3 * b - a - 3 * c + d) * f ** 3))
    return out


def trunk(b, pts, r0, r1, col, M=None, segs=10, mat="stone", bone=None, n=16):
    """Wrinkled trunk."""
    path = smooth_path(pts, n)
    radii = [(r0 + (r1 - r0) * (i / n) ** 0.8) * (1.05 if i % 2 else 0.95) for i in range(n + 1)]
    b.add(tube(path, radii, segs), M, col, mat, bone)


def mask(b, M, s, stone, dark, gem="team_glow"):
    """Elephant head relief for walls and towers. The face looks along -Y, the trunk hangs down."""
    MS = M @ S(s)
    b.add(ball(.62, .5, .66, 14, 9), MS, stone)
    b.add(ball(.42, .36, .36, 12, 7), MS @ T(0, .02, .48), stone)
    for f in (1, -1):
        b.add(ear(Matrix(), .92), MS @ S(f, 1, 1) @ T(.42, .1, .18) @ R('Z', -12), dark)
        b.add(ball(.09, .07, .09, 8, 6), MS @ T(f * .33, -.4, .16), (1, 1, 1), gem)
        path = smooth_path([(f * .3, -.36, -.28), (f * .46, -.72, -.62), (f * .52, -1.12, -.5), (f * .44, -1.32, -.08)], 9)
        tusk(b, path, .13, MS, 7, mirror=False)
    trunk(b, [(0, -.38, .0), (0, -.66, -.5), (0, -.62, -1.15), (0, -.72, -1.65), (0, -1.0, -1.72)], .27, .12, stone, MS, 8, n=12)
    b.add(plate([(0, -.2), (.13, 0), (0, .24), (-.13, 0)], .1, .02), MS @ T(0, -.47, .42) @ R('X', 24), (1, 1, 1), gem)


def crest(b, M, s, col, mat="metal", eye=(.12, .10, .10)):
    """Flat heraldic elephant head for banners and shields, in the XZ plane facing -Y."""
    MS = M @ S(s)
    for f in (1, -1):
        b.add(plate([(.20, .52), (.52, .66), (.80, .46), (.84, .10), (.62, -.22), (.34, -.30), (.24, -.02)], .07, .02), MS @ S(f, 1, 1), col, mat)
        b.add(plate([(.17, -.24), (.30, -.24), (.44, -.52), (.60, -.60), (.66, -.44), (.70, -.70), (.46, -.80), (.27, -.62)], .10, .02), MS @ S(f, 1, 1), IVORY, "stone")
    b.add(plate([(-.24, .50), (0, .62), (.24, .50), (.27, .10), (.17, -.22), (.13, -.62), (.20, -.86), (.06, -.98), (-.10, -.88), (-.13, -.60), (-.17, -.22), (-.27, .10)], .14, .03), MS, col, mat)
