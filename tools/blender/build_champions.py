"""All seven champions: one parametric humanoid, individual outfits, shared animation set.
Run: blender --background --python tools/blender/build_champions.py [-- erez rogo ...]"""
import sys, os
sys.path.insert(0, os.path.dirname(__file__))
from common import *

STEEL, STEEL_D, GOLD, LEATHER = hexc("#b9c4d6"), hexc("#5c6880"), hexc("#f0b545"), hexc("#7a4a2c")
BLACK, WHITE = hexc("#1b1c24"), hexc("#f4f6fb")


class Hero:
    def __init__(self, name, scale=1.0, sw=.34, chest=.33, belly=.27, hip=.25, arm=.105, leg=.135, head=.31, hand=.12, **c):
        self.name, self.scale, self.sw, self.hr, self.hand, self.armr = name, scale, sw, head, hand, arm
        self.c = c
        e, w = (sw + .13, -.03, 1.13), (sw + .17, .10, .86)
        B = {"root": ((0, 0, 0), (0, 0, .15), None), "hips": ((0, 0, .84), (0, 0, .98), "root"), "spine": ((0, 0, .98), (0, 0, 1.2), "hips"),
             "chest": ((0, 0, 1.2), (0, 0, 1.52), "spine"), "head": ((0, 0, 1.54), (0, 0, 2.05), "chest"),
             "cape1": ((0, -.24, 1.45), (0, -.36, .95), "chest"), "cape2": ((0, -.36, .95), (0, -.46, .3), "cape1"),
             "orbit": ((0, 0, 1.0), (0, 0, 1.2), "root"), "pet_l": ((-.95, -.25, 0), (-.95, -.25, .2), "root"), "pet_r": ((.95, -.35, 0), (.95, -.35, .2), "root")}
        for s, k in (("l", -1), ("r", 1)):
            m = lambda p: (p[0] * k, p[1], p[2])
            B["arm_" + s] = (m((sw, 0, 1.42)), m(e), "chest")
            B["fore_" + s] = (m(e), m(w), "arm_" + s)
            B["hand_" + s] = (m(w), m((w[0], w[1] + .05, w[2] - .14)), "fore_" + s)
            B["thigh_" + s] = (m((hip * .62, 0, .84)), m((hip * .72, .03, .46)), "hips")
            B["shin_" + s] = (m((hip * .72, .03, .46)), m((hip * .76, 0, .06)), "thigh_" + s)
        self.B, self.wrist = B, w
        self.arm = make_armature("Rig", B)
        b = self.b = Builder("Body")
        torso = near(B, ["hips", "spine", "chest"], 5)
        skin, top, pants, boots = c["skin"], c["top"], c["pants"], c["boots"]
        gloves = c.get("gloves", skin)
        b.add(lathe([(hip * .55, .74), (hip, .82), (hip * 1.02, .93), (belly, 1.05), (chest * .96, 1.25), (chest, 1.38), (chest * .82, 1.49), (.13, 1.56), (.12, 1.62)], 20, 1, .74), None,
              lambda p, n: mix(pants, pants, 0) if p.z < .9 else mix(mix(top, BLACK, .25), top, (p.z - .9) / .5), "cloth", torso)
        b.add(tube([(sw - .03, 0, 1.42), (sw + .07, -.02, 1.27), e, (sw + .16, .04, .99), w], [arm * 1.25, arm * 1.12, arm, arm * .95, arm * .8], 12), None, c.get("sleeve", top), "cloth", near(B, ["arm_l", "fore_l"], 7) if False else self._sided("arm", "fore"), mirror=False)
        b.add(tube([(-sw + .03, 0, 1.42), (-sw - .07, -.02, 1.27), (-e[0], e[1], e[2]), (-sw - .16, .04, .99), (-w[0], w[1], w[2])], [arm * 1.25, arm * 1.12, arm, arm * .95, arm * .8], 12), None, c.get("sleeve", top), "cloth", self._sided("arm", "fore", "l"))
        for s, k in (("r", 1), ("l", -1)):
            b.add(ball(hand, hand * .95, hand * 1.15, 12, 8), T(w[0] * k, w[1] + .03, w[2] - .09), gloves, "cloth", "hand_" + s)
            b.add(ball(hand * .38, hand * .45, hand * .6, 8, 6), T((w[0] - hand * .85) * k, w[1] + .09, w[2] - .06), gloves, "cloth", "hand_" + s)
            b.add(tube([(hip * .6 * k, 0, .84), (hip * .7 * k, .03, .47), (hip * .75 * k, 0, .16)], [leg * 1.12, leg * .9, leg * .74], 12), None, pants, "cloth", self._sided("thigh", "shin", s))
            b.add(lathe([(leg * .98, .02), (leg * 1.02, .2), (leg * 1.12, .36), (leg * 1.2, .4), (leg * 1.0, .41)], 14), T(hip * .75 * k, 0, 0), boots, "cloth", "shin_" + s)
            b.add(ball(leg * .95, leg * 1.75, leg * .8, 14, 8), T(hip * .76 * k, .09, .085), boots, "cloth", "shin_" + s)
        self.face()

    def _sided(self, a, b, s="r"):
        return near(self.B, [a + "_" + s, b + "_" + s], 7)

    def face(self):
        b, r, c = self.b, self.hr, self.c
        z = 1.62 + r * .86
        self.hz = z
        skin = c["skin"]
        b.add(ball(r * .92, r * .92, r, 20, 14), T(0, 0, z), grad(mix(skin, hexc("#a0452f"), .22), skin, z - r, z), "cloth", "head")
        b.add(ball(r * .58, r * .5, r * .36, 14, 8), T(0, r * .2, z - r * .66), skin, "cloth", "head")
        b.add(tube([(-r * .3, r * .74, z - r * .42), (-r * .12, r * .82, z - r * .52), (r * .12, r * .82, z - r * .52), (r * .3, r * .74, z - r * .42)], [r * .02, r * .045, r * .045, r * .02], 7), None, hexc("#7a2a26"), "cloth", "head")
        b.add(ball(r * .13, r * .16, r * .15, 8, 6), T(0, r * .95, z - r * .18), mix(skin, hexc("#a0452f"), .2), "cloth", "head")
        for k in (-1, 1):
            b.add(ball(r * .19, r * .08, r * .23, 10, 8), T(r * .36 * k, r * .83, z + r * .06) @ R('Z', -20 * k), WHITE, "cloth", "head")
            b.add(ball(r * .115, r * .06, r * .16, 8, 6), T(r * .35 * k, r * .89, z + r * .05) @ R('Z', -20 * k), c.get("eyes", hexc("#2a1a12")), "cloth", "head")
            b.add(ball(r * .035, r * .03, r * .04, 6, 4), T(r * .39 * k, r * .955, z + r * .12), WHITE, "glow", "head")
            b.add(box(r * .46, r * .13, r * .11, .015), T(r * .37 * k, r * .84, z + r * .36) @ R('Y', -11 * k) @ R('Z', -18 * k), c["hair"], "cloth", "head")
            b.add(ball(r * .12, r * .2, r * .24, 8, 6), T(r * .93 * k, 0, z - r * .05), skin, "cloth", "head")

    def hair(self, spikes=(), cap=1.07, back=.0, front=.25):
        b, r, z, h = self.b, self.hr, self.hz, self.c["hair"]
        tmp = ball(r * cap, r * cap, r * cap, 20, 14)
        bmesh.ops.bisect_plane(tmp, geom=tmp.verts[:] + tmp.edges[:] + tmp.faces[:], plane_co=(0, r * .12, r * front), plane_no=(0, .78, -.62), clear_outer=True)
        b.add(tmp, T(0, -r * .03, z + r * .05), grad(mix(h, BLACK, .35), h, z - r * .5, z + r), "cloth", "head")
        for (x, y, zz, dx, dy, dz, w) in spikes:
            p = Vector((x, y, zz)) * r + Vector((0, 0, z))
            d = Vector((dx, dy, dz)) * r
            b.add(tube([p, p + d * .55 + Vector((0, 0, .08 * r)), p + d], [w * r, w * r * .72, .02 * r], 7), None, grad(h, mix(h, WHITE, .22), z, z + r * 1.6), "cloth", "head")

    def cape(self, col, trim, width=.62, length=1.15, col2=None):
        def fn(u, v):
            x = (u - .5) * width * (1 + .75 * v)
            return Vector((x, -.25 - .10 * v - .13 * math.cos((u - .5) * 3.0) - .035 * math.sin(u * 19) * v, 1.5 - length * v))
        self.b.add(sheet(fn, 12, 9, .03), None, lambda p, n: trim if p.z < 1.5 - length * .94 else mix(col2 or col, col, (p.z - .4)), "cloth", near(self.B, ["cape1", "cape2"], 5))

    def pauldron(self, r, col, trim, x=0, both=True, spike=0):
        for k in ((-1, 1) if both else (1,)):
            s = "r" if k > 0 else "l"
            M = T((self.sw + .05 + x) * k, 0, 1.47) @ R('Y', 24 * k)
            wf = lambda p, s=s: {"arm_" + s: .55, "chest": .45}
            tmp = ball(r, r * 1.08, r * .85, 16, 10)
            bmesh.ops.bisect_plane(tmp, geom=tmp.verts[:] + tmp.edges[:] + tmp.faces[:], plane_co=(0, 0, -r * .25), plane_no=(0, 0, -1), clear_outer=True)
            self.b.add(tmp, M, col, "armor", wf)
            self.b.add(lathe([(r * .98, -.02), (r * 1.1, 0), (r * 1.1, .05), (r * .96, .07)], 18, 1, 1.08), M @ T(0, 0, -r * .3), trim, "armor", wf)
            for i in range(spike):
                a = (i - (spike - 1) / 2) * 42
                self.b.add(lathe([(r * .24, 0), (r * .15, r * .45), (0, r * .95)], 7), M @ R('X', a) @ T(0, 0, r * .72), GOLD, "armor", wf, angle=20)

    def bracer(self, col, trim, r=1.5):
        w, e = Vector(self.wrist), Vector(self.B["fore_r"][0])
        for k, s in ((1, "r"), (-1, "l")):
            m = lambda p: (p.x * k, p.y, p.z)
            self.b.add(tube([m(e.lerp(w, .25)), m(e.lerp(w, .95))], [self.armr * r, self.armr * r * .86], 12, caps=False), None, col, "armor", "fore_" + s)
            self.b.add(tube([m(e.lerp(w, .2)), m(e.lerp(w, .32))], [self.armr * r * 1.12] * 2, 12, caps=False), None, trim, "armor", "fore_" + s)

    def belt(self, col, buckle, r=.29, z=.93):
        self.b.add(lathe([(r, 0), (r * 1.05, .02), (r * 1.05, .1), (r, .12)], 20, 1, .76), T(0, 0, z), col, "cloth", "hips")
        self.b.add(box(.15, .06, .13, .02), T(0, r * .78, z - .005), buckle, "armor", "hips")

    def in_hand(self, s="r"):
        k = 1 if s == "r" else -1
        return T(self.wrist[0] * k, self.wrist[1] + .05, self.wrist[2] - .1)

    # --- animation ---
    def animate(self, attack, attack2=None, idle=None, run_arms=1.0, cast=None, float_run=0.0):
        st = {"arm_l": (12, 10, 0), "arm_r": (12, -10, 0), "fore_l": (38, 0, 0), "fore_r": (38, 0, 0), "thigh_l": (10, 6, 0), "thigh_r": (-4, -6, 0),
              "shin_l": (-14, 0, 0), "shin_r": (-10, 0, 0), "spine": (-5, 0, 0), "head": (4, 0, 0), "hips": (0, 0, 0, 0, 0, -.025), "cape1": (-4, 0, 0)}
        st.update(idle or {})
        def add(p, q):
            o = {}
            for k in set(p) | set(q):
                a, d = tuple(p.get(k, ())) + (0,) * 6, tuple(q.get(k, ())) + (0,) * 6
                o[k] = tuple(x + y for x, y in zip(a[:6], d[:6]))
            return o
        def pets(p, dz=0, dy=0, rx=0):
            p["pet_l"] = (rx, 0, 0, 0, dy, dz); p["pet_r"] = (rx * .9, 0, 0, 0, dy * .85, dz * .8)
            return p
        def idle_fn(t):
            s, c = math.sin(t * math.tau), math.cos(t * math.tau)
            return pets(add(st, {"hips": (0, 0, 0, 0, 0, -.014 * (1 + s)), "spine": (1.6 * s, 0, 0), "chest": (1.4 * s, 0, 1.5 * c), "arm_l": (2 * c, 1.5 * s, 0), "arm_r": (2 * c, -1.5 * s, 0),
                                       "head": (-2 * s, 0, 2.5 * c), "cape1": (-3 * c, 0, 0), "cape2": (-4 * s, 0, 2 * c), "orbit": (0, 0, 360 * t, 0, 0, .05 * s)}), .012 * s, 0, 2 * c)
        def run_fn(t):
            a = t * math.tau
            s, c = math.sin(a), math.cos(a)
            f, g = float_run, 1 - float_run
            ar = run_arms
            return pets({"hips": (-4, 0, -7 * s, 0, 0, .055 * abs(c) - .05 + .05 * f), "spine": (-13, 0, 4 * s), "chest": (-3, 0, 11 * s), "head": (12, 0, -7 * s),
                    "thigh_l": (46 * s * g + 8, 3, 0), "thigh_r": (-46 * s * g + 8, -3, 0), "shin_l": (-14 - 72 * max(0, c) * g - 20 * f, 0, 0), "shin_r": (-14 - 72 * max(0, -c) * g - 34 * f, 0, 0),
                    "arm_l": (st["arm_l"][0] * (1 - ar) - 44 * s * ar, 12, 0), "arm_r": (st["arm_r"][0] * (1 - ar * .7) + 34 * s * ar, -12, 0), "fore_l": (62, 0, 0), "fore_r": (58, 0, 0),
                    "hand_r": st.get("hand_r", (0, 0, 0)), "cape1": (-34 - 5 * math.sin(2 * a), 0, 5 * s), "cape2": (-16 - 9 * math.sin(2 * a + 1), 0, 6 * s), "orbit": (0, 0, 360 * t)}, .13 * abs(math.sin(a + .6)), .1, 13 * math.sin(2 * a))
        def keyed(keys):
            def fn(t):
                for (t0, a), (t1, b) in zip(keys, keys[1:]):
                    if t <= t1 or t1 == keys[-1][0]:
                        k = max(0, min(1, (t - t0) / (t1 - t0)))
                        k = k * k * (3 - 2 * k)
                        return {n: tuple(x + (y - x) * k for x, y in zip((tuple(a.get(n, ())) + (0,) * 6)[:6], (tuple(b.get(n, ())) + (0,) * 6)[:6])) for n in set(a) | set(b)}
            return fn
        def strike(wind, hit, follow):
            w, h, f = ({**st, **x} for x in (wind, hit, follow))
            pets(w, 0, -.15, -8); pets(h, .28, .75, 14); pets(f, 0, .5, 0)
            return keyed([(0, pets(dict(st))), (.24, w), (.40, h), (.58, f), (1, pets(dict(st)))])
        A = self.arm
        add_action(A, "idle-loop", 2.4, idle_fn, step=6)
        add_action(A, "run-loop", .62, run_fn, step=2)
        add_action(A, "attack", 1.0, strike(*attack), step=2)
        add_action(A, "attack2", 1.0, strike(*(attack2 or attack)), step=2)
        up = cast or ({"arm_l": (40, 40, 0), "arm_r": (40, -40, 0), "fore_l": (100, 0, 0), "fore_r": (100, 0, 0), "spine": (-20, 0, 0), "hips": (0, 0, 0, 0, 0, -.12), "thigh_l": (30, 8, 0), "thigh_r": (26, -8, 0), "shin_l": (-52, 0, 0), "shin_r": (-52, 0, 0)},
                      {"arm_l": (135, 35, 0), "arm_r": (135, -35, 0), "fore_l": (18, 0, 0), "fore_r": (18, 0, 0), "spine": (12, 0, 0), "chest": (8, 0, 0), "head": (14, 0, 0), "hips": (0, 0, 0, 0, 0, .14), "thigh_l": (18, 6, 0), "shin_l": (-40, 0, 0)},
                      {"arm_l": (95, 30, 0), "arm_r": (95, -30, 0), "fore_l": (10, 0, 0), "fore_r": (10, 0, 0), "spine": (-14, 0, 0)})
        add_action(A, "cast", .8, strike(*up), step=2)
        fall = {"root": (84, 0, 0, 0, -.1, .16), "spine": (-6, 0, 0), "head": (-12, 0, 24), "arm_l": (30, 75, 0), "arm_r": (20, -80, 0), "fore_l": (20, 0, 0), "fore_r": (30, 0, 0), "thigh_l": (26, 10, 0), "shin_l": (-48, 0, 0), "thigh_r": (4, -10, 0), "shin_r": (-8, 0, 0)}
        hurt = {"hips": (0, 0, 0, 0, -.05, -.2), "spine": (22, 0, 10), "chest": (14, 0, 0), "head": (26, 0, 0), "arm_l": (-30, 45, 0), "arm_r": (-30, -45, 0), "thigh_l": (46, 5, 0), "shin_l": (-80, 0, 0), "thigh_r": (30, -5, 0), "shin_r": (-76, 0, 0), "root": (10, 0, 0)}
        for p in (fall, hurt):
            pets(p, 0, -.2, 0)
        add_action(A, "death", 1.2, keyed([(0, pets(dict(st))), (.22, hurt), (.62, fall), (.72, {**fall, "root": (80, 0, 0, 0, -.1, .2)}), (.85, fall), (1, fall)]), step=2)

    def finish(self):
        self.b.shade(ao=.62, dist=.34, samples=22, edge=.4)
        ob = self.b.object(self.arm)
        self.arm.scale = (self.scale,) * 3
        export("champ_%s.glb" % self.name, True)


# --- Shared strike poses: (wind-up, contact, follow-through); contact lands at 40% of the clip ---
SLASH = ({"arm_r": (150, -30, 0), "fore_r": (50, 0, 0), "hand_r": (10, 0, 0), "chest": (8, 0, -34), "spine": (8, 0, -14), "arm_l": (40, 25, 0), "hips": (0, 0, -12, 0, -.08, 0)},
         {"arm_r": (62, 8, 38), "fore_r": (12, 0, 0), "hand_r": (-62, 0, 0), "chest": (-14, 0, 34), "spine": (-18, 0, 16), "arm_l": (-30, 30, 0), "hips": (0, 0, 10, 0, .24, -.1), "thigh_l": (44, 4, 0), "shin_l": (-44, 0, 0), "thigh_r": (-28, -4, 0), "cape1": (-40, 0, 0)},
         {"arm_r": (28, 14, 52), "fore_r": (20, 0, 0), "hand_r": (-70, 0, 0), "chest": (-16, 0, 44), "spine": (-18, 0, 18), "arm_l": (-34, 30, 0), "hips": (0, 0, 10, 0, .2, -.1), "thigh_l": (44, 4, 0), "shin_l": (-44, 0, 0), "thigh_r": (-28, -4, 0), "cape1": (-24, 0, 0)})
SWEEP = ({"arm_r": (70, -20, -70), "fore_r": (30, 0, 0), "hand_r": (-50, 0, 0), "chest": (0, 0, -52), "spine": (-6, 0, -22), "arm_l": (55, 10, 0), "hips": (0, 0, -14, 0, -.05, -.05)},
         {"arm_r": (84, 0, 34), "fore_r": (8, 0, 0), "hand_r": (-78, 0, 0), "chest": (-6, 0, 38), "spine": (-14, 0, 20), "arm_l": (-20, 50, 0), "hips": (0, 0, 12, 0, .2, -.08), "thigh_l": (40, 4, 0), "shin_l": (-40, 0, 0), "thigh_r": (-22, -4, 0), "cape1": (-36, 0, 14)},
         {"arm_r": (76, 0, 74), "fore_r": (24, 0, 0), "hand_r": (-70, 0, 0), "chest": (-6, 0, 58), "spine": (-12, 0, 24), "arm_l": (-24, 46, 0), "hips": (0, 0, 14, 0, .18, -.08), "thigh_l": (40, 4, 0), "shin_l": (-40, 0, 0), "thigh_r": (-22, -4, 0), "cape1": (-20, 0, 20)})


def punch(s):
    o, k = ("l", 1) if s == "r" else ("r", -1)
    y = -1 if s == "r" else 1
    return ({"arm_" + s: (-52, y * 28, 0), "fore_" + s: (112, 0, 0), "arm_" + o: (62, -y * 12, 0), "fore_" + o: (74, 0, 0), "chest": (4, 0, -40 * k), "spine": (2, 0, -16 * k), "hips": (0, 0, -10 * k, 0, -.1, -.06)},
            {"arm_" + s: (92, y * -6, 0), "fore_" + s: (4, 0, 0), "arm_" + o: (-24, -y * 24, 0), "fore_" + o: (96, 0, 0), "chest": (-12, 0, 42 * k), "spine": (-16, 0, 20 * k), "hips": (0, 0, 12 * k, 0, .34, -.12), "thigh_" + o: (50, 0, 0), "shin_" + o: (-50, 0, 0), "thigh_" + s: (-32, 0, 0)},
            {"arm_" + s: (80, y * -4, 0), "fore_" + s: (18, 0, 0), "arm_" + o: (-10, -y * 24, 0), "fore_" + o: (90, 0, 0), "chest": (-10, 0, 34 * k), "spine": (-12, 0, 16 * k), "hips": (0, 0, 10 * k, 0, .28, -.1), "thigh_" + o: (46, 0, 0), "shin_" + o: (-46, 0, 0), "thigh_" + s: (-28, 0, 0)})


def flip(st):
    sw = lambda n: n[:-2] + ("_l" if n.endswith("_r") else "_r") if n[-2:] in ("_l", "_r") else n
    return tuple({sw(n): (v[0], -v[1], -v[2]) + tuple(-x if i == 0 else x for i, x in enumerate(v[3:])) for n, v in p.items()} for p in st)


THRUST = ({"arm_r": (20, -34, -20), "fore_r": (100, 0, 0), "chest": (6, 0, -30), "spine": (6, 0, -10), "arm_l": (50, 14, 0), "hips": (0, 0, 0, 0, -.08, 0)},
          {"arm_r": (88, 6, 14), "fore_r": (4, 0, 0), "hand_r": (-20, 0, 0), "chest": (-8, 0, 28), "spine": (-14, 0, 10), "arm_l": (-26, 34, 0), "hips": (0, 0, 0, 0, .16, -.05), "thigh_l": (34, 0, 0), "shin_l": (-34, 0, 0), "thigh_r": (-20, 0, 0)},
          {"arm_r": (76, 4, 10), "fore_r": (14, 0, 0), "hand_r": (-12, 0, 0), "chest": (-6, 0, 20), "spine": (-10, 0, 8), "arm_l": (-16, 30, 0), "hips": (0, 0, 0, 0, .12, -.04), "thigh_l": (30, 0, 0), "shin_l": (-30, 0, 0)})
THROW = ({"arm_r": (165, -26, 0), "fore_r": (70, 0, 0), "chest": (16, 0, -36), "spine": (12, 0, -12), "arm_l": (80, 10, 0), "hips": (0, 0, 0, 0, -.1, 0), "thigh_l": (40, 0, 0), "shin_l": (-60, 0, 0)},
         {"arm_r": (100, 10, 20), "fore_r": (8, 0, 0), "chest": (-16, 0, 36), "spine": (-20, 0, 12), "arm_l": (-30, 26, 0), "hips": (0, 0, 0, 0, .2, -.08), "thigh_l": (40, 0, 0), "shin_l": (-38, 0, 0), "thigh_r": (-30, 0, 0)},
         {"arm_r": (40, 20, 40), "fore_r": (14, 0, 0), "chest": (-18, 0, 40), "spine": (-20, 0, 14), "arm_l": (-30, 26, 0), "hips": (0, 0, 0, 0, .18, -.08), "thigh_l": (40, 0, 0), "shin_l": (-38, 0, 0), "thigh_r": (-26, 0, 0)})


def fox(b, x, y, bone, col, s=1.0):
    M = T(x, y, 0) @ S(s)
    cr = hexc("#fff0dc")
    b.add(ball(.13, .25, .14, 14, 9), M @ T(0, 0, .27), lambda p, n: mix(cr, col, (n.z + .7) * 1.2), "cloth", bone)
    b.add(ball(.13, .14, .125, 14, 9), M @ T(0, .27, .42), col, "cloth", bone)
    b.add(tube([(0, .36, .4), (0, .48, .375)], [.065, .035], 8), M, cr, "cloth", bone)
    b.add(ball(.022), M @ T(0, .51, .385), BLACK, "cloth", bone)
    for k in (-1, 1):
        b.add(lathe([(.055, 0), (0, .17)], 5), M @ T(.075 * k, .24, .5) @ R('Y', 14 * k), mix(col, BLACK, .35), "cloth", bone, angle=20)
        b.add(ball(.018), M @ T(.06 * k, .385, .455), BLACK, "cloth", bone)
        for yy in (.14, -.15):
            b.add(tube([(.075 * k, yy, .22), (.08 * k, yy + .02, .03)], [.045, .032], 7), M, mix(col, BLACK, .45), "cloth", bone)
    b.add(tube([(0, -.22, .3), (0, -.4, .4), (0, -.55, .58)], [.05, .1, .03], 9), M, grad(col, cr, .35 * s, .62 * s), "cloth", bone)


def erez():
    h = Hero("erez", 1.03, sw=.37, chest=.35, skin=hexc("#e0a67e"), hair=hexc("#3a2418"), top=hexc("#2450b8"), pants=hexc("#2b3350"), boots=hexc("#5b3a26"), gloves=LEATHER, eyes=hexc("#2a4a7a"))
    b = h.b
    h.hair([(0, .5, .85, 0, .5, .5, .34), (-.45, .4, .8, -.3, .4, .45, .3), (.45, .4, .8, .3, .4, .45, .3), (0, -.1, 1.0, 0, -.4, .55, .36), (-.4, -.4, .8, -.4, -.5, .3, .32), (.4, -.4, .8, .4, -.5, .3, .32), (0, -.8, .4, 0, -.6, 0, .36)])
    b.add(ball(.21, .13, .13, 12, 8), T(0, .19, h.hz - .22), h.c["hair"], "cloth", "head")
    b.add(lathe([(.30, 1.04), (.345, 1.18), (.39, 1.36), (.35, 1.48), (.24, 1.53)], 18, 1, .8, cap=False), None, grad(STEEL_D, STEEL, 1.0, 1.45), "armor", near(h.B, ["spine", "chest"]))
    b.add(plate([(0, -.16), (.13, .05), (.07, .16), (-.07, .16), (-.13, .05)], .06, .02), T(0, .31, 1.34) @ R('X', -8), GOLD, "armor", "chest")
    for i in range(14):
        a = math.tau * i / 14
        b.add(tube([(math.cos(a) * .27, math.sin(a) * .22, 1.52), (math.cos(a) * .42, math.sin(a) * .35, 1.47)], [.09, .025], 6), None, grad(hexc("#8b7a6c"), hexc("#e8ddd0"), 1.44, 1.56), "cloth", "chest", jitter=.15)
    h.pauldron(.235, STEEL, GOLD, .02, spike=2)
    h.bracer(STEEL, GOLD); h.belt(LEATHER, GOLD, .30)
    for k in (-1, 0, 1):
        b.add(plate([(-.12, 0), (.12, 0), (.1, -.3), (0, -.38), (-.1, -.3)], .035, .012), R('Z', -k * 48) @ T(0, .245, .95) @ R('X', 9), STEEL if k else hexc("#2450b8"), "armor" if k else "cloth", "hips")
    h.cape(hexc("#2e66dd"), GOLD, .66, 1.12, hexc("#142a66"))
    M = h.in_hand() @ R('X', -90 + 12) @ T(0, 0, -.1)
    b.add(plate([(-.13, .28), (.13, .28), (.155, 1.35), (.09, 1.55), (0, 1.72), (-.09, 1.55), (-.155, 1.35)], .055, .024), M @ R('Z', 90), grad(STEEL, WHITE, .7, .9), "armor", "hand_r", angle=20)
    b.add(plate([(-.035, .3), (.035, .3), (.02, 1.35), (-.02, 1.35)], .075, .005), M @ R('Z', 90), hexc("#58b8ff"), "glow", "hand_r")
    b.add(box(.46, .11, .09, .03), M @ R('Z', 90) @ T(0, 0, .2), GOLD, "armor", "hand_r")
    b.add(tube([(0, 0, -.12), (0, 0, .22)], [.04, .04], 8), M, LEATHER, "cloth", "hand_r")
    b.add(ball(.065), M @ T(0, 0, -.17), GOLD, "armor", "hand_r")
    fox(b, -.95, -.25, "pet_l", hexc("#f07a28"), 1.15); fox(b, .98, -.4, "pet_r", hexc("#8f9bb0"), 1.05)
    h.animate(SLASH, SWEEP, {"arm_r": (16, -14, 0), "fore_r": (44, 0, 0), "hand_r": (26, 0, 0)}, .75)
    h.finish()


def stephen():
    gold, teal, cream = hexc("#ffc230"), hexc("#17a8a8"), hexc("#fff3d6")
    h = Hero("stephen", .86, sw=.29, chest=.28, belly=.25, hip=.24, arm=.095, leg=.12, head=.36, skin=hexc("#c98a5c"), hair=hexc("#1c1512"), top=cream, pants=hexc("#0f6f78"), boots=hexc("#8a5a2e"), eyes=hexc("#3a2010"))
    b = h.b
    h.hair([(0, .55, .8, .15, .35, .3, .34), (-.45, .4, .75, -.2, .35, .2, .32), (.45, .4, .75, .25, .3, .25, .32), (0, 0, 1.0, .1, .1, .35, .4), (.3, -.5, .8, .1, -.35, .15, .36), (-.3, -.5, .8, -.1, -.35, .15, .36)])
    b.add(ball(.075, .02, .03, 12, 6), T(0, .315, h.hz - .175), WHITE, "cloth", "head")
    def robe(u, v):
        a = math.tau * u
        r = .27 + .20 * v ** 1.2 + .018 * math.cos(a * 8) * v
        return Vector((math.cos(a) * r, math.sin(a) * r * .85, .98 - .72 * v))
    b.add(sheet(robe, 32, 6, .025), None, lambda p, n: gold if p.z < .34 else mix(teal, cream, (p.z - .4) * 1.1), "cloth", lambda p: {"hips": .55, "thigh_r" if p.x > 0 else "thigh_l": .45} if abs(p.x) > .05 else {"hips": 1.0})
    for k in range(12):
        a = math.tau * k / 12
        b.add(plate([(-.09, 0), (0, -.24), (.09, 0), (0, .05)], .03, .008), R('Z', math.degrees(a)) @ T(0, .25, 1.5) @ R('X', 42), [gold, teal][k % 2], "cloth", "chest")
    h.belt(gold, teal, .27); h.bracer(gold, teal, 1.35)
    halo = T(0, -.3, h.hz + .08)
    b.add(lathe([(.45, -.02), (.50, 0), (.45, .02), (.41, 0)], 28, cap=False), halo @ R('X', 90), gold, "armor", "head")
    for k in range(12):
        b.add(plate([(-.045, .5), (.045, .5), (0, .72 if k % 2 else .62)], .03, .008), halo @ R('Y', k * 30), hexc("#ffd75a"), "glow", "head")
    M = h.in_hand()
    b.add(tube([(0, .0, -.85), (.02, 0, 0), (0, 0, .95)], [.035, .042, .035], 8), M, hexc("#8a5a2e"), "cloth", "hand_r")
    for k in range(10):
        b.add(plate([(-.05, .2), (.05, .2), (0, .37)], .04, .01), M @ T(0, 0, 1.2) @ R('Y', k * 36), gold, "armor", "hand_r")
    b.add(ball(.19, .1, .19, 16, 10), M @ T(0, 0, 1.2), hexc("#ffe27a"), "glow", "hand_r")
    h.animate(THRUST, None, {"arm_r": (30, -14, 0), "fore_r": (24, 0, 0), "hand_r": (-54, 0, 0)}, .5)
    h.finish()


def amit():
    pink, red = hexc("#ff3f96"), hexc("#e8203c")
    h = Hero("amit", 1.0, sw=.33, chest=.31, belly=.25, skin=hexc("#e8b48e"), hair=hexc("#2a1a14"), top=hexc("#23222e"), pants=hexc("#2c3a5e"), boots=hexc("#d8dce6"), sleeve=hexc("#2a2834"), eyes=hexc("#3b2416"))
    b = h.b
    h.hair([(0, .45, .9, .1, .55, .75, .34), (-.4, .35, .85, -.25, .4, .7, .3), (.4, .35, .85, .35, .35, .6, .3), (0, -.05, 1.0, 0, -.2, .85, .38), (-.4, -.3, .85, -.45, -.4, .55, .33), (.4, -.3, .85, .45, -.4, .55, .33), (0, -.7, .6, 0, -.7, .25, .38)])
    b.add(tube([(-.02, .24, h.hz + .27), (0, .36, h.hz + .44), (.05, .44, h.hz + .60)], [.09, .07, .01], 7), None, pink, "cloth", "head")
    for k in (-1, 1):
        b.add(lathe([(.12, 0), (.13, .03), (.13, .09), (.09, .11)], 14), T(.27 * k, 0, h.hz - .02) @ R('Y', 90 * k), BLACK, "armor", "head")
        b.add(lathe([(.075, 0), (.07, .015), (0, .015)], 14), T(.38 * k, 0, h.hz - .02) @ R('Y', 90 * k), pink, "glow", "head")
        b.add(plate([(0, 0), (.15, .02), (.19, -.44), (.03, -.48)], .05, .012), T(.05 * k, .235, 1.49) @ S(k, 1, 1) @ R('X', 5), red, "cloth", "chest")
        S_ = T((h.sw + .06) * k, -.02, 1.55)
        b.add(box(.27, .27, .27, .035, 2), S_, BLACK, "armor", "chest")
        b.add(lathe([(.10, 0), (.095, .02), (.05, .0), (0, .0)], 16), S_ @ T(0, .13, .135) @ R('X', -90), pink, "glow", "chest")
        b.add(lathe([(.10, 0), (.095, .02), (.05, .0), (0, .0)], 16), S_ @ T(0, 0, .265), pink, "glow", "chest")
    b.add(tube([(-.27, 0, h.hz + .04), (-.2, 0, h.hz + .29), (0, 0, h.hz + .4), (.2, 0, h.hz + .29), (.27, 0, h.hz + .04)], [.035] * 5, 8), None, BLACK, "armor", "head")
    b.add(ball(.2, .06, .25, 12, 8), T(0, .2, 1.3), WHITE, "cloth", "chest")
    h.belt(BLACK, GOLD, .27)
    G = T(.02, .40, 1.08) @ R('Y', -62)
    body = [(-.0, -.42), (.2, -.36), (.27, -.18), (.17, -.02), (.25, .16), (.13, .11), (.05, .08), (-.05, .08), (-.16, .2), (-.24, .1), (-.16, -.04), (-.25, -.2), (-.17, -.36)]
    b.add(plate(body, .1, .02), G, red, "armor", "chest")
    b.add(plate([(x * .6, z * .6 - .06) for x, z in body], .115, .008), G, WHITE, "cloth", "chest")
    b.add(box(.085, .06, 1.0, .012), G @ T(0, .03, .05), hexc("#6e4426"), "cloth", "chest")
    b.add(plate([(-.06, 0), (.06, 0), (.12, .24), (-.05, .19)], .06, .012), G @ T(0, .03, 1.03), red, "armor", "chest")
    for i in range(3):
        b.add(box(.012, .012, 1.3, 0), G @ T(-.022 + .022 * i, .068, -.25), hexc("#ffd0ea"), "glow", "chest")
    grip = {"arm_l": (46, 22, 0), "fore_l": (70, 0, -30), "arm_r": (28, -12, 0), "fore_r": (66, 0, 34)}
    strum = ({**grip, "arm_r": (70, -40, 0), "fore_r": (90, 0, 10), "spine": (12, 0, -10), "chest": (10, 0, -10), "head": (12, 0, 0), "hips": (0, 0, 0, 0, -.06, .02), "thigh_r": (30, 0, 0), "shin_r": (-60, 0, 0)},
             {**grip, "arm_r": (4, -10, 0), "fore_r": (46, 0, 44), "spine": (-20, 0, 8), "chest": (-10, 0, 14), "head": (-14, 0, 0), "hips": (0, 0, 0, 0, .12, -.12), "thigh_l": (42, 8, 0), "shin_l": (-52, 0, 0), "thigh_r": (-14, -10, 0)},
             {**grip, "arm_r": (-14, -26, 0), "fore_r": (40, 0, 30), "spine": (-12, 0, 8), "chest": (-4, 0, 10), "head": (6, 0, 0), "hips": (0, 0, 0, 0, .1, -.08), "thigh_l": (36, 8, 0), "shin_l": (-44, 0, 0), "thigh_r": (-12, -10, 0)})
    h.animate(strum, None, grip, .12)
    h.finish()


def nissim():
    green, cream, grey = hexc("#1f8a5a"), hexc("#efe6d0"), hexc("#c9ced6")
    h = Hero("nissim", 1.0, sw=.32, chest=.32, belly=.33, hip=.28, skin=hexc("#dba47c"), hair=grey, top=green, pants=hexc("#4e463c"), boots=hexc("#4a2f1e"), eyes=hexc("#2a3a30"))
    b = h.b
    h.hair([(-.75, .1, .35, -.25, .1, .2, .3), (.75, .1, .35, .25, .1, .2, .3), (-.6, -.5, .4, -.35, -.3, .15, .34), (.6, -.5, .4, .35, -.3, .15, .34), (0, -.9, .2, 0, -.35, .05, .4), (0, .35, .95, .2, .3, .2, .3)], front=.42)
    r, z = h.hr, h.hz
    b.add(ball(r * .62, r * .34, r * .5, 14, 9), T(0, r * .5, z - r * .72), grey, "cloth", "head")
    for k in (-1, 1):
        b.add(tube([(.01 * k, r * 1.0, z - r * .36), (r * .4 * k, r * .86, z - r * .5)], [.042, .012], 7), None, WHITE, "cloth", "head")
        b.add(lathe([(.088, -.012), (.1, 0), (.088, .012), (.076, 0)], 16, cap=False), T(r * .37 * k, r * 1.0, z + r * .07) @ R('X', 90) @ R('Y', 14 * k), GOLD, "armor", "head")
        b.add(tube([(r * .66 * k, r * .9, z + r * .08), (r * .95 * k, 0, z + r * .1)], [.012, .012], 5), None, GOLD, "armor", "head")
        b.add(plate([(0, 0), (.13, .02), (.2, -.62), (.03, -.62)], .04, .012), T(.045 * k, .25, 1.5) @ S(k, 1, 1) @ R('X', 2), hexc("#146644"), "cloth", near(h.B, ["chest", "spine", "hips"]))
    b.add(box(.08, .02, .02, 0), T(0, r * 1.03, z + r * .08), GOLD, "armor", "head")
    b.add(ball(.17, .08, .27, 12, 8), T(0, .19, 1.28), cream, "cloth", "chest")
    def coat(u, v):
        a = math.radians(-60 - 240 * u) + math.pi
        rr = .30 + .13 * v + .012 * math.cos(u * 30) * v
        return Vector((math.sin(a) * rr, math.cos(a) * rr * .9 * -1, 1.02 - .66 * v))
    b.add(sheet(coat, 24, 6, .03), None, grad(hexc("#0e4a32"), green, .35, 1.0), "cloth", lambda p: {"hips": .6, "cape2": .4} if p.y < -.1 else {"hips": .7, "thigh_r" if p.x > 0 else "thigh_l": .3})
    h.belt(hexc("#4a2f1e"), GOLD, .30)
    for k in range(10):
        a = math.tau * k / 10
        b.add(ball(.085), T(math.cos(a) * .20, math.sin(a) * .17, 1.53), hexc("#d8a83a"), "cloth", "chest", jitter=.08)
    M = h.in_hand("l") @ T(0, .1, .03)
    b.add(lathe([(.09, 0), (.105, .02), (.105, .2), (.085, .2), (.085, .16), (0, .16)], 16), M, WHITE, "cloth", "hand_l")
    b.add(lathe([(.083, 0), (0, .001)], 14), M @ T(0, 0, .172), hexc("#5a2e14"), "cloth", "hand_l")
    b.add(tube([(-.1, 0, .16), (-.17, 0, .13), (-.17, 0, .07), (-.1, 0, .04)], [.018] * 4, 6), M, WHITE, "cloth", "hand_l")
    P = h.in_hand() @ T(0, .1, -.02) @ R('X', -28)
    b.add(plate([(-.24, -.02), (.24, -.02), (.24, .5), (-.24, .5)], .045, .015), P, hexc("#7a5230"), "cloth", "hand_r")
    b.add(plate([(-.2, .02), (.2, .02), (.2, .46), (-.2, .46)], .06, .004), P, hexc("#1ed39a"), "glow", "hand_r")
    for i in range(3):
        a, M = i * 120, None
        O = R('Z', a) @ T(.86, 0, 1.12 + .12 * i)
        prof = [[(.09, 0), (.1, .03), (.045, .08), (.035, .16), (.065, .19), (.055, .27), (0, .29)], [(.09, 0), (.1, .03), (.05, .08), (.045, .2), (.085, .23), (.085, .31), (0, .31)], [(.09, 0), (.1, .03), (.045, .08), (.035, .2), (.07, .24), (.03, .32), (0, .37)]][i]
        b.add(lathe(prof, 12), O, mix(cream, hexc("#59ffc0"), .25), "armor", "orbit")
        b.add(lathe([(.13, 0), (.12, .012), (0, .012)], 14), O @ T(0, 0, -.05), hexc("#28e6a4"), "glow", "orbit")
    h.animate(THRUST, None, {"arm_l": (22, 12, 0), "fore_l": (62, 0, 0), "hand_l": (-84, 0, 0), "arm_r": (22, -12, 0), "fore_r": (56, 0, 10)}, .15)
    h.finish()


def rogo():
    red, iron = hexc("#c8202a"), hexc("#4a4e5c")
    h = Hero("rogo", 1.2, sw=.50, chest=.50, belly=.52, hip=.36, arm=.16, leg=.18, head=.27, hand=.17, skin=hexc("#d99a74"), hair=hexc("#2a1712"), top=hexc("#7a1820"), pants=hexc("#33303a"), boots=hexc("#2a2a32"), sleeve=hexc("#d99a74"), eyes=hexc("#3a1410"))
    b = h.b
    r, z = h.hr, h.hz
    tmp = ball(r * 1.14, r * 1.14, r * 1.1, 20, 14)
    bmesh.ops.bisect_plane(tmp, geom=tmp.verts[:] + tmp.edges[:] + tmp.faces[:], plane_co=(0, r * .4, r * .3), plane_no=(0, .75, -.66), clear_outer=True)
    b.add(tmp, T(0, -.02, z + .02), grad(iron, hexc("#7d8494"), z, z + r), "armor", "head")
    b.add(box(.08, .7, .13, .03), T(0, -.02, z + r * .92), GOLD, "armor", "head")
    b.add(ball(r * .85, r * .5, r * .55, 14, 9), T(0, r * .42, z - r * .72), h.c["hair"], "cloth", "head")
    for k in (-1, 1):
        b.add(tube([(r * .95 * k, 0, z + .1), (r * 1.7 * k, .02, z + .16), (r * 2.05 * k, .1, z + .42), (r * 1.85 * k, .2, z + .64)], [.095, .085, .058, .008], 9), None, grad(hexc("#c9b28a"), WHITE, z, z + .6), "cloth", "head")
    P = near(h.B, ["hips", "spine", "chest"], 5)
    b.add(lathe([(.42, .86), (.56, .98), (.60, 1.12), (.56, 1.3), (.53, 1.42), (.38, 1.53)], 22, 1, .86, cap=False), None, grad(hexc("#6e1219"), red, .9, 1.4), "armor", P)
    b.add(lathe([(.02, .09), (.15, .075), (.24, .03), (.26, -.02)], 20), T(0, .47, 1.12) @ R('X', -86), GOLD, "armor", "spine")
    b.add(ball(.09, .09, .06), T(0, .57, 1.13) @ R('X', -86), hexc("#ff7a30"), "glow", "spine")
    for zz, rr in ((.94, .555), (1.38, .565)):
        b.add(lathe([(rr, 0), (rr + .035, .02), (rr + .035, .08), (rr, .1)], 24, 1, .86, cap=False), T(0, 0, zz), iron, "armor", P)
        for i in range(12):
            a = math.tau * i / 12
            b.add(ball(.032, .032, .032, 6, 4), T(math.cos(a) * (rr + .04), math.sin(a) * (rr + .04) * .86, zz + .05), GOLD, "armor", P)
    h.pauldron(.36, iron, GOLD, .05, spike=3)
    w = Vector(h.wrist)
    for k, s in ((1, "r"), (-1, "l")):
        F = T(w.x * k, w.y + .05, w.z - .14)
        b.add(box(.42, .46, .44, .07, 2, 1.05), F @ T(0, 0, -.2), grad(hexc("#343844"), hexc("#717a8c"), w.z - .4, w.z + .1), "armor", "hand_" + s)
        for i in range(4):
            b.add(box(.092, .16, .17, .03, 2), F @ T((-.15 + .1 * i) * k, .24, -.14), hexc("#8b94a6"), "armor", "hand_" + s)
        b.add(box(.36, .05, .06, .02), F @ T(0, .235, .08), hexc("#ff5a26"), "glow", "hand_" + s)
        b.add(lathe([(.18, 0), (.25, .05), (.27, .2), (.22, .24)], 14), F @ T(0, -.02, .2), red, "armor", "fore_" + s)
        b.add(lathe([(.2, .1), (.25, .12), (.26, .32), (.2, .36)], 14), T(.36 * .76 * k, .0, .1), iron, "armor", "shin_" + s)
        b.add(lathe([(.06, 0), (.035, .06), (0, .13)], 7), T(.27 * k, .24, .42) @ R('X', -70), GOLD, "armor", "shin_" + s)
    b.add(plate([(-.2, 0), (.2, 0), (.16, -.42), (0, -.52), (-.16, -.42)], .05, .015), T(0, .37, .93) @ R('X', 8), red, "cloth", "hips")
    slam = ({"arm_l": (165, 18, 0), "arm_r": (165, -18, 0), "fore_l": (40, 0, 0), "fore_r": (40, 0, 0), "spine": (18, 0, 0), "chest": (12, 0, 0), "hips": (0, 0, 0, 0, -.05, .22), "thigh_l": (30, 0, 0), "shin_l": (-60, 0, 0), "thigh_r": (20, 0, 0), "shin_r": (-60, 0, 0)},
            {"arm_l": (58, 6, 0), "arm_r": (58, -6, 0), "fore_l": (6, 0, 0), "fore_r": (6, 0, 0), "spine": (-36, 0, 0), "chest": (-20, 0, 0), "head": (30, 0, 0), "hips": (0, 0, 0, 0, .1, -.26), "thigh_l": (62, 14, 0), "shin_l": (-86, 0, 0), "thigh_r": (58, -14, 0), "shin_r": (-86, 0, 0)},
            {"arm_l": (52, 8, 0), "arm_r": (52, -8, 0), "fore_l": (10, 0, 0), "fore_r": (10, 0, 0), "spine": (-32, 0, 0), "chest": (-18, 0, 0), "head": (28, 0, 0), "hips": (0, 0, 0, 0, .1, -.24), "thigh_l": (58, 14, 0), "shin_l": (-80, 0, 0), "thigh_r": (54, -14, 0), "shin_r": (-80, 0, 0)})
    h.animate(punch("r"), punch("l"), {"arm_l": (14, 20, 0), "arm_r": (14, -20, 0), "fore_l": (54, 0, 0), "fore_r": (54, 0, 0), "thigh_l": (10, 10, 0), "thigh_r": (-2, -10, 0)}, .7, slam)
    h.finish()


def yakir():
    green, orange, blue = hexc("#18b070"), hexc("#ff9a2a"), hexc("#2f6fe0")
    h = Hero("yakir", .98, sw=.33, chest=.32, belly=.31, hip=.27, head=.32, skin=hexc("#e3aa80"), hair=hexc("#33211a"), top=green, pants=hexc("#3b4562"), boots=hexc("#f0f2f6"), sleeve=hexc("#e3aa80"), eyes=hexc("#2e1c12"))
    b = h.b
    r, z = h.hr, h.hz
    h.hair([(-.6, .3, .5, -.2, .3, -.05, .26), (.6, .3, .5, .2, .3, -.05, .26), (0, -.85, .1, 0, -.3, -.2, .4)])
    tmp = ball(r * 1.13, r * 1.13, r * 1.0, 20, 14)
    bmesh.ops.bisect_plane(tmp, geom=tmp.verts[:] + tmp.edges[:] + tmp.faces[:], plane_co=(0, 0, r * .28), plane_no=(0, 0, -1), clear_outer=True)
    b.add(tmp, T(0, -.01, z + .05), grad(hexc("#0f7a4c"), green, z, z + r), "cloth", "head")
    b.add(lathe([(r * .95, 0), (r * .92, .035), (0, .06)], 18, .85, .9), T(0, -r * .85, z + r * .38) @ R('X', 14), orange, "cloth", "head")
    b.add(ball(.035), T(0, 0, z + r * 1.05 + .05), orange, "cloth", "head")
    b.add(ball(r * .5, r * .3, r * .2, 12, 7), T(0, r * .56, z - r * .72), h.c["hair"], "cloth", "head")
    b.add(tube([(.36, 0, 1.44), (.42, -.02, 1.27)], [.16, .15], 12), None, green, "cloth", "arm_r"); b.add(tube([(-.36, 0, 1.44), (-.42, -.02, 1.27)], [.16, .15], 12), None, green, "cloth", "arm_l")
    b.add(plate([(-.2, .98), (.2, .98), (.24, .62), (.2, .5), (-.2, .5), (-.24, .62)], .03, .01), T(0, .27, 0), orange, "cloth", "hips")
    b.add(plate([(-.18, .98), (.18, .98), (.15, 1.36), (-.15, 1.36)], .03, .01), T(0, .265, 0) @ R('X', 1), orange, "cloth", near(h.B, ["spine", "chest"]))
    b.add(plate([(0, -.08), (.09, .08), (-.09, .08)], .03, .008), T(0, .30, 1.2), hexc("#ffe08a"), "cloth", "chest")
    h.belt(hexc("#5b3a26"), WHITE, .29)
    C = T(0, -.52, 1.0)
    b.add(box(.78, .46, .62, .06, 2), C, blue, "armor", "chest")
    b.add(box(.84, .52, .15, .05, 2), C @ T(0, 0, .6), WHITE, "armor", "chest")
    b.add(tube([(-.26, 0, .76), (-.2, 0, .9), (.2, 0, .9), (.26, 0, .76)], [.03] * 4, 7), C, WHITE, "armor", "chest")
    b.add(plate([(-.16, .14), (.16, .14), (.16, .42), (-.16, .42)], .05, .01), C @ T(0, -.23, 0), hexc("#7cf5b0"), "glow", "chest")
    def can(M, bone, col, s=1.0):
        b.add(lathe([(.07, 0), (.085, .02), (.085, .24), (.065, .27), (.06, .265), (0, .262)], 14), M @ S(s), col, "armor", bone)
        b.add(lathe([(.087, .09), (.0875, .1), (.0875, .16), (.087, .17)], 14, cap=False), M @ S(s), hexc("#9dff5a"), "glow", bone)
    for i, c in enumerate((hexc("#20242e"), hexc("#d8263a"), hexc("#20242e"))):
        can(C @ T(-.25 + .25 * i, .02, .74) @ R('Y', -8 + 8 * i), "chest", c)
    for k in (-1, 1):
        b.add(tube([(.22 * k, -.27, 1.5), (.24 * k, .02, 1.56), (.22 * k, .26, 1.4), (.24 * k, .22, 1.1), (.28 * k, -.1, 1.02)], [.035] * 5, 6, .6), None, hexc("#1d2d5c"), "cloth", "chest")
    can(h.in_hand() @ T(0, .07, -.12), "hand_r", hexc("#20242e"), 1.35)
    P = h.in_hand("l") @ T(0, .16, .02)
    b.add(lathe([(.3, 0), (.32, .02), (.3, .03), (0, .03)], 20), P, hexc("#c9ced6"), "armor", "hand_l")
    for i in range(5):
        a = 72 * i
        b.add(plate([(0, .02), (.13, .26), (-.13, .26)], .035, .01), P @ T(0, 0, .055) @ R('Z', a) @ R('X', -90), hexc("#ffc14a"), "cloth", "hand_l")
        b.add(lathe([(.035, 0), (.03, .012), (0, .014)], 8), P @ T(0, 0, .072) @ R('Z', a) @ T(0, -.19, 0), hexc("#d83a2a"), "cloth", "hand_l")
    h.animate(THROW, None, {"arm_l": (26, 18, 0), "fore_l": (62, 0, 0), "hand_l": (-88, 0, 0), "arm_r": (14, -12, 0), "fore_r": (50, 0, 0)}, .25)
    h.finish()


def edgy():
    pink, rose, white = hexc("#ff8fb8"), hexc("#eeb09a"), hexc("#fff4f8")
    h = Hero("edgy", 1.08, sw=.33, chest=.30, belly=.215, hip=.235, arm=.09, leg=.115, head=.29, skin=hexc("#f0c4a8"), hair=hexc("#f7e3b0"), top=white, pants=hexc("#e9d3e4"), boots=rose, gloves=white, eyes=hexc("#8a3a9a"))
    b = h.b
    r, z = h.hr, h.hz
    h.hair([(-.5, .55, .6, -.35, .2, -.55, .26), (.5, .55, .6, .35, .2, -.55, .26), (0, .3, .98, .5, .25, .05, .3)])
    for x in (-.5, -.17, .17, .5):
        b.add(tube([(x * r, -r * .75, z + .1), (x * r * 1.7, -r * 1.45, z - .22), (x * r * 1.9, -r * 1.5, z - .55), (x * r * 1.5, -r * 1.75, z - .86)], [.12, .13, .10, .015], 8), None, grad(hexc("#ff9ec4"), hexc("#fff0c4"), z - .85, z), "cloth", lambda p: {"head": max(0, min(1, (p.z - z + .5) * 2.2)), "cape1": 1 - max(0, min(1, (p.z - z + .5) * 2.2))})
    b.add(tube([(-r * 1.0, .02, z + .1), (-r * .6, r * .85, z + r * .52), (0, r * 1.08, z + r * .62), (r * .6, r * .85, z + r * .52), (r * 1.0, .02, z + .1)], [.022] * 5, 7), None, rose, "armor", "head")
    b.add(crystal(.055, .2, 6, 4), T(0, r * 1.08, z + r * .5), hexc("#ffc4ea"), "glow", "head")
    b.add(lathe([(.225, 1.02), (.245, 1.1), (.325, 1.32), (.31, 1.44), (.2, 1.51)], 20, 1, .8, cap=False), None, grad(rose, white, 1.0, 1.3), "armor", near(h.B, ["spine", "chest"]))
    b.add(plate([(0, -.13), (.075, 0), (0, .13), (-.075, 0)], .05, .015), T(0, .27, 1.35), hexc("#ff9ee0"), "glow", "chest")
    h.pauldron(.2, white, rose, .02, spike=1); h.bracer(white, rose, 1.4); h.belt(rose, hexc("#ff9ee0"), .245)
    for i in range(7):
        a = -120 + 40 * i
        front = abs(a) < 30
        b.add(plate([(-.12, 0), (.12, 0), (.17, -.5 - (0 if front else .16)), (0, -.62 - (0 if front else .2)), (-.17, -.5 - (0 if front else .16))], .025, .01), R('Z', a + 180) @ T(0, .20, .97) @ R('X', 16), grad(pink, white, .35, .95), "cloth",
              (lambda p: {"hips": 1.0}) if not front else (lambda p: {"hips": .6, "cape2": .4}))
    h.cape(pink, rose, .5, 1.2, hexc("#c04a8c"))
    M = h.in_hand("l") @ T(-.10, .14, .14)
    out = [(0, -.72), (.27, -.4), (.37, .05), (.35, .45), (.2, .62), (0, .54), (-.2, .62), (-.35, .45), (-.37, .05), (-.27, -.4)]
    b.add(plate(out, .07, .025), M @ R('Z', 14), rose, "armor", "hand_l")
    b.add(plate([(x * .83, zz * .83 + .01) for x, zz in out], .10, .02), M @ R('Z', 14), hexc("#d9f0ff"), "mirror", "hand_l")
    b.add(crystal(.10, .34, 6, 9), M @ R('Z', 14) @ T(0, .04, -.12), hexc("#ffb0ea"), "glow", "hand_l")
    M = h.in_hand() @ R('X', -80) @ T(0, 0, -.05)
    b.add(plate([(-.035, .16), (.035, .16), (.028, .95), (0, 1.1), (-.028, .95)], .03, .012), M @ R('Z', 90), white, "armor", "hand_r")
    b.add(tube([(0, 0, -.12), (0, 0, .16)], [.025, .03], 7), M, rose, "armor", "hand_r")
    b.add(lathe([(.03, 0), (.12, .03), (.03, .05)], 12), M @ T(0, 0, .13), rose, "armor", "hand_r")
    spin = ({"arm_l": (60, 60, 0), "arm_r": (60, -60, 0), "fore_l": (30, 0, 0), "fore_r": (30, 0, 0), "root": (0, 0, -60), "hips": (0, 0, 0, 0, 0, .05)},
            {"arm_l": (90, 70, 0), "arm_r": (110, -70, 0), "fore_l": (5, 0, 0), "fore_r": (5, 0, 0), "root": (0, 0, 230), "hips": (0, 0, 0, 0, 0, .14), "thigh_r": (40, 0, 0), "shin_r": (-90, 0, 0), "cape1": (-50, 0, 0)},
            {"arm_l": (70, 50, 0), "arm_r": (80, -50, 0), "fore_l": (10, 0, 0), "fore_r": (10, 0, 0), "root": (0, 0, 360), "hips": (0, 0, 0, 0, 0, .02), "cape1": (-30, 0, 0)})
    h.animate(flip(punch("r")), SWEEP, {"arm_l": (30, 8, 0), "fore_l": (54, 0, 0), "hand_l": (-70, 0, 0), "arm_r": (8, -22, 0), "fore_r": (30, 0, 0), "thigh_l": (6, 1, 0), "thigh_r": (-8, -3, 0)}, .45, spin)
    h.finish()


ALL = dict(erez=erez, stephen=stephen, amit=amit, nissim=nissim, rogo=rogo, yakir=yakir, edgy=edgy)
names = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else list(ALL)
for n in names:
    reset()
    random.seed(5)
    ALL[n]()
