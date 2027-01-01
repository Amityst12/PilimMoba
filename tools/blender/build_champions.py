"""All champions: one parametric humanoid, individual outfits, shared animation set.
Run: blender --background --python tools/blender/build_champions.py [-- erez rogo ...]"""
import sys, os
sys.path.insert(0, os.path.dirname(__file__))
from common import *
from elephants import smooth_path, tusk
from props import garden_chair, pocket_knife

STEEL, STEEL_D, GOLD, LEATHER = hexc("#b9c4d6"), hexc("#5c6880"), hexc("#f0b545"), hexc("#7a4a2c")
BLACK, WHITE = hexc("#1b1c24"), hexc("#f4f6fb")
BLUSH = hexc("#b4452f")  # Blood under the skin: cheeks, nose, lids, fingertips.


class Hero:
    people = True   # Animals keep the measures of their own (class Duck and the like).
    gait_style = {}  # Changes to STEP, the way this one runs.
    BALL, SOLE = .16, (-.10, .26)  # From the ankle to the ball of the foot; the heel and the toes.
    arms_longer = .05

    def __init__(self, name, scale=1.0, sw=.34, chest=.33, belly=.27, hip=.25, arm=.105, leg=.135, head=.31, hand=.12, **c):
        self.name, self.scale, self.sw, self.hr, self.hand, self.armr = name, scale, sw, head, hand, arm
        self.legr, self.hipr = leg, hip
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
        for s, k in (("l", -1), ("r", 1)):
            B["foot_" + s] = ((hip * .76 * k, 0, .09), (hip * .78 * k, .16, .03), "shin_" + s)
        if self.people:
            line = [(0, -.24, 1.45), (0, -.30, 1.17), (0, -.36, .88), (0, -.41, .59), (0, -.46, .30)]
            for i in range(4):
                B["cape%d" % (i + 1)] = (line[i], line[i + 1], "cape%d" % i if i else "chest")
        B.update(self.extra_bones())
        self.B, self.wrist = B, w
        self.arm = make_armature("Rig", B)
        b = self.b = Builder("Body", unified=True)
        skin, top, pants, boots = c["skin"], c["top"], c["pants"], c["boots"]
        gloves, sleeve = c.get("gloves", skin), c.get("sleeve", top)
        # Trunk with waist folds and a chest, then neck and collar.
        line = spline([(v, 0, q) for v, q in ((hip * .55, .74), (hip, .82), (hip * 1.02, .93), (belly, 1.05), (chest * .96, 1.25), (chest, 1.38), (chest * .80, 1.48), (.15, 1.54))], [1] * 8, 18)
        trunk = lathe([(max(.02, p.x), p.z) for p, _ in line], 22, 1, .74)
        for v in trunk.verts:
            a = math.atan2(v.co.y, v.co.x)
            q = 1 + .030 * math.sin(v.co.z * 88 + 2.2 * math.sin(a * 2 + 1)) * gauss(v.co.z - 1.04, .09) + .016 * math.sin(a * 11) * gauss(v.co.z - 1.2, .16)
            v.co.x, v.co.y = v.co.x * q, v.co.y * q
            if v.co.y > 0:
                v.co.y += .022 * gauss(abs(v.co.x) - chest * .42, .10) * gauss(v.co.z - 1.36, .09)
        b.add(trunk, None, lambda p, n: pants if p.z < .9 else mix(mix(top, BLACK, .25), top, (p.z - .9) / .5), "cloth", near(B, ["hips", "spine", "chest"], 5), angle=70)
        b.add(limb([(0, -.02, 1.46), (0, -.005, 1.56), (0, .02, 1.70)], [.155, .118, .112], 12, 5), None, mix(skin, BLUSH, .2), "skin", near(B, ["chest", "head"], 6), angle=80, ao=.6)
        b.add(lathe([(.150, -.01), (.178, 0), (.186, .03), (.172, .055), (.150, .05)], 22, 1, .86, cap=False), T(0, -.005, 1.51), c.get("collar", mix(top, BLACK, .3)), "cloth", "chest", angle=70)
        for s, k in (("r", 1), ("l", -1)):
            m = lambda p: Vector((p[0] * k, p[1], p[2]))
            bare = sleeve == skin
            b.add(limb([m((sw - .10, 0, 1.425)), m((sw - .02, 0, 1.42)), m((sw + .07, -.02, 1.28)), m(e), m((sw + .16, .04, .99)), m(w)], [arm * .9, arm * 1.34, arm * (1.24 if bare else 1.18), arm, arm * (1.08 if bare else .98), arm * .78], 13, 16, [] if bare else [(.57, .12, .085), (.88, .09, .06)], 9, k + 1),
                  None, sleeve if bare else grad(mix(sleeve, BLACK, .16), sleeve, .9, 1.35), "skin" if bare else "cloth", self._sided("arm", "fore", s), angle=80)
            b.add(limb([m(e).lerp(m(w), f) for f in (.86, .93, 1.0)], [arm * .96, arm * 1.05, arm * .97], 13, 4), None, c.get("cuff", mix(sleeve, WHITE, .3)), "cloth", "fore_" + s, angle=60)
            self.make_hand(s, c.get("hand_" + s, "grip"), gloves, "skin" if gloves == skin else "leather")
            b.add(limb([(hip * .58 * k, 0, .86), (hip * .66 * k, .015, .66), (hip * .72 * k, .03, .47), (hip * .74 * k, .01, .30), (hip * .75 * k, 0, .14)], [leg * 1.16, leg * 1.04, leg * .84, leg * .66, leg * .50] if self.people else [leg * 1.16, leg * 1.06, leg * .92, leg * .86, leg * .72], 13, 15, [(.50, .12, .07), (.04, .10, .04), (.86, .08, .06)], 8, 2 * k),
                  None, grad(mix(pants, BLACK, .22), pants, .2, .8), "cloth", self._sided("thigh", "shin", s), angle=80, ao=.6)
            self.boot(s, k, leg, hip, boots)
        self.face()

    def extra_bones(self):
        return {}

    def gait(self, p, t):
        return p

    def more_clips(self, st, run_fn, strike):
        return []

    def make_hand(self, s, pose, col, mat):
        """Four fingers and a thumb: "grip" closes around a handle that points forward, "open" carries, "relaxed" hangs."""
        if pose == "none":
            return
        k, q, w = (1 if s == "r" else -1), self.hand / .12, self.wrist
        C = T(w[0] * k, w[1] + .05, w[2] - .1) @ S(k * q, q, q)
        kw = dict(mat=mat, bone="hand_" + s, angle=80, ao=.55 if mat == "skin" else .9)
        tip = mix(col, BLUSH, .28) if mat == "skin" else mix(col, BLACK, .18)
        self.b.add(limb([(0, -.05 / q, .115 / q), (.012, -.02, .07), (.028, 0, .03)], [.056, .060, .064], 10, 4), C, col, **kw)
        self.b.add(box(.078, .176, .125, .032, 2), C @ T(.030, 0, -.035), col, **kw)
        for i in range(4):
            y, f = .066 - i * .044, (.96, 1.06, 1.0, .84)[i]
            if pose == "grip":
                way = [(.046, y, -.005), (.057, y, -.054 * f), (.018, y, -.090 * f), (-.031, y, -.080 * f), (-.048, y, -.038)]
            elif pose == "open":
                way = [(.032, y, -.02), (.032, y * 1.15, -.075 * f), (.020, y * 1.25, -.125 * f), (0, y * 1.3, -.168 * f)]
            else:
                way = [(.036, y, -.015), (.038, y * 1.08, -.070 * f), (.012, y * 1.1, -.118 * f), (-.024, y * 1.1, -.138 * f)]
            self.b.add(limb(way, [.0265, .027, .025, .0235, .017][:len(way) - 1] + [.017], 7, 6), C, lambda p, n: mix(col, tip, smooth(-.03, -.11, (p.z - w[2] + .1) / q)), **kw)
            self.b.add(ball(.022, .021, .018, 6, 4), C @ T(.058, y, -.012), mix(col, WHITE, .10), **kw)
        way = {"grip": [(.005, .070, .055), (-.040, .104, .012), (-.057, .078, -.028), (-.052, .040, -.050)], "open": [(.005, .070, .055), (-.022, .118, .012), (-.022, .150, -.036)]}.get(pose, [(.005, .070, .055), (-.026, .108, .008), (-.036, .112, -.045)])
        self.b.add(limb(way, [.031, .029, .025, .018][:len(way) - 1] + [.018], 7, 6), C, col, **kw)

    def boot(self, s, k, leg, hip, col):
        b, kw = self.b, dict(mat="leather", bone="shin_" + s)
        dark, at = mix(col, BLACK, .5), T(hip * .75 * k, 0, 0)
        if self.people:
            return self.slim_boot(s, k, leg, hip, col, dark, at)
        b.add(lathe([(leg * .92, .05), (leg * .97, .11), (leg * .89, .155), (leg * .98, .20), (leg * .94, .25), (leg * 1.07, .33), (leg * 1.14, .385)], 14), at, grad(mix(col, BLACK, .32), col, .04, .3), angle=70, **kw)
        b.add(lathe([(leg * 1.08, .345), (leg * 1.26, .352), (leg * 1.31, .385), (leg * 1.25, .43), (leg * 1.08, .425)], 14), at, mix(col, WHITE, .15), angle=50, **kw)
        b.add(lathe([(leg * .95, -.018), (leg * 1.07, -.012), (leg * 1.07, .014), (leg * .95, .02)], 14, cap=False), at @ T(0, 0, .205), dark, **kw)
        b.add(box(.05, .022, .05, .008), at @ T(.01 * k, leg * 1.07, .182), GOLD, "armor", "shin_" + s)
        foot = ball(leg * .98, leg * 1.62, leg * 1.05, 14, 9)
        for v in foot.verts:
            f = v.co.y / (leg * 1.62)
            v.co = Vector((v.co.x * (1 + .10 * max(0, f) - .08 * max(0, -f)), v.co.y, max(-leg * .42, v.co.z * (1 - .30 * max(0, f)))))
        b.add(foot, T(hip * .76 * k, .085, .035 + leg * .42), lambda p, n: mix(col, BLACK, .30) if p.y > .085 + leg * .85 else col, angle=70, **kw)
        b.add(plate([(leg * 1.05 * math.cos(a) * (1 + .10 * math.sin(a)), -leg * 1.70 * math.sin(a)) for a in (math.tau * i / 14 for i in range(14))], .042, .008), T(hip * .76 * k, .085, .021) @ R('X', 90), mix(col, BLACK, .7), **kw)

    def slim_boot(self, s, k, leg, hip, col, dark, at):
        """A shaft that follows the calf and a foot of its own, which rolls over the ground."""
        b, kw = self.b, dict(mat="leather", bone="shin_" + s)
        ankle = lambda p: {"foot_" + s: 1 - smooth(.07, .17, p.z), "shin_" + s: smooth(.07, .17, p.z)}
        b.add(lathe([(leg * .66, .055), (leg * .70, .11), (leg * .70, .16), (leg * .80, .23), (leg * .93, .31), (leg * .98, .385)], 14), at, grad(mix(col, BLACK, .32), col, .04, .3), mat="leather", bone=ankle, angle=70)
        b.add(lathe([(leg * .95, .350), (leg * 1.10, .356), (leg * 1.14, .385), (leg * 1.10, .425), (leg * .95, .420)], 14), at, mix(col, WHITE, .15), angle=50, **kw)
        b.add(lathe([(leg * .72, -.016), (leg * .84, -.010), (leg * .84, .012), (leg * .72, .018)], 14, cap=False), at @ T(0, 0, .175), dark, **kw)
        b.add(box(.045, .020, .045, .008), at @ T(.01 * k, leg * .84, .175), GOLD, "armor", "shin_" + s)
        foot = ball(leg * .80, leg * 1.52, leg * .92, 14, 9)
        for v in foot.verts:
            f = v.co.y / (leg * 1.52)
            v.co = Vector((v.co.x * (1 + .16 * max(0, f) - .10 * max(0, -f)), v.co.y, max(-leg * .38, v.co.z * (1 - .42 * max(0, f)))))
        kw["bone"] = "foot_" + s
        b.add(foot, T(hip * .77 * k, .085, .030 + leg * .38) @ R('Z', -7 * k), lambda p, n: mix(col, BLACK, .30) if p.y > .085 + leg * .80 else col, angle=70, **kw)
        b.add(plate([(leg * .86 * math.cos(a) * (1 + .16 * math.sin(a)), -leg * 1.60 * math.sin(a)) for a in (math.tau * i / 14 for i in range(14))], .040, .008), T(hip * .77 * k, .085, .020) @ R('Z', -7 * k) @ R('X', 90), mix(col, BLACK, .7), **kw)

    def _sided(self, a, b, s="r"):
        return near(self.B, [a + "_" + s, b + "_" + s], 7)

    def face(self):
        """A sculpted head from one dense surface; eyes, lids, brows, lips, ears and beard sit on it."""
        b, r, c = self.b, self.hr, self.c
        z = self.hz = 1.62 + r * .86
        f = dict(brow=1, jaw=1, nose=1, nose_w=1, cheek=1, chin=1, eye=1, lid=27, low=36, anger=0, smile=.25, brow_w=1, lash=1, lips=.45, teeth=0)
        f.update(c.get("face", {}))
        skin, hair, beard = c["skin"], c["hair"], c.get("beard")
        origin, warm, deep = Vector((0, 0, z)), mix(skin, BLUSH, .42), mix(skin, hexc("#4a2030"), .35)

        def relief(x, q):
            t = max(0, min(1, (.24 - q) / .42))
            v = .07 * f["brow"] * gauss(q - .31, .10) * math.exp(-(abs(x) / .62) ** 4)
            v -= .13 * gauss(abs(x) - .385, .19) * gauss(q - .07, .17)
            v += f["nose"] * (.05 + .20 * t ** 1.4) * gauss(x, (.075 + .055 * t) * f["nose_w"]) * smooth(-.31, -.20, q) * smooth(.36, .16, q)
            v += .07 * f["nose"] * gauss(abs(x) - .115 * f["nose_w"], .06) * gauss(q + .20, .06)
            v += .06 * f["cheek"] * gauss(abs(x) - .47, .20) * gauss(q + .17, .17)
            v += .06 * gauss(x, .32) * gauss(q + .47, .17) - .035 * gauss(x, .22) * gauss(q + .61, .05)
            return v + .10 * f["chin"] * gauss(x, .20) * gauss(q + .74, .12)

        def skull(az, el):
            x, y, q = math.sin(az) * math.cos(el), math.cos(az) * math.cos(el), math.sin(el)
            wide = 1 + .13 * f["jaw"] * gauss(q + .52, .30) - .05 * gauss(abs(x) - .9, .25) * gauss(q - .35, .25)
            p = Vector((x * .90 * wide, y * .93 * (1 + .06 * gauss(q + .55, .3)), q))
            if y > 0:
                p.y += relief(x, q) * smooth(0, .35, y)
            return p * r + origin

        def front(x, q, out=0.0):
            y = math.sqrt(max(0, 1 - x * x - q * q))
            return skull(math.atan2(x, y), math.asin(q)) + Vector((x * .6, y, q * .3)).normalized() * out * r
        self.front = front

        def around(turn, q, out=0.0):
            """The skin `turn` degrees around the head from the nose, q head radii above its middle."""
            a, c = math.radians(turn), math.sqrt(1 - q * q)
            return skull(a, math.asin(q)) + Vector((math.sin(a) * c, math.cos(a) * c, q * .3)).normalized() * out * r
        self.around = around

        def tone(p, n):
            d = (p - origin) / r
            x, q = abs(d.x) / .9, d.z
            col = skin
            if d.y > 0:
                col = mix(col, warm, min(1, .6 * gauss(x - .5, .2) * gauss(q + .2, .16) + .6 * gauss(x, .14) * gauss(q + .17, .09)))
                col = mix(col, deep, .55 * gauss(x - .385, .2) * gauss(q - .08, .15))
            if beard:
                edge = -.36 + .42 * max(0, x - .35)
                lip = gauss(x, .22) * gauss(q + .48, .07)
                col = mix(col, mix(beard["col"], BLACK, .35), beard.get("cover", 1.0) * smooth(edge + .05, edge - .06, q) * (1 - lip) * smooth(-.25, .05, d.y))
            return col
        bm, U, V = bmesh.new(), 46, 32
        rows = []
        for i in range(1, V):
            a = math.pi * (i / V - .5)
            el = a - .20 * math.sin(2 * a)
            rows.append([bm.verts.new(skull(u - .56 * math.sin(u), el)) for u in (math.tau * k / U - math.pi for k in range(U))])
        for lo, hi in zip(rows, rows[1:]):
            for k in range(U):
                bm.faces.new((lo[k], hi[k], hi[(k + 1) % U], lo[(k + 1) % U]))
        bm.faces.new(rows[0])
        bm.faces.new(rows[-1])
        bmesh.ops.recalc_face_normals(bm, faces=bm.faces[:])
        b.add(bm, None, tone, "skin", "head", angle=180, ao=.45)

        R0, iris, line = .205 * r * f["eye"], c.get("eyes", hexc("#4a2a18")), mix(hair, BLACK, .72)
        for k in (-1, 1):
            E = T(.350 * r * k, .640 * r, z + .07 * r) @ R('Z', -7 * k)
            kw = dict(bone="head", angle=180, ao=.25)
            b.add(ball(R0, R0, R0, 14, 9), E, lambda p, n: mix(hexc("#f3efe9"), hexc("#b9a9a6"), smooth(.02, .16, (p.z - z) / r)), "leather", **kw)
            b.add(dome(R0 * 1.012, 37), E, mix(iris, BLACK, .72), "leather", **kw)
            b.add(dome(R0 * 1.024, 32), E, lambda p, n: mix(mix(iris, WHITE, .35), mix(iris, BLACK, .45), smooth(-.02, .15, (p.z - z) / r)), "leather", **kw)
            b.add(dome(R0 * 1.036, 15), E, hexc("#0b0a10"), "leather", **kw)
            b.add(dome(R0 * 1.050, 7.5, 8, 1), E @ R('Z', -13) @ R('X', 15), WHITE, "glow", "head")
            tilt = 9 * f["anger"] * k
            for el, sign in ((f["lid"], 1), (-f["low"], -1)):
                lid = ball(R0 * 1.12, R0 * 1.12, R0 * 1.12, 14, 10)
                a = math.radians(el)
                bmesh.ops.bisect_plane(lid, geom=lid.verts[:] + lid.edges[:] + lid.faces[:], plane_co=(0, 0, 0), plane_no=(0, -math.sin(a) * sign, math.cos(a) * sign), clear_inner=True)
                F = E @ R('Y', tilt if sign > 0 else 0)
                b.add(lid, F, mix(skin, BLUSH, .22), "skin", "head", angle=180, ao=.3)
                D, arc = Vector((0, math.cos(a), math.sin(a))), []
                for i in range(7):
                    g = math.radians(-84 + 28 * i)
                    arc.append(Vector((math.sin(g) * k, 0, 0)) * R0 * 1.09 + D * math.cos(g) * R0 * 1.09)
                if sign > 0:
                    arc.append(arc[-1] + Vector((.05 * k, -.02, .02 + .02 * f["lash"])) * r * f["lash"])
                    b.add(limb(arc, [v * r * f["lash"] for v in (.008, .016, .021, .024, .026, .026, .022, .005)], 5, 10), F, line, "hair", "head", angle=80, ao=.2)
                else:
                    b.add(limb(arc, [.012 * r] * 7, 5, 7), F, mix(skin, BLUSH, .45), "skin", "head", angle=80, ao=.2)
            q, w = .33 - .075 * f["anger"], f["brow_w"]
            for j in range(3):
                o = .035 * (j - 1)
                b.add(limb([front(k * (.12 + .05 * j), q + o * .6, .035), front(k * .36, .415 + .02 * f["anger"] + o * .5, .045), front(k * (.58 + .05 * j), .345 + .03 * f["anger"] + o * .3, .025)],
                           [v * r * w for v in (.036, .046, .010)], 6, 6, flat=.6, ref=(0, 1, 0)), None, mix(hair, BLACK, .15 + .08 * j), "hair", "head", angle=80, ao=.4)
            M = T(.885 * r * k, -.03 * r, z - .02 * r) @ R('Z', 24 * k) @ R('Y', -8 * k)
            b.add(ball(r * .085, r * .165, r * .25, 10, 8), M, lambda p, n: mix(skin, BLUSH, .25), "skin", "head", angle=180, ao=.5)
            b.add(ball(r * .055, r * .105, r * .165, 8, 6), M @ T(.052 * r * k, .025 * r, .01 * r), mix(skin, hexc("#7a2f22"), .55), "skin", "head", angle=180, ao=.3)
        if f["lips"] > 0:
            lip, up = mix(skin, hexc("#b03a3a"), f["lips"]), .10 * f["smile"]
            b.add(limb([front(x, q + up * abs(x) * 3, .012) for x, q in ((-.23, -.468), (-.10, -.425), (0, -.440), (.10, -.425), (.23, -.468))], [v * r for v in (.010, .036, .030, .036, .010)], 6, 10, flat=.8, ref=(0, 1, 0)), None, mix(lip, BLACK, .12), "leather", "head", angle=80, ao=.3)
            b.add(limb([front(x, q + up * abs(x) * 3, .010) for x, q in ((-.19, -.485 - .02 * f["teeth"]), (0, -.525 - .05 * f["teeth"]), (.19, -.485 - .02 * f["teeth"]))], [v * r for v in (.010, .048, .010)], 6, 8, flat=.8, ref=(0, 1, 0)), None, lip, "leather", "head", angle=80, ao=.3)
            b.add(limb([front(x, q + up * abs(x) * 3, .040) for x, q in ((-.26, -.470), (0, -.480), (.26, -.470))], [v * r for v in (.006, .013, .006)], 5, 8), None, hexc("#4a1a1c"), "skin", "head", ao=.2)
            if f["teeth"]:
                b.add(limb([front(x, q + up * abs(x) * 3, .030) for x, q in ((-.20, -.478), (0, -.496), (.20, -.478))], [v * r * f["teeth"] for v in (.012, .036, .012)], 6, 8, flat=.6, ref=(0, 1, 0)), None, hexc("#f2efe8"), "leather", "head", angle=80, ao=.1)
        if beard:
            self.beard(**beard)

    def lock(self, way, width, col, tipc=None, ref=(0, 1, 0), flat=.55, segs=8, rings=8, bone="head"):
        """A thick lock of combed hair: broad where it grows, pointed at the end, soft all around."""
        a, d = Vector(way[0]), Vector(way[-1]) - Vector(way[0])
        l2, n = max(1e-6, d.length_squared), len(way)
        tipc = tipc or mix(col, WHITE, .10)
        rad = [width * (.80, 1.0, .92, .62)[min(3, int(i * 4 / (n - 1)))] for i in range(n - 1)] + [width * .05]
        self.b.add(limb(way, rad, segs, rings, flat=flat, ref=ref), None, lambda p, n: mix(mix(col, BLACK, .24), tipc, smooth(0, 1, (p - a).dot(d) / l2)), "hair", bone, angle=180, jitter=.03, ao=.7)

    def comb(self, items, col=None, tipc=None, flat=.55):
        """Locks on the skull: (x, y, z of the root; the way it goes; how it bends on the way; width), all in head radii."""
        r, col = self.hr, col or self.c["hair"]
        for x, y, q, dx, dy, dz, bx, by, bz, w in items:
            root, d, bend = Vector((x, y, q)) * r + Vector((0, 0, self.hz)), Vector((dx, dy, dz)) * r, Vector((bx, by, bz)) * r
            out = Vector((x, y, q)).normalized()
            way = [root - out * .10 * r] + [root + d * t + bend * t * t for t in (.28, .60, .84, 1.0)]
            self.lock(way, w * r, col, tipc, ref=out, flat=flat)

    def full_beard(self, col, length=.5, moustache=1.0, chin_only=False, clumps=7, wide=1.0, point=.62):
        """One combed mass with grooves that ends in points, and a moustache of two locks."""
        r = self.hr
        reach = 30 if chin_only else 97
        def fn(u, v):
            k = 2 * u - 1
            turn = reach * k
            a, x = abs(turn), abs(math.sin(math.radians(turn)))
            top = -.63 + .30 * smooth(8, 26, a) + .56 * smooth(48, 84, a) ** 1.3  # Under the lip, over the cheek, up to the hair in front of the ears.
            low = -.80 + .34 * smooth(22, 92, a)
            groove = math.cos(k * clumps * math.pi)
            hang = r * length * (1 - .80 * smooth(0, 78, a)) * (.84 + .16 * groove)
            dive = .050 * smooth(88, 97, a)
            thick = .050 * max(1, wide) * (1 - .30 * smooth(45, 85, a)) + .110 * math.exp(-(x / .42) ** 2) * wide
            if v < .5:
                f = v / .5
                return self.around(turn, top + (low - top) * f, thick * smooth(0, .6, f) + .022 * groove * f - dive - .012 * (1 - f))
            f = (v - .5) / .5
            root = self.around(turn, low, thick + .022 * groove - dive)
            taper = 1 - point * f ** 1.2
            back = max(0, math.cos(math.radians(turn)))
            return Vector((root.x * taper, root.y - (r * .16 * f * f + r * .05 * f) * back, root.z - hang * f)) + Vector((0, .034 * r * groove * (1 - .6 * f) * back, 0))
        dark, light = mix(col, BLACK, .30), mix(col, WHITE, .08)
        low_z = self.hz - r * (.80 + length)
        self.b.add(sheet(fn, clumps * 6 + (0 if chin_only else 6), 12, .045 * r), None, lambda p, n: mix(light, dark, smooth(self.hz - .55 * r, low_z, p.z)), "hair", "head", angle=180, ao=.55)
        if moustache:
            for k in (-1, 1):
                way = [self.front(.00 * k, -.335, .05), self.front(.16 * k, -.345, .11), self.front(.32 * k, -.415, .11), self.front(.45 * k, -.52, .08), self.front(.52 * k, -.60, .10)]
                self.lock(way, .098 * r * moustache, mix(col, WHITE, .06), mix(col, WHITE, .10), ref=(0, 1, .2), flat=.72)

    def scalp(self, cap=1.055, front=.36, side=-.42, col=None, grooves=.012):
        """Hair cut short: follows the skull down to the ears and the neck."""
        b, r, z, h = self.b, self.hr, self.hz, col or self.c["hair"]
        tmp = ball(r * .905 * cap, r * .945 * cap, r * cap, 40, 26)
        for v in tmp.verts:
            a = math.atan2(v.co.x, v.co.y)
            v.co *= 1 + grooves * math.sin(a * 13 + 5 * v.co.z / r)
        # The hairline: across the forehead, down in front of the ears, straight over the neck.
        def line(v):
            x, y = abs(v.co.x) / r, v.co.y / r
            return front - (front - side) * smooth(.30, -.02, y) - .10 * smooth(.45, .75, x) * smooth(-.1, .4, y)
        bmesh.ops.delete(tmp, geom=[f for f in tmp.faces if max(v.co.z / r - line(v) for v in f.verts) < -.24], context='FACES')
        for v in tmp.verts:  # Below the line it dives under the skin, so the edge is as soft as the skull is round.
            v.co *= 1 - .16 * smooth(.02, -.16, v.co.z / r - line(v))
        b.add(tmp, T(0, -.008 * r, z), grad(mix(h, BLACK, .34), mix(h, BLACK, .06), z - r * .4, z + r), "hair", "head", angle=180, ao=.6)

    def strand(self, way, width, col, tipc=None, ref=(0, 1, 0), flat=.6, segs=6, rings=6, bone="head"):
        a, d = Vector(way[0]), Vector(way[-1]) - Vector(way[0])
        l2 = max(1e-6, d.length_squared)
        tipc = tipc or mix(col, WHITE, .22)
        n = len(way)
        rad = [width * (.62, 1.0, .86, .55)[min(3, int(i * 4 / n))] for i in range(n - 1)] + [width * .08]
        self.b.add(limb(way, rad, segs, rings, flat=flat, ref=ref), None, lambda p, n: mix(mix(col, BLACK, .30), tipc, max(0, min(1, (p - a).dot(d) / l2))), "hair", bone, angle=80, jitter=.07, ao=.8)

    def beard(self, col, length=.5, width=.15, n=9, moustache=1.0, curl=0.0, cover=1.0, chin_only=False):
        r, rnd = self.hr, random.Random(len(self.name) * 7)
        for layer, (span, count, L) in enumerate(((.80, n + 2, length), (.52, n, length * .82), (.26, max(3, n // 2), length * .7))):
            if chin_only and layer == 0:
                continue
            for i in range(count):
                a = -1 + 2 * i / max(1, count - 1)
                x = span * a
                q = (-.72 + .56 * abs(a) ** 1.6, -.64 + .16 * abs(a), -.60)[layer]
                p, out = self.front(x, q, .01), Vector((x * .55, 1, -.25)).normalized()
                l = r * L * (1 - .42 * abs(a)) * rnd.uniform(.88, 1.12)
                inward = Vector((-p.x * .45, 0, 0))
                way = [p - out * .05 * r, p + out * (.055 + .02 * layer) * r + Vector((0, 0, -.30 * l)), p + out * (.06 + .03 * layer) * r + inward * .45 + Vector((0, 0, -.68 * l)), p + out * (.02 + curl) * r + inward + Vector((0, 0, -l))]
                self.strand(way, width * r * (1.05 - .25 * abs(a)), col, ref=out, flat=.7)
        if moustache:
            for k in (-1, 1):
                for j in range(2):
                    way = [self.front(.02 * k, -.335 - .02 * j, .03), self.front(.17 * k, -.36 - .05 * j, .075), self.front(.33 * k, -.44 - .06 * j, .06), self.front((.46 - .05 * j) * k, -.50 - .08 * j + curl * 2.2, .05)]
                    self.strand(way, .082 * r * moustache * (1 - .2 * j), mix(col, WHITE, .10), ref=(0, 1, 0), flat=.75)

    def hair(self, spikes=(), cap=1.07, back=.0, front=.25, split=3):
        """A combed cap, and for every (x, y, z, dx, dy, dz, width) a lock of three strands."""
        b, r, z, h = self.b, self.hr, self.hz, self.c["hair"]
        rnd = random.Random(len(self.name))
        tmp = ball(r * cap, r * cap, r * cap, 36, 14)
        for v in tmp.verts:
            a = math.atan2(v.co.x, v.co.y)
            v.co *= 1 + .020 * math.sin(a * 11 + 4 * v.co.z / r) * smooth(1.0, .75, abs(v.co.z) / (r * cap))
        bmesh.ops.bisect_plane(tmp, geom=tmp.verts[:] + tmp.edges[:] + tmp.faces[:], plane_co=(0, r * .12, r * front), plane_no=(0, .78, -.62), clear_outer=True)
        b.add(tmp, T(0, -r * .03, z + r * .05), grad(mix(h, BLACK, .42), mix(h, BLACK, .08), z - r * .5, z + r), "hair", "head", angle=60)
        for (x, y, zz, dx, dy, dz, w) in spikes:
            p = Vector((x, y, zz)) * r + Vector((0, 0, z))
            d, out = Vector((dx, dy, dz)) * r, Vector((x, y, zz + .001)).normalized()
            side = d.cross(out)
            side = side.normalized() if side.length > 1e-4 else Vector((1, 0, 0))
            for o, l, q in ((0, 1.0, .74), (-.62, .84, .52), (.62, .78, .50))[:split]:
                g = p + side * o * w * r - out * .06 * r
                e = d * l + side * o * w * r * .5 + Vector((rnd.uniform(-.05, .05), rnd.uniform(-.05, .05), rnd.uniform(-.05, .05))) * r
                self.strand([g, g + e * .38 + out * .10 * r, g + e * .74 + out * .07 * r, g + e], w * r * q, h, ref=out, flat=.62)

    def cape(self, col, trim, width=.62, length=1.15, col2=None):
        def fn(u, v):
            x = (u - .5) * width * (1 + .75 * v)
            return Vector((x, -.25 - .10 * v - .13 * math.cos((u - .5) * 3.0) - (.052 * math.sin(u * 21) + .018 * math.sin(u * 47 + 1)) * v ** .8, 1.5 - length * v + .012 * math.sin(u * 21)))
        wf = near(self.B, ["cape1", "cape2", "cape3", "cape4"] if self.people else ["cape1", "cape2"], 5)
        self.b.add(sheet(fn, 26, 12, .03), None, lambda p, n: mix(col2 or col, col, (p.z - .4)), "cloth", wf, angle=70)
        self.b.add(limb([fn(u / 20, .985) for u in range(21)], [.026] * 21, 5, 34), None, trim, "cloth", wf, angle=80)
        for u in (.012, .988):
            self.b.add(limb([fn(u, v / 8) for v in range(9)], [.017] * 9, 5, 10), None, trim, "cloth", wf, angle=80)

    def cuirass(self, profile, col, trim, sy=.8, bones=("spine", "chest"), segs=24):
        """Breastplate with a chest, a middle ridge and trimmed edges."""
        line = spline([(r, 0, z) for r, z in profile], [1] * len(profile), 11)
        t = lathe([(p.x, p.z) for p, _ in line], segs, 1, sy, cap=False)
        low, high, wide, wf = profile[0][1], profile[-1][1], max(r for r, _ in profile), near(self.B, list(bones))
        for v in t.verts:
            if v.co.y > 0:
                q, x = (v.co.z - low) / (high - low), v.co.x / wide
                v.co.y += .034 * gauss(abs(x) - .42, .26) * gauss(q - .62, .20) + .016 * gauss(x, .10) * smooth(1, .7, q) - .012 * gauss(q - .28, .06) * gauss(x, .6)
        self.b.add(t, None, col, "armor", wf, angle=50)
        for r, z in (profile[0], profile[-1]):
            self.b.add(lathe([(r - .014, -.016), (r + .014, -.010), (r + .017, .010), (r - .010, .020)], segs, 1, sy, cap=False), T(0, 0, z), trim, "armor", wf, angle=50)

    def spaulder(self, r, col, trim, x=0, spike=0, lames=1, tilt=24, both=True):
        """A shoulder of plates that slide over each other, each with a thin bright edge."""
        for k in ((-1, 1) if both else (1,)):
            s = "r" if k > 0 else "l"
            M = T((self.sw + .035 + x) * k, 0, 1.455) @ R('Y', tilt * k)
            for i in range(lames, -1, -1):
                hang = (.40, .66, .86)[i]
                wf = lambda p, s=s, h=hang: {"arm_" + s: h, "chest": 1 - h}
                if i == 0:
                    prof = [(0, .60), (.30, .575), (.55, .48), (.72, .34), (.80, .20), (.84, .13)]
                else:
                    a, z = (0, .90, 1.0)[i], (0, .10, -.18)[i]
                    prof = [(a - .30, z + .11), (a - .15, z + .02), (a + .03, z - .12), (a + .14, z - .30)]
                shell = lathe([(max(1e-4, q * r), h * r) for q, h in prof], 22, 1, 1.12, cap=False)
                for v in shell.verts:  # A ridge from the neck to the edge.
                    v.co *= 1 + .055 * gauss(math.atan2(v.co.y, v.co.x * k), .16)
                self.b.add(shell, M, grad(mix(col, BLACK, .30 + .06 * i), mix(col, WHITE, .06), 1.455 - r * .5, 1.455 + r * .7), "armor", wf, angle=48)
                edge = prof[-1]
                ring = [(math.cos(math.tau * j / 22) * (edge[0] * r + .008), math.sin(math.tau * j / 22) * (edge[0] * r + .008) * 1.12) for j in range(23)]
                self.b.add(limb([(px * (1 + .055 * gauss(math.atan2(py, px * k), .16)), py, edge[1] * r) for px, py in ring], [.021 * (r / .235) ** .8] * 23, 6, 44), M, trim, "armor", wf, angle=60)
            for i in range(spike):
                a = (i - (spike - 1) / 2) * 44
                wf = lambda p, s=s: {"arm_" + s: .42, "chest": .58}
                self.b.add(lathe([(r * .25, 0), (r * .27, r * .05), (r * .17, r * .12), (r * .10, r * .55), (0, r * 1.02)], 10), M @ R('X', a) @ R('Y', 12 * k) @ T(0, 0, r * .54), trim, "armor", wf, angle=40)

    def greaves(self, col, trim, knee=True, size=1.0):
        """Plates over the shins and the knees."""
        leg, hip = self.legr * size, self.hipr
        arch = lambda a: .110 * smooth(-.35, .75, math.cos(a))
        for s, k in (("r", 1), ("l", -1)):
            at = T(hip * .75 * k, .004, 0)
            t = lathe([(leg * .86, .115), (leg * .94, .17), (leg * 1.12, .29), (leg * 1.20, .37), (leg * 1.18, .432)], 18, 1, 1.0, cap=False)
            for v in t.verts:
                v.co.z += arch(math.atan2(v.co.x, v.co.y)) * (1 - smooth(.12, .30, v.co.z))
                v.co.y += leg * .16 * gauss(math.atan2(v.co.x, v.co.y), .30)
            self.b.add(t, at, grad(mix(col, BLACK, .30), col, .10, .40), "armor", "shin_" + s, angle=48, ao=.45)
            for z, q in ((.115, .87), (.432, 1.19)):
                ring = [(math.sin(math.tau * j / 18) * leg * q, math.cos(math.tau * j / 18) * leg * q + leg * .16 * gauss(math.atan2(math.sin(math.tau * j / 18), math.cos(math.tau * j / 18)), .30), z + (arch(math.tau * j / 18) if z < .2 else 0)) for j in range(19)]
                self.b.add(limb(ring, [.015] * 19, 6, 36), at, trim, "armor", "shin_" + s, angle=60)
            if knee:
                cap = ball(leg * .60, leg * .42, leg * .72, 14, 9)
                for v in cap.verts:
                    v.co.y += leg * .16 * gauss(v.co.x, leg * .16) * (v.co.y > 0)
                K = T(hip * .72 * k, .035 + leg * .72, .485)
                w = {"thigh_" + s: .5, "shin_" + s: .5}
                self.b.add(cap, K, col, "armor", lambda p, w=w: w, angle=60, ao=.45)
                self.b.add(limb([(math.sin(math.tau * j / 14) * leg * .62, -.004, math.cos(math.tau * j / 14) * leg * .74) for j in range(15)], [.014] * 15, 6, 28), K, trim, "armor", lambda p, w=w: w, angle=60)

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

    @staticmethod
    def hang(top, drop=.25, most=.8):
        """Weights of something that hangs from the belt in front of the legs: they push it as they move."""
        def weights(p):
            f, r = most * smooth(top, top - drop, p.z), smooth(-.10, .10, p.x)
            return {"hips": 1 - f, "thigh_r": f * r, "thigh_l": f * (1 - r)}
        return weights

    def in_hand(self, s="r"):
        k = 1 if s == "r" else -1
        return T(self.wrist[0] * k, self.wrist[1] + .05, self.wrist[2] - .1)

    # --- animation ---
    def grow_up(self):
        """From a doll to a hero: longer legs, a smaller head, a waist. Moves every part together with the bones it hangs on."""
        up, head, longer = self.LEGS, self.HEAD, self.arms_longer
        nape, waist = Vector((0, 0, 1.55)), 1 - self.WAIST
        def lower(p):
            z = p.z + up * max(0, min(1, (p.z - .10) / .74))
            q = 1 - (1 - waist) * gauss(p.z - 1.04, .13)
            return Vector((p.x * q, p.y * q, z))
        def trunk(p):
            q = 1 - (1 - waist) * gauss(p.z - 1.04, .13)
            return Vector((p.x * q, p.y * q, p.z + up))
        def arm(p):
            return Vector((p.x, p.y, p.z + up - longer * max(0, min(1, (1.42 - p.z) / .56))))
        ways = {"head": lambda p: nape + (p - nape) * head + Vector((0, 0, up)), "arm": arm, "fore": arm, "hand": lambda p: Vector((p.x, p.y, p.z + up - longer)),
                "hips": lambda p: lower(p) if p.z < .84 else trunk(p), "thigh": lower, "shin": lower, "foot": lower, "spine": trunk, "chest": lambda p: Vector((p.x, p.y, p.z + up)),
                "cape": lambda p: Vector((p.x, p.y, p.z + up * (.30 + .70 * max(0, min(1, (p.z - .3) / 1.1))))), "orbit": lambda p: Vector((p.x, p.y, p.z + up * .6))}
        way = lambda bone: ways.get(bone.split("_")[0].rstrip("1234"), lambda p: p)
        self.old = dict(self.B)
        self.B = {n: (tuple(way(n)(Vector(h))), tuple(way(n)(Vector(t))), parent) for n, (h, t, parent) in self.B.items()}
        self.B["hips"] = ((0, 0, .84 + up), (0, 0, .98 + up), "root")
        self.wrist = tuple(way("hand_r")(Vector(self.wrist)))
        bm, dl, names = self.b.bm, self.b.dl, self.b.groups
        for v in bm.verts:
            w = v[dl]
            total = sum(w.values())
            if total > 0:
                src = v.co.copy()
                v.co = sum((way(names[g])(src) * k for g, k in w.items()), Vector()) / total
        bpy.context.view_layer.objects.active = self.arm
        bpy.ops.object.mode_set(mode='EDIT')
        for n, (h, t, _) in self.B.items():
            e = self.arm.data.edit_bones[n]
            e.head, e.tail = Vector(h), Vector(t)
        bpy.ops.object.mode_set(mode='OBJECT')

    LEGS, HEAD, WAIST = .16, .84, .06

    def loosen_feet(self):
        """Feet that were built as one piece with the leg get an ankle."""
        bm, dl = self.b.bm, self.b.dl
        self.old = dict(self.B)
        for s in "lr":
            shin, foot = self.b._gid("shin_" + s), self.b._gid("foot_" + s)
            for v in bm.verts:
                w = v[dl].get(shin, 0)
                k = 1 - smooth(.07, .17, v.co.z)
                if w > 0 and k > 0:
                    v[dl][foot] = v[dl].get(foot, 0) + w * k
                    v[dl][shin] = w * (1 - k)

    # --- standing on the ground ---
    @staticmethod
    def _turn(v):
        return R('Z', v[2]) @ R('Y', v[1]) @ R('X', v[0])

    def _placed(self, p, chain, B):
        """The matrix of the last bone of a chain in a pose."""
        M = Matrix()
        for n in chain:
            v = (tuple(p.get(n, ())) + (0,) * 6)[:6]
            h = Vector(B[n][0])
            M = M @ T(*(h + Vector(v[3:6]))) @ self._turn(v) @ T(*-h)
        return M

    def _soles(self, p, s, B, foot):
        chain = ["root", "hips", "thigh_" + s, "shin_" + s] + (["foot_" + s] if foot else [])
        M, x = self._placed(p, chain, B), B["foot_" + s][0][0]
        return [(M @ Vector((x, y, 0))).z for y in self.SOLE]

    def step_to(self, p, s, ball_y, ball_z, pitch):
        """Bends the leg so that the ball of the foot is at this place (metres in front of the body and above the ground)."""
        B = self.B
        H, K, A = (Vector(B[n + s][0]) for n in ("thigh_", "shin_", "foot_"))
        toe, a = Vector((0, self.BALL, 0)), math.radians(pitch)
        off = Vector((0, -toe.y * math.cos(a) - A.z * math.sin(a), -toe.y * math.sin(a) + A.z * math.cos(a)))
        goal = self._placed(p, ["root", "hips"], B).inverted() @ (Vector((A.x, ball_y, ball_z)) + off)
        ang = lambda v: math.atan2(v.y, -v.z)
        flat = lambda v: Vector((0, v.y, v.z))
        u, v, d = flat(K - H), flat(A - K), flat(goal - H)
        l1, l2 = u.length, v.length
        far = max(abs(l1 - l2) + .02, min((l1 + l2) * .998, d.length))
        way = ang(d)
        thigh = way + math.acos(max(-1, min(1, (l1 * l1 + far * far - l2 * l2) / (2 * l1 * far))))
        knee = Vector((0, math.sin(thigh) * l1, -math.cos(thigh) * l1))
        shin = ang(Vector((0, math.sin(way) * far, -math.cos(way) * far)) - knee)
        rx, sx = math.degrees(thigh - ang(u)), math.degrees(shin - ang(v))
        old = tuple(p.get("thigh_" + s, (0, 0, 0)))
        p["thigh_" + s], p["shin_" + s] = (rx, old[1], old[2]), (sx - rx, 0, 0)
        p["foot_" + s] = (pitch - sx - (tuple(p.get("hips", ())) + (0,))[0], 0, 0)

    def ground(self, p):
        """Poses were drawn on short legs with stiff ankles: puts the soles flat and the body as high as it was meant to be."""
        tilt = abs((tuple(p.get("root", ())) + (0,))[0])
        hold = 1 - smooth(0, 25, tilt)
        old = {s: self._soles(p, s, self.old, False) for s in "lr"}
        rise = min(max(0, min(v) - .05) for v in old.values())
        for s in "lr":
            lean = sum((tuple(p.get(n, ())) + (0,))[0] for n in ("hips", "thigh_" + s, "shin_" + s))
            near_ground = smooth(.42, .06, sum(old[s]) / 2 - rise)
            p["foot_" + s] = (max(-38, min(34, -lean)) * (near_ground + .35 * (1 - near_ground)), 0, 0)
        low = min(min(self._soles(p, s, self.B, True)) for s in "lr")
        v = (tuple(p.get("hips", ())) + (0,) * 6)[:6]
        p["hips"] = v[:5] + (v[5] + (rise * 1.15 - low) * hold,)
        return p

    # A run. Ball of the foot: the first contact and the last (metres before and behind the hip), the share of the time on the
    # ground, seconds for both steps, how low the hips are, how much they bounce, how far the body leans, turns and sways.
    STEP = dict(front=.44, back=-.42, stand=.36, time=.74, low=.105, bounce=.034, lean=8, twist=1.0, sway=.024, lift=.34, kick=.24, swing=1.0, level=.9, roll=1.0)

    def stride(self, t, st, ar):
        g = {**self.STEP, **self.gait_style}
        a, tw = t * math.tau, g["twist"]
        c, s = math.cos(a), math.sin(a)
        mid = math.tau * g["stand"] / 2
        bob, roll = math.cos(2 * (a - mid)), math.cos(a - mid)
        p = {"hips": (-g["lean"] * .7, -3.5 * roll * tw, 9 * c * tw, g["sway"] * roll, 0, -g["low"] - g["bounce"] * bob),
             "spine": (-g["lean"], 2.5 * roll * tw, -8 * c * tw), "chest": (-g["lean"] * .45 + 2 * bob, 1.5 * roll * tw, -13 * c * tw), "head": (g["lean"] * 1.75 - 1.5 * math.cos(2 * (a - mid) - .7), 0, 11 * c * tw),
             "thigh_l": (0, -4, 0), "thigh_r": (0, 4, 0), "hand_r": st.get("hand_r", (0, 0, 0))}
        w = g["swing"]
        for side, k in (("r", 1), ("l", -1)):
            far = ar if side == "l" else ar * .85
            f = -k * math.cos(a - .12)
            still = (tuple(st["arm_" + side]) + (0,) * 3)[:3]
            bent = (tuple(st["fore_" + side]) + (0,) * 3)[:3]
            p["arm_" + side] = (still[0] * (1 - far * .7) + (40 * f - 6) * far * w + 9 * f * (1 - far), still[1] + (-14 * k - still[1]) * far, still[2] + 14 * k * max(0, f) * far)
            p["fore_" + side] = (bent[0] + (74 + 18 * -k * math.cos(a - .55) - bent[0]) * max(.25, far) + 3 * bob, bent[1], bent[2])
            if "hand_" + side in st:
                tilt = lambda pose: sum((tuple(pose.get(n, ())) + (0,))[0] for n in ("hips", "spine", "chest", "arm_" + side, "fore_" + side))
                p["hand_" + side] = (st["hand_" + side][0] + (tilt(st) - tilt(p)) * g["level"],) + tuple(st["hand_" + side][1:3])
            q = (t + (0 if side == "r" else .5)) % 1
            y, z, pitch = self._foot(q, g)
            self.step_to(p, side, y, z, pitch * g["roll"])
        for i in range(4):
            wave = math.sin(2 * a - 1.0 * i)
            p["cape%d" % (i + 1)] = ((-13, -9, -4, 3)[i] - (3, 5, 7, 9)[i] * wave, 0, (4, 5, 6, 7)[i] * math.sin(a - .8 * i))
        p["orbit"] = (0, 0, 360 * t)
        return p

    @staticmethod
    def _foot(q, g):
        """Where the ball of a foot is in a run, and how the foot is pitched; it lands at 0 and leaves the ground at `stand`."""
        front, back, n = g["front"], g["back"], g["stand"]
        speed = (back - front) / n
        if q < n:
            f = q / n
            return front + (back - front) * f, 0, 12 * (1 - smooth(0, .22, f)) - 46 * smooth(.50, 1.0, f) ** 1.3
        f = (q - n) / (1 - n)
        y = [(0, back, speed), (.20, back - .11, -.1), (.55, .04, 1.5), (.84, front + .075, .55), (1, front, speed)]
        z = [(0, 0, .55), (.26, g["kick"], .55), (.52, g["lift"] * .86, -.15), (.80, .135, -.85), (1, 0, -.62)]
        w = [(0, -46, -220), (.25, -86, -40), (.55, -48, 170), (.84, 12, 60), (1, 12, 0)]
        def at(keys):
            for (t0, a, va), (t1, b, vb) in zip(keys, keys[1:]):
                if f <= t1:
                    h, k = (t1 - t0), (f - t0) / (t1 - t0)
                    m = h * (1 - n)
                    return (2 * k ** 3 - 3 * k * k + 1) * a + (k ** 3 - 2 * k * k + k) * m * va + (3 * k * k - 2 * k ** 3) * b + (k ** 3 - k * k) * m * vb
        return at(y), max(0, at(z)), at(w)

    def breathe(self, t, st):
        """Standing: two breaths, the weight goes from one leg to the other, the feet stay where they are."""
        a = t * math.tau
        b1, slow = math.sin(2 * a), math.sin(a)
        p = {k: (tuple(v) + (0,) * 6)[:6] for k, v in st.items()}
        feet = {}
        base = self.ground({k: tuple(v) for k, v in p.items()})
        for s in "lr":
            M = self._placed(base, ["root", "hips", "thigh_" + s, "shin_" + s, "foot_" + s], self.B)
            ball_ = M @ Vector((self.B["foot_" + s][0][0], self.BALL, 0))
            feet[s] = (ball_.y, max(0, ball_.z))
        add = {"hips": (0, 1.6 * slow, 2.2 * slow, .020 * slow, 0, -.010 * (1 + b1)), "spine": (1.2 * b1, -1.2 * slow, -.8 * slow), "chest": (2.0 * math.sin(2 * a - .35), -.8 * slow, -1.4 * slow), "head": (-1.8 * math.sin(2 * a - .7), .5 * slow, 3.0 * math.sin(a - .6)),
               "arm_l": (2.4 * math.sin(2 * a - .6), 1.8 * b1, 0), "arm_r": (2.4 * math.sin(2 * a - .9), -1.8 * b1, 0), "fore_l": (2.5 * math.sin(2 * a - 1.0), 0, 0), "fore_r": (2.5 * math.sin(2 * a - 1.3), 0, 0),
               "cape1": (-1.5 * b1, 0, 1.5 * slow), "cape2": (-2 * math.sin(2 * a - .8), 0, 2 * math.sin(a - .5)), "cape3": (-3 * math.sin(2 * a - 1.6), 0, 2 * math.sin(a - 1)), "cape4": (-4 * math.sin(2 * a - 2.4), 0, 2 * math.sin(a - 1.5)), "orbit": (0, 0, 360 * t, 0, 0, .05 * b1)}
        p["hips"] = base["hips"]
        for k, v in add.items():
            p[k] = tuple(x + y for x, y in zip((tuple(p.get(k, ())) + (0,) * 6)[:6], v + (0,) * (6 - len(v))))
        for s in "lr":
            self.step_to(p, s, *feet[s], 0)
        return p

    # The body leads and the weapon arrives last: so much earlier, as a share of the clip, each part goes through a blow.
    LEAD = {"hips": .055, "thigh": .055, "shin": .055, "spine": .040, "chest": .022, "head": .012}

    def blow(self, keys):
        """Key poses of a blow: a wind-up that slows down, a strike that speeds up until it lands, and a swing that runs out."""
        ease = (lambda k: k * k * (3 - 2 * k), lambda k: k ** 2.1, lambda k: 1 - (1 - k) ** 2.3, lambda k: k * k * (3 - 2 * k))
        full = [(t, {n: (tuple(v) + (0,) * 6)[:6] for n, v in pose.items()}) for t, pose in keys]
        def at(n, t):
            for i, ((t0, a), (t1, b)) in enumerate(zip(full, full[1:])):
                if t <= t1 or i == len(full) - 2:
                    k = ease[i](max(0, min(1, (t - t0) / (t1 - t0))))
                    return tuple(x + (y - x) * k for x, y in zip(a.get(n, (0,) * 6), b.get(n, (0,) * 6)))
        names = set().union(*(pose for _, pose in full))
        def fn(t):
            early = lambda n: t + self.LEAD.get(n.split("_")[0], 0) * math.sin(math.pi * min(1, t)) ** .5
            return self.ground({n: at(n, min(1, early(n))) for n in names})
        return fn

    def animate(self, attack, attack2=None, idle=None, run_arms=1.0, cast=None):
        if self.people:
            self.grow_up()
        else:
            self.loosen_feet()
        st = {"arm_l": (12, 10, 0), "arm_r": (12, -10, 0), "fore_l": (38, 0, 0), "fore_r": (38, 0, 0), "thigh_l": (10, 6, 0), "thigh_r": (-4, -6, 0),
              "shin_l": (-14, 0, 0), "shin_r": (-10, 0, 0), "spine": (-5, 0, 0), "head": (4, 0, 0), "hips": (0, 0, 0, 0, 0, -.025), "cape1": (-4, 0, 0)}
        if self.people:  # Ready for a fight: one foot in front, the side of the weapon a little back.
            st.update({"hips": (0, 0, -12, .010, 0, -.035), "spine": (-5, 0, 6), "chest": (-2, 0, 5), "head": (5, 0, 5), "thigh_l": (12, 11, 5), "thigh_r": (-3, -12, -11), "shin_l": (-15, 0, 0), "shin_r": (-11, 0, 0)})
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
        def run_fn(t):
            return pets(self.stride(t, st, run_arms), .13 * abs(math.sin(t * math.tau + .6)), .1, 13 * math.sin(2 * t * math.tau))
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
            keys = [(0, pets(dict(st))), (.24, w), (.40, h), (.58, f), (1, pets(dict(st)))]
            return self.blow(keys)
        A = self.arm
        on_ground = lambda fn: lambda t: self.ground(dict(fn(t)))
        pace = {**self.STEP, **self.gait_style}["time"]
        add_action(A, "idle-loop", 4.6, lambda t: pets(self.breathe(t, st), .012 * math.sin(2 * t * math.tau), 0, 2 * math.cos(2 * t * math.tau)), step=3)
        walk = lambda t: self.gait(run_fn(t), t)
        add_action(A, "run-loop", pace, walk, step=1)
        add_action(A, "attack", 1.0, strike(*attack), step=1)
        add_action(A, "attack2", 1.0, strike(*(attack2 or attack)), step=1)
        up = cast or ({"arm_l": (40, 40, 0), "arm_r": (40, -40, 0), "fore_l": (100, 0, 0), "fore_r": (100, 0, 0), "spine": (-20, 0, 0), "hips": (0, 0, 0, 0, 0, -.12), "thigh_l": (30, 8, 0), "thigh_r": (26, -8, 0), "shin_l": (-52, 0, 0), "shin_r": (-52, 0, 0)},
                      {"arm_l": (135, 35, 0), "arm_r": (135, -35, 0), "fore_l": (18, 0, 0), "fore_r": (18, 0, 0), "spine": (12, 0, 0), "chest": (8, 0, 0), "head": (14, 0, 0), "hips": (0, 0, 0, 0, 0, .14), "thigh_l": (18, 6, 0), "shin_l": (-40, 0, 0)},
                      {"arm_l": (95, 30, 0), "arm_r": (95, -30, 0), "fore_l": (10, 0, 0), "fore_r": (10, 0, 0), "spine": (-14, 0, 0)})
        add_action(A, "cast", .8, strike(*up), step=1)
        def groove(base, moves):
            """Dance: every move swings one axis of a bone; "up" only outwards, "hop" twice per swing, "turn" goes round."""
            def fn(t):
                p = {k: list((tuple(v) + (0,) * 6)[:6]) for k, v in {**st, **base}.items()}
                for bone, axis, amp, freq, phase, *kind in moves:
                    w = math.sin(math.tau * (freq * t + phase))
                    w = {"up": max(0, w), "hop": abs(w), "turn": freq * t}.get(kind[0], w) if kind else w
                    p.setdefault(bone, [0] * 6)[axis] += amp * w
                return {k: tuple(v) for k, v in p.items()}
            return fn
        ult, (beat, base, moves) = ULTS[self.name], DANCES[self.name]
        add_action(A, "ult", 1.25, strike(*ult), step=1)
        add_action(A, "dance-loop", beat, on_ground(groove(base, moves)), step=2)
        fall = {"root": (84, 0, 0, 0, -.1, .16), "spine": (-6, 0, 0), "head": (-12, 0, 24), "arm_l": (30, 75, 0), "arm_r": (20, -80, 0), "fore_l": (20, 0, 0), "fore_r": (30, 0, 0), "thigh_l": (26, 10, 0), "shin_l": (-48, 0, 0), "thigh_r": (4, -10, 0), "shin_r": (-8, 0, 0)}
        hurt = {"hips": (0, 0, 0, 0, -.05, -.2), "spine": (22, 0, 10), "chest": (14, 0, 0), "head": (26, 0, 0), "arm_l": (-30, 45, 0), "arm_r": (-30, -45, 0), "thigh_l": (46, 5, 0), "shin_l": (-80, 0, 0), "thigh_r": (30, -5, 0), "shin_r": (-76, 0, 0), "root": (10, 0, 0)}
        for name, length, fn, step in self.more_clips(st, walk, strike):
            add_action(A, name, length, fn, step=step)
        for p in (fall, hurt):
            pets(p, 0, -.2, 0)
        add_action(A, "death", 1.2, on_ground(keyed([(0, pets(dict(st))), (.22, hurt), (.62, fall), (.72, {**fall, "root": (80, 0, 0, 0, -.1, .2)}), (.85, fall), (1, fall)])), step=2)

    def finish(self):
        self.b.shade(ao=.62, dist=.34, samples=22, edge=.4)
        ob = self.b.object(self.arm)
        self.arm.scale = (self.scale,) * 3
        export("champ_%s.glb" % self.name, True, uvs=True)


# --- Shared strike poses: (wind-up, contact, follow-through); contact lands at 40% of the clip ---
SLASH = ({"arm_r": (150, -30, 0), "fore_r": (50, 0, 0), "hand_r": (10, 0, 0), "chest": (8, 0, -34), "spine": (8, 0, -14), "arm_l": (40, 25, 0), "hips": (0, 0, -12, 0, -.08, 0)},
         {"arm_r": (62, 8, 38), "fore_r": (12, 0, 0), "hand_r": (-62, 0, 0), "chest": (-14, 0, 34), "spine": (-18, 0, 16), "arm_l": (-30, 30, 0), "hips": (0, 0, 10, 0, .24, -.1), "thigh_l": (44, 4, 0), "shin_l": (-44, 0, 0), "thigh_r": (-28, -4, 0), "cape1": (-40, 0, 0)},
         {"arm_r": (28, 14, 52), "fore_r": (20, 0, 0), "hand_r": (-70, 0, 0), "chest": (-16, 0, 44), "spine": (-18, 0, 18), "arm_l": (-34, 30, 0), "hips": (0, 0, 10, 0, .2, -.1), "thigh_l": (44, 4, 0), "shin_l": (-44, 0, 0), "thigh_r": (-28, -4, 0), "cape1": (-24, 0, 0)})
SWEEP = ({"arm_r": (70, -20, -70), "fore_r": (30, 0, 0), "hand_r": (-50, 0, 0), "chest": (0, 0, -52), "spine": (-6, 0, -22), "arm_l": (55, 10, 0), "hips": (0, 0, -14, 0, -.05, -.05)},
         {"arm_r": (84, 0, 34), "fore_r": (8, 0, 0), "hand_r": (-78, 0, 0), "chest": (-6, 0, 38), "spine": (-14, 0, 20), "arm_l": (-20, 50, 0), "hips": (0, 0, 12, 0, .2, -.08), "thigh_l": (40, 4, 0), "shin_l": (-40, 0, 0), "thigh_r": (-22, -4, 0), "cape1": (-36, 0, 14)},
         {"arm_r": (76, 0, 74), "fore_r": (24, 0, 0), "hand_r": (-70, 0, 0), "chest": (-6, 0, 58), "spine": (-12, 0, 24), "arm_l": (-24, 46, 0), "hips": (0, 0, 14, 0, .18, -.08), "thigh_l": (40, 4, 0), "shin_l": (-40, 0, 0), "thigh_r": (-22, -4, 0), "cape1": (-20, 0, 20)})


# --- Ultimates: (wind-up, contact, follow-through) like the strikes above ---
_LUNGE = {"thigh_l": (54, 4, 0), "shin_l": (-54, 0, 0), "thigh_r": (-30, -4, 0), "shin_r": (-14, 0, 0)}
_KNEEL = {"thigh_l": (84, 6, 0), "shin_l": (-88, 0, 0), "thigh_r": (6, -6, 0), "shin_r": (-92, 0, 0)}
_LEAP = {"thigh_l": (62, 8, 0), "shin_l": (-96, 0, 0), "thigh_r": (34, -8, 0), "shin_r": (-98, 0, 0)}
ULTS = {
    "erez": ({"arm_r": (172, -10, 0), "fore_r": (8, 0, 0), "hand_r": (-10, 0, 0), "arm_l": (56, 62, 0), "fore_l": (40, 0, 0), "spine": (14, 0, 0), "chest": (12, 0, -10), "head": (26, 0, 0), "hips": (0, 0, 0, 0, -.04, .05), "cape1": (-30, 0, 0)},
             {"arm_r": (52, 4, 16), "fore_r": (10, 0, 0), "hand_r": (-74, 0, 0), "arm_l": (-34, 46, 0), "fore_l": (30, 0, 0), "spine": (-30, 0, 8), "chest": (-14, 0, 18), "head": (30, 0, -10), "hips": (0, 0, 6, 0, .16, -.40), "cape1": (-58, 0, 0), **_KNEEL},
             {"arm_r": (46, 4, 18), "fore_r": (10, 0, 0), "hand_r": (-74, 0, 0), "arm_l": (-28, 50, 0), "fore_l": (30, 0, 0), "spine": (-24, 0, 6), "chest": (-10, 0, 14), "head": (30, 0, -8), "hips": (0, 0, 6, 0, .16, -.38), "cape1": (-30, 0, 0), **_KNEEL}),
    "stephen": ({"arm_r": (70, -30, 0), "fore_r": (70, 0, 0), "arm_l": (70, 30, 0), "fore_l": (90, 0, 0), "spine": (-16, 0, 0), "head": (-10, 0, 0), "hips": (0, 0, 0, 0, 0, -.16), "thigh_l": (40, 8, 0), "shin_l": (-66, 0, 0), "thigh_r": (36, -8, 0), "shin_r": (-64, 0, 0)},
                {"arm_r": (158, -38, 0), "fore_r": (6, 0, 0), "hand_r": (-10, 0, 0), "arm_l": (158, 52, 0), "fore_l": (6, 0, 0), "spine": (16, 0, 0), "chest": (14, 0, 0), "head": (28, 0, 0), "hips": (0, 0, 0, 0, 0, .34), "thigh_l": (22, 6, 0), "shin_l": (-60, 0, 0), "thigh_r": (-12, -4, 0), "shin_r": (-34, 0, 0), "cape1": (-24, 0, 0)},
                {"arm_r": (128, -62, 0), "fore_r": (10, 0, 0), "arm_l": (124, 74, 0), "fore_l": (10, 0, 0), "spine": (10, 0, 0), "chest": (10, 0, 0), "head": (18, 0, 0), "hips": (0, 0, 0, 0, 0, .20), "thigh_l": (14, 6, 0), "shin_l": (-40, 0, 0), "thigh_r": (-8, -4, 0), "shin_r": (-24, 0, 0)}),
    "amit": ({"arm_r": (150, -30, 0), "fore_r": (30, 0, 0), "spine": (16, 0, 0), "chest": (8, 0, -16), "head": (22, 0, 0), "hips": (0, 0, 0, 0, 0, .46), **_LEAP},
             {"arm_r": (26, -6, 0), "fore_r": (66, 0, 0), "spine": (18, 0, 6), "chest": (12, 0, 10), "head": (26, 0, 14), "hips": (-10, 0, 0, 0, .10, -.30), "thigh_l": (70, 22, 0), "shin_l": (-98, 0, 0), "thigh_r": (20, -26, 0), "shin_r": (-70, 0, 0)},
             {"arm_r": (70, -20, 0), "fore_r": (60, 0, 0), "spine": (22, 0, 4), "chest": (12, 0, 6), "head": (30, 0, 8), "hips": (-10, 0, 0, 0, .12, -.28), "thigh_l": (70, 22, 0), "shin_l": (-98, 0, 0), "thigh_r": (20, -26, 0), "shin_r": (-70, 0, 0)}),
    "nissim": ({"arm_l": (60, 50, 0), "fore_l": (60, 0, 0), "arm_r": (164, -14, 0), "fore_r": (26, 0, 0), "spine": (12, 0, 0), "chest": (8, 0, -14), "head": (18, 0, 0), "hips": (0, 0, 0, 0, -.05, .05), "cape1": (-20, 0, 0), "orbit": (0, 0, 120, 0, 0, .3)},
               {"arm_l": (-24, 50, 0), "fore_l": (40, 0, 0), "arm_r": (66, -4, 16), "fore_r": (4, 0, 0), "spine": (-20, 0, 8), "chest": (-10, 0, 24), "head": (12, 0, -14), "hips": (0, 0, 0, 0, .20, -.14), "cape1": (-46, 0, 0), "orbit": (0, 0, 300, 0, 0, -.2), **_LUNGE},
               {"arm_l": (-20, 50, 0), "fore_l": (40, 0, 0), "arm_r": (60, -4, 20), "fore_r": (8, 0, 0), "spine": (-16, 0, 8), "chest": (-8, 0, 24), "head": (12, 0, -14), "hips": (0, 0, 0, 0, .18, -.12), "cape1": (-24, 0, 0), "orbit": (0, 0, 330), **_LUNGE}),
    "rogo": ({"arm_l": (168, 22, 0), "arm_r": (168, -22, 0), "fore_l": (40, 0, 0), "fore_r": (40, 0, 0), "spine": (20, 0, 0), "chest": (10, 0, 0), "head": (20, 0, 0), "hips": (0, 0, 0, 0, 0, .50), **_LEAP},
             {"arm_l": (58, 8, 0), "arm_r": (58, -8, 0), "fore_l": (6, 0, 0), "fore_r": (6, 0, 0), "spine": (-42, 0, 0), "chest": (-14, 0, 0), "head": (40, 0, 0), "hips": (0, 0, 0, 0, .10, -.30), "thigh_l": (72, 18, 0), "shin_l": (-82, 0, 0), "thigh_r": (62, -20, 0), "shin_r": (-86, 0, 0)},
             {"arm_l": (52, 14, 0), "arm_r": (52, -14, 0), "fore_l": (10, 0, 0), "fore_r": (10, 0, 0), "spine": (-36, 0, 0), "chest": (-10, 0, 0), "head": (38, 0, 0), "hips": (0, 0, 0, 0, .10, -.26), "thigh_l": (66, 18, 0), "shin_l": (-76, 0, 0), "thigh_r": (56, -20, 0), "shin_r": (-80, 0, 0)}),
    "yakir": ({"arm_l": (110, 60, 0), "fore_l": (30, 0, 0), "arm_r": (40, -40, 0), "fore_r": (90, 0, 0), "root": (0, 0, -70), "spine": (6, 0, -16), "hips": (0, 0, 0, 0, 0, -.10), "thigh_l": (30, 8, 0), "shin_l": (-50, 0, 0), "thigh_r": (24, -8, 0), "shin_r": (-48, 0, 0)},
              {"arm_l": (96, -6, 0), "fore_l": (4, 0, 0), "arm_r": (100, 6, 0), "fore_r": (4, 0, 0), "root": (0, 0, 360), "spine": (-14, 0, 0), "head": (10, 0, 0), "hips": (0, 0, 0, 0, .14, -.06), **_LUNGE},
              {"arm_l": (120, 24, 0), "fore_l": (10, 0, 0), "arm_r": (120, -24, 0), "fore_r": (10, 0, 0), "root": (0, 0, 360), "spine": (4, 0, 0), "head": (16, 0, 0), "hips": (0, 0, 0, 0, .06, 0)}),
    "edgy": ({"arm_l": (70, 40, 0), "arm_r": (60, -50, 0), "fore_l": (60, 0, 0), "fore_r": (50, 0, 0), "root": (0, 0, -90), "spine": (-10, 0, 0), "hips": (0, 0, 0, 0, 0, -.14), "thigh_l": (36, 6, 0), "shin_l": (-60, 0, 0), "thigh_r": (32, -6, 0), "shin_r": (-58, 0, 0)},
             {"arm_l": (118, 22, 0), "arm_r": (150, -40, 0), "fore_l": (10, 0, 0), "fore_r": (6, 0, 0), "root": (0, 0, 360), "spine": (10, 0, 0), "chest": (10, 0, 0), "head": (20, 0, 0), "hips": (0, 0, 0, 0, 0, .36), "thigh_r": (44, 0, 0), "shin_r": (-96, 0, 0), "cape1": (-56, 0, 0)},
             {"arm_l": (96, 14, 0), "arm_r": (120, -60, 0), "fore_l": (16, 0, 0), "fore_r": (10, 0, 0), "root": (0, 0, 360), "spine": (6, 0, 0), "head": (12, 0, 0), "hips": (0, 0, 0, 0, 0, .10), "thigh_r": (22, 0, 0), "shin_r": (-44, 0, 0), "cape1": (-34, 0, 0)}),
}
# --- Victory dances: (seconds, pose, moves); a move is (bone, axis, amount, swings per loop, phase[, kind]) ---
ULTS["duckduck"] = ({"spine": (16, 0, 0), "chest": (20, 0, 0), "head": (14, 0, 0), "jaw": (-8, 0, 0), "arm_l": (-46, 62, 0), "arm_r": (-46, -62, 0), "fore_l": (30, 0, 0), "fore_r": (30, 0, 0), "hips": (0, 0, 0, 0, -.12, .04)},
                    {"spine": (-24, 0, 0), "chest": (-16, 0, 0), "head": (32, 0, 0), "jaw": (-44, 0, 0), "arm_l": (-70, 78, 0), "arm_r": (-70, -78, 0), "fore_l": (8, 0, 0), "fore_r": (8, 0, 0), "hips": (0, 0, 0, 0, .28, -.12), **_LUNGE},
                    {"spine": (-28, 0, 0), "chest": (-18, 0, 0), "head": (38, 0, 0), "jaw": (-50, 0, 0), "arm_l": (-76, 84, 0), "arm_r": (-76, -84, 0), "fore_l": (6, 0, 0), "fore_r": (6, 0, 0), "hips": (0, 0, 0, 0, .32, -.13), **_LUNGE})
_STEP = [("thigh_l", 0, 40, 2, 0, "up"), ("shin_l", 0, -62, 2, 0, "up"), ("thigh_r", 0, 40, 2, .5, "up"), ("shin_r", 0, -62, 2, .5, "up")]
DANCES = {
    "erez": (2.0, {"arm_r": (160, -18, 0), "fore_r": (24, 0, 0), "hand_r": (-24, 0, 0), "arm_l": (-8, 46, 0), "fore_l": (96, 0, 0), "head": (14, 0, 0)},
             [("arm_r", 0, 17, 4, 0), ("fore_r", 0, 16, 4, .1), ("hips", 5, .07, 2, 0, "hop"), ("hips", 2, 12, 2, 0), ("chest", 1, 6, 2, .1), ("cape1", 0, -14, 4, .2), ("pet_l", 5, .42, 1, 0, "hop"), ("pet_r", 5, .42, 1, .25, "hop"), ("pet_l", 2, 360, 1, 0, "turn"), ("pet_r", 2, -360, 1, 0, "turn")] + _STEP),
    "stephen": (2.4, {"arm_l": (128, 50, 0), "arm_r": (128, -50, 0), "fore_l": (16, 0, 0), "fore_r": (16, 0, 0), "head": (14, 0, 0)},
                [("root", 2, 360, 1, 0, "turn"), ("arm_l", 0, 30, 2, 0), ("arm_r", 0, 30, 2, .5), ("fore_l", 0, 26, 2, .15), ("fore_r", 0, 26, 2, .65), ("hips", 3, .07, 2, 0), ("hips", 1, 9, 2, 0), ("hips", 5, .06, 2, 0, "hop"), ("head", 1, 10, 2, .25)] + _STEP),
    "amit": (2.0, {"spine": (-12, 0, 0), "thigh_l": (22, 20, 0), "thigh_r": (6, -20, 0), "shin_l": (-34, 0, 0), "shin_r": (-20, 0, 0), "hips": (0, 0, 0, 0, 0, -.09)},
             [("head", 0, 30, 4, 0), ("spine", 0, 10, 4, .05), ("chest", 2, 8, 2, 0), ("fore_r", 0, 30, 8, 0), ("arm_r", 0, 10, 4, 0), ("root", 5, .20, 1, .0, "up"), ("hips", 2, 14, 1, .1), ("thigh_r", 0, 46, 1, 0, "up"), ("shin_r", 0, -40, 1, 0, "up")]),
    "nissim": (2.0, {"arm_l": (66, 24, 0), "fore_l": (62, 0, 0), "arm_r": (74, -26, 0), "fore_r": (44, 0, 10)},
               [("arm_l", 0, 24, 2, 0), ("hand_l", 0, -18, 2, 0), ("arm_r", 1, 16, 2, .25), ("arm_r", 0, 14, 2, .5), ("hips", 3, .09, 1, 0), ("hips", 1, 8, 1, 0), ("hips", 2, 14, 2, .1), ("hips", 5, .05, 2, 0, "hop"), ("head", 1, 11, 2, .25), ("cape1", 0, -12, 2, .2), ("orbit", 2, 360, 1, 0, "turn"), ("orbit", 5, .16, 1, 0)] + _STEP),
    "rogo": (2.0, {"arm_l": (52, 30, 0), "arm_r": (52, -30, 0), "fore_l": (92, 0, 0), "fore_r": (92, 0, 0), "spine": (-12, 0, 0), "hips": (0, 0, 0, 0, 0, -.10), "head": (14, 0, 0)},
             [("arm_l", 0, 34, 2, 0), ("arm_r", 0, 34, 2, .5), ("fore_l", 0, 26, 2, .1), ("fore_r", 0, 26, 2, .6), ("chest", 2, 12, 2, 0), ("hips", 5, .08, 2, 0, "hop"), ("head", 0, 12, 4, 0), ("thigh_l", 0, 58, 1, 0, "up"), ("shin_l", 0, -66, 1, 0, "up"), ("thigh_r", 0, 58, 1, .5, "up"), ("shin_r", 0, -66, 1, .5, "up"), ("thigh_l", 1, 14, 1, 0, "up"), ("thigh_r", 1, -14, 1, .5, "up")]),
    "yakir": (2.0, {"arm_l": (150, 26, 0), "fore_l": (24, 0, 0), "hand_l": (-60, 0, 0), "arm_r": (96, -34, 0), "fore_r": (18, 0, 0)},
              [("arm_r", 0, 58, 2, 0), ("arm_r", 1, 16, 2, .25), ("arm_l", 1, 12, 2, 0), ("hips", 2, 20, 2, 0), ("chest", 2, -14, 2, 0), ("hips", 3, .08, 2, .25), ("hips", 5, .06, 2, 0, "hop"), ("head", 1, 10, 2, .1)] + _STEP),
    "edgy": (2.4, {"arm_l": (72, 48, 0), "arm_r": (140, -44, 0), "fore_l": (30, 0, 0), "fore_r": (12, 0, 0), "head": (10, 0, 0), "cape1": (-34, 0, 0), "thigh_r": (26, -4, 0), "shin_r": (-66, 0, 0)},
             [("root", 2, 360, 1, 0, "turn"), ("hips", 5, .09, 1, 0, "hop"), ("arm_l", 0, 18, 1, 0), ("arm_r", 0, 18, 1, .25), ("chest", 1, 9, 1, 0), ("hips", 1, 6, 1, .1), ("head", 1, 9, 1, .3), ("cape1", 0, -10, 2, 0), ("shin_r", 0, 22, 1, 0)]),
}


# The Yemenite step: to the side, behind, to the side, with the arms up.
DANCES["duckduck"] = (2.0, {"arm_l": (104, -26, 14), "arm_r": (104, 26, -14), "fore_l": (58, 0, 0), "fore_r": (58, 0, 0), "head": (8, 0, 0)},
                      [("hips", 3, .14, 1, 0), ("hips", 5, .07, 2, 0, "hop"), ("hips", 1, 9, 1, 0), ("hand_l", 1, 28, 4, 0), ("hand_r", 1, 28, 4, .5), ("fore_l", 1, 18, 2, 0), ("fore_r", 1, 18, 2, 0), ("head", 2, 15, 2, .1),
                       ("chest", 2, 11, 2, 0), ("jaw", 0, -18, 4, 0, "up")] + _STEP)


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
    M, cr, dark = T(x, y, 0) @ S(s), hexc("#fff0dc"), mix(col, BLACK, .5)
    fur = dict(mat="hair", bone=bone, angle=80)
    def tuft(way, w, c0, c1, ref=(0, 0, 1)):
        a, d = M @ Vector(way[0]), (M @ Vector(way[-1])) - (M @ Vector(way[0]))
        b.add(limb(way, [w * .7, w, w * .75, w * .08], 6, 5, flat=.65, ref=ref), M, lambda p, n: mix(c0, c1, max(0, min(1, (p - a).dot(d) / d.length_squared))), **fur)
    b.add(ball(.13, .25, .14, 14, 10), M @ T(0, 0, .27), lambda p, n: mix(cr, col, (n.z + .7) * 1.2), **fur)
    b.add(ball(.128, .135, .118, 14, 10), M @ T(0, .27, .42), lambda p, n: mix(cr, col, smooth(-.5, -.05, n.z)), **fur)
    b.add(limb([(0, .35, .402), (0, .43, .385), (0, .495, .372)], [.066, .044, .026], 10, 5), M, lambda p, n: mix(cr, col, smooth(.1, .8, n.z)), **fur)
    b.add(ball(.022, .018, .018, 8, 6), M @ T(0, .515, .382), BLACK, "leather", bone)
    for k in (-1, 1):
        b.add(lathe([(.058, 0), (.040, .07), (0, .18)], 6, 1, .55), M @ T(.076 * k, .245, .495) @ R('Y', 16 * k), lambda p, n: mix(col, dark, smooth(.56 * s, .68 * s, p.z)), "hair", bone, angle=30)
        b.add(lathe([(.034, 0), (0, .115)], 5, 1, .4), M @ T(.076 * k, .268, .508) @ R('Y', 16 * k), cr, "hair", bone, angle=30)
        b.add(ball(.021, .014, .025, 8, 6), M @ T(.060 * k, .378, .452), BLACK, "leather", bone)
        b.add(ball(.006, .005, .006, 5, 4), M @ T(.065 * k, .392, .461), WHITE, "glow", bone)
        for i in range(2):
            tuft([(.09 * k, .27, .40 - .03 * i), (.135 * k, .255, .375 - .035 * i), (.165 * k, .225, .345 - .04 * i), (.175 * k, .195, .315 - .04 * i)], .036, col, cr)
        for yy in (.14, -.15):
            b.add(limb([(.075 * k, yy, .24), (.08 * k, yy - .01, .13), (.08 * k, yy + .015, .035)], [.054, .034, .032], 8, 5), M, lambda p, n: mix(dark, col, smooth(.10 * s, .22 * s, p.z)), **fur)
            b.add(ball(.036, .050, .026, 8, 5), M @ T(.08 * k, yy + .032, .024), dark, "hair", bone, angle=80)
    for i in range(3):
        tuft([(.05 * (i - 1), .20, .37), (.055 * (i - 1), .265, .31), (.045 * (i - 1), .27, .24), (.02 * (i - 1), .24, .18)], .050, cr, WHITE, ref=(0, 1, 0))
    for i, (dx, dz) in enumerate(((0, .05), (-.06, 0), (.06, 0), (-.03, -.05), (.03, -.05))):
        tuft([(0, -.20, .30), (dx * .8, -.36, .38 + dz * .6), (dx, -.50, .50 + dz), (dx * .3, -.58, .66 + dz)], .066, col, cr)


def erez():
    h = Hero("erez", 1.03, sw=.37, chest=.35, skin=hexc("#e0a67e"), hair=hexc("#3a2418"), top=hexc("#2450b8"), pants=hexc("#2b3350"), boots=hexc("#5b3a26"), gloves=LEATHER, eyes=hexc("#3f7fc4"), cuff=STEEL_D, collar=hexc("#1a3478"),
             face=dict(brow=1.25, jaw=1.35, chin=1.2, nose=1.05, lid=32, anger=.75, brow_w=1.35), )
    b = h.b
    h.scalp(front=.44)
    h.full_beard(hexc("#34211a"), length=.46, moustache=1.1)
    # Combed up from the forehead and back over the crown.
    h.comb([(x, .62 - .30 * x * x, .68 - .26 * x * x, x * .34, .16, .62, x * .10, -.62, -.04, .27) for x in (-.54, -.27, 0, .27, .54)]
           + [(x, .30, .88 - .34 * x * x, x * .30, -.12, .52, x * .10, -.56, -.16, .31) for x in (-.58, -.20, .20, .58)]
           + [(x, -.14, .92 - .34 * x * x, x * .22, -.42, .30, 0, -.24, -.40, .33) for x in (-.50, 0, .50)]
           + [(x, -.62, .62 - .30 * x * x, x * .06, -.32, -.06, 0, -.02, -.38, .33) for x in (-.42, 0, .42)], tipc=hexc("#553526"), flat=.50)
    h.cuirass([(.30, 1.04), (.345, 1.18), (.39, 1.36), (.35, 1.48), (.24, 1.53)], grad(STEEL_D, STEEL, 1.0, 1.45), GOLD)
    b.add(plate([(0, -.16), (.13, .05), (.07, .16), (-.07, .16), (-.13, .05)], .06, .02), T(0, .345, 1.33) @ R('X', -8), GOLD, "armor", "chest")
    # A blue scarf around the neck and the teeth of something large on a cord.
    b.add(limb([(math.sin(a) * .205, math.cos(a) * .165 - .01, 1.545 - .035 * math.cos(a)) for a in (math.tau * i / 16 for i in range(17))], [.062] * 17, 8, 48, [(.25, .3, .16), (.75, .3, .16)], 11, flat=.95), None, grad(hexc("#16307a"), hexc("#2e5cc8"), 1.47, 1.60), "cloth", "chest", angle=180)
    round_neck = lambda a, out=0: Vector((math.sin(a) * (.372 + out), math.cos(a) * (.352 + out) + .004, 1.490 - .050 * math.cos(a)))
    b.add(limb([round_neck(math.radians(-84 + 12 * i)) for i in range(15)], [.017] * 15, 7, 40), None, hexc("#4a2f20"), "leather", "chest", angle=80)
    for i in (-3, -2, -1, 1, 2, 3):
        a = math.radians(27 * i / abs(i) + 17 * (i - i / abs(i)))
        q, l = round_neck(a, .012), .125 + .075 * math.cos(a) ** 2
        h.lock([q + Vector((0, 0, .012)), q + Vector((math.sin(a) * .026, math.cos(a) * .026, -l * .5)), q + Vector((math.sin(a) * .010, math.cos(a) * .010, -l))], .047, hexc("#d9ccb2"), hexc("#fffaf0"), ref=(math.sin(a), math.cos(a), 0), flat=.8, rings=6, bone="chest")
    h.spaulder(.240, STEEL, GOLD, .02, spike=2); h.greaves(STEEL, GOLD)
    h.bracer(STEEL, GOLD); h.belt(LEATHER, GOLD, .30)
    for k in (-1, 0, 1):
        b.add(plate([(-.12, 0), (.12, 0), (.1, -.3), (0, -.38), (-.1, -.3)], .035, .012), R('Z', -k * 48) @ T(0, .262, .95) @ R('X', 10), STEEL if k else hexc("#2450b8"), "armor" if k else "cloth", h.hang(.94, .22, .9 if k else .7))
    h.cape(hexc("#2e66dd"), GOLD, .66, 1.12, hexc("#142a66"))
    M = h.in_hand() @ R('X', -90 + 12) @ T(0, 0, -.1)
    b.add(plate([(-.13, .28), (.13, .28), (.155, 1.35), (.09, 1.55), (0, 1.72), (-.09, 1.55), (-.155, 1.35)], .055, .024), M @ R('Z', 90), grad(STEEL, WHITE, .7, .9), "armor", "hand_r", angle=20)
    b.add(plate([(-.035, .3), (.035, .3), (.02, 1.35), (-.02, 1.35)], .075, .005), M @ R('Z', 90), hexc("#58b8ff"), "glow", "hand_r")
    b.add(box(.46, .11, .09, .03), M @ R('Z', 90) @ T(0, 0, .2), GOLD, "armor", "hand_r")
    b.add(tube([(0, 0, -.12), (0, 0, .22)], [.04, .04], 8), M, LEATHER, "cloth", "hand_r")
    b.add(ball(.065), M @ T(0, 0, -.17), GOLD, "armor", "hand_r")
    fox(b, -.95, -.25, "pet_l", hexc("#f07a28"), 1.15); fox(b, .98, -.4, "pet_r", hexc("#8f9bb0"), 1.05)
    h.gait_style = dict(level=.5)
    h.animate(SLASH, SWEEP, {"arm_r": (16, -14, 0), "fore_r": (44, 0, 0), "hand_r": (26, 0, 0)}, .75)
    h.finish()


def stephen():
    gold, teal, cream = hexc("#ffc230"), hexc("#17a8a8"), hexc("#fff3d6")
    h = Hero("stephen", .86, sw=.29, chest=.28, belly=.25, hip=.24, arm=.095, leg=.12, head=.35, skin=hexc("#c98a5c"), hair=hexc("#1c1512"), top=cream, pants=hexc("#0f6f78"), boots=hexc("#8a5a2e"), eyes=hexc("#8a4f1e"), cuff=gold, collar=gold,
             face=dict(eye=1.12, lid=23, low=38, smile=1.1, teeth=1, nose=.9, nose_w=1.2, jaw=.9, cheek=1.25, lips=.5, brow=.8, anger=-.2))
    b = h.b
    h.scalp(front=.42, side=-.30, cap=1.03)
    rnd, r, z = random.Random(3), h.hr, h.hz
    for i in range(38):
        q, a = 1 - (i + .5) / 38 * .92, i * 2.39996
        c = Vector((math.sin(a) * math.sqrt(1 - q * q), math.cos(a) * math.sqrt(1 - q * q), q))
        if c.y > .30 and q < .52:
            continue
        t1 = c.orthogonal().normalized()
        t1 = t1 * math.cos(i * 1.7) + c.cross(t1) * math.sin(i * 1.7)
        t2, o, w = c.cross(t1), Vector((0, -.01, z)) + c * r * 1.02, r * rnd.uniform(.15, .19)
        h.lock([o - t1 * w, o + c * w * .9 - t1 * w * .3 + t2 * w * .7, o + c * w * 1.3 + t1 * w * .6 + t2 * w * .2, o + c * w * .7 + t1 * w * .8 - t2 * w * .6, o + c * w * .1 - t2 * w * .7], w * .80, h.c["hair"], hexc("#4a2f20"), ref=c, flat=.95, segs=6, rings=6)
    def robe(u, v):
        a = math.tau * u
        r = .27 + .20 * v ** 1.2 + (.030 * math.cos(a * 9) + .010 * math.cos(a * 20 + 1)) * v
        return Vector((math.cos(a) * r, math.sin(a) * r * .85, .98 - .72 * v))
    b.add(sheet(robe, 40, 7, .025), None, lambda p, n: gold if p.z < .34 else mix(teal, cream, (p.z - .4) * 1.1), "cloth", lambda p: {"hips": .55, "thigh_r" if p.x > 0 else "thigh_l": .45} if abs(p.x) > .05 else {"hips": 1.0})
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
    b.add(ball(.19, .1, .19, 18, 12), M @ T(0, 0, 1.2), lambda p, n: mix(hexc("#ff9a1e"), hexc("#ffd94a"), .5 + .5 * n.y), "glow", "hand_r")
    for zz, rr in ((-.62, .040), (-.30, .044), (.30, .044), (.62, .040), (.96, .040)):
        b.add(lathe([(rr, -.022), (rr + .018, -.008), (rr + .018, .008), (rr, .022)], 12, cap=False), M @ T(0, 0, zz), gold, "armor", "hand_r")
    b.add(limb([(math.cos(math.tau * i / 16) * (.27 + .20 + .030 * math.cos(math.tau * i / 16 * 9)), math.sin(math.tau * i / 16) * .47 * .85, .275) for i in range(17)], [.017] * 17, 5, 48), None, gold, "armor", lambda p: {"hips": .55, "thigh_r" if p.x > 0 else "thigh_l": .45}, angle=80)
    h.gait_style = dict(front=.40, back=-.40, time=.68, bounce=.040, lean=6)
    h.animate(THRUST, None, {"arm_r": (30, -14, 0), "fore_r": (24, 0, 0), "hand_r": (-54, 0, 0)}, .5)
    h.finish()


def amit():
    pink, red = hexc("#ff3f96"), hexc("#e8203c")
    h = Hero("amit", 1.0, sw=.33, chest=.31, belly=.25, skin=hexc("#e8b48e"), hair=hexc("#2a1a14"), top=hexc("#23222e"), pants=hexc("#2c3a5e"), boots=hexc("#3b3a48"), sleeve=hexc("#2a2834"), eyes=hexc("#a8452a"), cuff=pink, collar=hexc("#3a3946"),
             face=dict(brow=1.05, anger=.4, smile=.9, lid=30, lips=.35, jaw=1.1, brow_w=1.15))
    b = h.b
    h.scalp(front=.40)
    h.comb([(k * .32, .52, .76, k * .34, .10, .66, k * .10, -.40, .0, .25) for k in (-1, 1)] + [(k * .60, .26, .74, k * .62, -.02, .50, k * .06, -.34, .02, .25) for k in (-1, 1)]
           + [(k * .32, .04, .95, k * .26, -.24, .74, 0, -.44, -.04, .27) for k in (-1, 1)] + [(k * .66, -.24, .68, k * .58, -.44, .34, 0, -.22, .0, .27) for k in (-1, 1)]
           + [(x, -.56, .70, x * .5, -.72, .34, 0, -.12, -.06, .28) for x in (-.40, 0, .40)] + [(x, -.88, .26, x * .2, -.52, -.14, 0, .0, -.12, .27) for x in (-.38, 0, .38)], tipc=hexc("#4a3530"), flat=.62)
    h.comb([(0, .58, .78, .06, .42, 1.30, 0, -.86, .06, .31), (.05, .22, .93, -.04, .02, 1.22, 0, -.72, .02, .31), (-.04, -.16, .95, .02, -.30, .96, 0, -.56, -.04, .30), (0, -.52, .82, 0, -.62, .58, 0, -.34, -.08, .28)], pink, hexc("#ffb4de"), flat=.66)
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
    h.belt(BLACK, GOLD, .27); h.greaves(hexc("#e6e9f0"), pink)
    G = T(.02, .40, 1.08) @ R('Y', -62)
    body = [(-.0, -.42), (.2, -.36), (.27, -.18), (.17, -.02), (.25, .16), (.13, .11), (.05, .08), (-.05, .08), (-.16, .2), (-.24, .1), (-.16, -.04), (-.25, -.2), (-.17, -.36)]
    b.add(plate(body, .1, .02), G, red, "armor", "chest")
    b.add(plate([(x * .6, z * .6 - .06) for x, z in body], .115, .008), G, WHITE, "cloth", "chest")
    b.add(box(.085, .06, 1.0, .012), G @ T(0, .03, .05), hexc("#6e4426"), "cloth", "chest")
    b.add(plate([(-.06, 0), (.06, 0), (.12, .24), (-.05, .19)], .06, .012), G @ T(0, .03, 1.03), red, "armor", "chest")
    for zz in (-.27, -.14):
        b.add(box(.15, .03, .045, .008), G @ T(0, .062, zz), BLACK, "armor", "chest")
    for zz in (.20, .32, .44, .56, .68, .80, .92):
        b.add(box(.088, .010, .010, 0), G @ T(0, .062, zz), GOLD, "armor", "chest")
    for i in range(6):
        b.add(ball(.020, .020, .020, 6, 5), G @ T((-.075, .115)[i % 2], .03, 1.07 + .055 * (i // 2)), GOLD, "armor", "chest")
    b.add(plate([(-.02, .14), (.07, .14), (.02, .02), (.075, .02), (-.05, -.16), (-.005, -.02), (-.06, -.02)], .02, .003), T(0, .262, 1.36), pink, "cloth", "chest")
    for i in range(3):
        b.add(box(.012, .012, 1.3, 0), G @ T(-.022 + .022 * i, .068, -.25), hexc("#ffd0ea"), "glow", "chest")
    grip = {"arm_l": (46, 22, 0), "fore_l": (70, 0, -30), "arm_r": (28, -12, 0), "fore_r": (66, 0, 34)}
    strum = ({**grip, "arm_r": (70, -40, 0), "fore_r": (90, 0, 10), "spine": (12, 0, -10), "chest": (10, 0, -10), "head": (12, 0, 0), "hips": (0, 0, 0, 0, -.06, .02), "thigh_r": (30, 0, 0), "shin_r": (-60, 0, 0)},
             {**grip, "arm_r": (4, -10, 0), "fore_r": (46, 0, 44), "spine": (-20, 0, 8), "chest": (-10, 0, 14), "head": (-14, 0, 0), "hips": (0, 0, 0, 0, .12, -.12), "thigh_l": (42, 8, 0), "shin_l": (-52, 0, 0), "thigh_r": (-14, -10, 0)},
             {**grip, "arm_r": (-14, -26, 0), "fore_r": (40, 0, 30), "spine": (-12, 0, 8), "chest": (-4, 0, 10), "head": (6, 0, 0), "hips": (0, 0, 0, 0, .1, -.08), "thigh_l": (36, 8, 0), "shin_l": (-44, 0, 0), "thigh_r": (-12, -10, 0)})
    h.arms_longer = 0
    h.gait_style = dict(twist=1.25, sway=.034, bounce=.040, level=0)
    h.animate(strum, None, grip, .12)
    h.finish()


def nissim():
    green, cream, grey, silver = hexc("#1f8a5a"), hexc("#efe6d0"), hexc("#c9ced6"), hexc("#e4e8ef")
    h = Hero("nissim", 1.0, sw=.32, chest=.32, belly=.33, hip=.28, skin=hexc("#dba47c"), hair=grey, top=green, pants=hexc("#4e463c"), boots=hexc("#5a3823"), eyes=hexc("#3f7a4c"), cuff=GOLD, collar=cream,
             face=dict(nose=1.2, nose_w=1.15, brow_w=1.35, lid=33, low=30, anger=-.45, cheek=1.3))
    b = h.b
    h.scalp(front=.50, side=-.34)
    h.full_beard(hexc("#dfe3ea"), length=.58, moustache=1.35, clumps=6, wide=1.15, point=.50)
    h.comb([(x, .46 - .2 * x * x, .82 - .26 * x * x, x * .20, -.34, .30, x * .04, -.60, -.26, .30) for x in (-.50, -.17, .17, .50)]
           + [(x, -.20, .92 - .34 * x * x, x * .10, -.56, .06, 0, -.16, -.46, .34) for x in (-.52, 0, .52)] + [(k * .88, .10, .34, k * .10, -.62, .08, -k * .06, -.10, -.16, .26) for k in (-1, 1)]
           + [(k * .84, -.26, .02, k * .10, -.46, -.10, -k * .10, -.04, -.14, .26) for k in (-1, 1)] + [(x, -.72, .52 - .3 * x * x, x * .04, -.24, -.34, 0, .06, -.26, .33) for x in (-.42, 0, .42)] + [(x, -.92, .02, 0, -.12, -.36, 0, .04, -.06, .30) for x in (-.36, 0, .36)], grey, WHITE, flat=.42)
    r, z = h.hr, h.hz
    for k in (-1, 1):
        b.add(lathe([(.082, -.010), (.095, -.004), (.095, .006), (.082, .011), (.076, 0)], 24, cap=False), T(r * .365 * k, r * 1.05, z + r * .06) @ R('X', 90) @ R('Y', 10 * k), GOLD, "armor", "head", angle=60)
        b.add(limb([(r * .66 * k, r * 1.0, z + r * .10), (r * .90 * k, r * .55, z + r * .12), (r * .97 * k, 0, z + r * .10)], [.010, .010, .010], 6, 10), None, GOLD, "armor", "head", angle=80)
        lapel = [(0, 0), (.13, .02), (.205, -.30), (.17, -.62), (.03, -.62)]
        W = T(.045 * k, .25, 1.5) @ S(k, 1, 1) @ R('X', 2)
        b.add(plate(lapel, .04, .012), W, hexc("#146644"), "cloth", near(h.B, ["chest", "spine", "hips"]))
        b.add(limb([(x, .024, zz) for x, zz in lapel[1:4]] + [(.03, .024, -.62)], [.010] * 4, 5, 10), W, GOLD, "armor", near(h.B, ["chest", "spine", "hips"]), angle=80)
    b.add(limb([(-.030, r * 1.10, z + r * .07), (0, r * 1.14, z + r * .11), (.030, r * 1.10, z + r * .07)], [.010] * 3, 6, 8), None, GOLD, "armor", "head", angle=80)
    b.add(ball(.17, .085, .27, 18, 12), T(0, .19, 1.28), lambda p, n: mix(cream, hexc("#b8a888"), .5 * (.5 + .5 * math.sin(p.x * 120))), "cloth", "chest", angle=80)
    for i in range(3):
        b.add(ball(.014, .010, .014, 10, 6), T(0, .274 - .012 * i, 1.38 - .075 * i), GOLD, "armor", "chest")
    def coat(u, v):
        a = math.radians(-60 - 240 * u) + math.pi
        rr = .30 + .13 * v + (.010 + .020 * v) * math.cos(u * 44) * v + .008 * math.sin(u * 90) * v
        return Vector((math.sin(a) * rr, math.cos(a) * rr * .9 * -1, 1.02 - .66 * v))
    tails = lambda p: {"hips": .6, "cape2": .4} if p.y < -.1 else {"hips": .7, "thigh_r" if p.x > 0 else "thigh_l": .3}
    b.add(sheet(coat, 32, 7, .03), None, grad(hexc("#0e4a32"), green, .35, 1.0), "cloth", tails, angle=70)
    b.add(limb([coat(u / 30, .985) for u in range(31)], [.019] * 31, 5, 44), None, GOLD, "armor", tails, angle=80)
    for u in (.005, .995):
        b.add(limb([coat(u, v / 6) for v in range(7)], [.013] * 7, 5, 9), None, GOLD, "armor", tails, angle=80)
    h.belt(hexc("#4a2f1e"), GOLD, .30)
    for k in range(12):
        a = math.tau * k / 12
        b.add(ball(.062, .062, .062, 9, 6), T(math.cos(a) * .195, math.sin(a) * .165, 1.545 - .035 * math.sin(a)), hexc("#d8902a"), "leather", "chest", jitter=.12, angle=80)
    M = h.in_hand("l") @ T(0, .1, .03)
    b.add(lathe([(.084, 0), (.102, .012), (.106, .05), (.104, .19), (.110, .205), (.096, .21), (.088, .19), (.088, .16), (0, .16)], 24), M, lambda p, n: mix(WHITE, green, .0), "leather", "hand_l", angle=50)
    b.add(lathe([(.1065, .085), (.1085, .09), (.1085, .125), (.1065, .13)], 24, cap=False), M, green, "leather", "hand_l")
    b.add(lathe([(.086, 0), (0, .001)], 20), M @ T(0, 0, .176), hexc("#5a2e14"), "leather", "hand_l")
    b.add(limb([(-.098, 0, .165), (-.158, 0, .150), (-.172, 0, .10), (-.150, 0, .055), (-.098, 0, .045)], [.017] * 5, 8, 14), M, WHITE, "leather", "hand_l", angle=80)
    P = h.in_hand() @ T(0, .1, -.02) @ R('X', -28)
    b.add(plate([(-.25, -.03), (.25, -.03), (.25, .51), (-.25, .51)], .045, .015), P, hexc("#7a5230"), "leather", "hand_r")
    for x, zz in ((-.235, -.015), (.235, -.015), (-.235, .495), (.235, .495)):
        b.add(ball(.034, .034, .034, 10, 7), P @ T(x, 0, zz), GOLD, "armor", "hand_r")
    b.add(plate([(-.21, .01), (.21, .01), (.21, .47), (-.21, .47)], .058, .004), P, hexc("#0c3a33"), "leather", "hand_r")
    for i in range(4):
        for j in range(4):
            if (i + j) % 2:
                x, zz = -.186 + .093 * i, .054 + .093 * j
                col = hexc("#ffc04a") if (i, j) == (2, 1) else hexc("#1fc48e")
                b.add(plate([(x + .006, zz + .006), (x + .087, zz + .006), (x + .087, zz + .087), (x + .006, zz + .087)], .070, .003), P, col, "glow", "hand_r")
    for i in range(3):
        O = R('Z', i * 120) @ T(.86, 0, 1.12 + .12 * i)
        prof = [[(.09, 0), (.1, .03), (.075, .05), (.045, .08), (.035, .16), (.065, .19), (.055, .27), (.03, .285), (0, .29)], [(.09, 0), (.1, .03), (.07, .05), (.05, .08), (.045, .2), (.085, .23), (.085, .31), (.06, .312), (.055, .28), (0, .28)], [(.09, 0), (.1, .03), (.075, .05), (.045, .08), (.035, .2), (.055, .215), (.07, .25), (.055, .30), (.03, .33), (.02, .35), (.026, .37), (0, .385)]][i]
        b.add(lathe(prof, 18), O, [hexc("#d8c08a"), hexc("#3f9c78"), hexc("#d8c08a")][i], "leather", "orbit", angle=50)
        b.add(lathe([(.125, 0), (.132, .006), (.112, .014), (.106, .006)], 24, cap=False), O @ T(0, 0, -.05), hexc("#22cf95"), "glow", "orbit")
    h.gait_style = dict(front=.35, back=-.33, stand=.42, time=.70, lean=6, lift=.24, kick=.16, bounce=.020, twist=.8, level=1.0)
    h.animate(THRUST, None, {"arm_l": (22, 12, 0), "fore_l": (62, 0, 0), "hand_l": (-84, 0, 0), "arm_r": (22, -12, 0), "fore_r": (56, 0, 10)}, .15)
    h.finish()


def rogo():
    red, iron = hexc("#c8202a"), hexc("#4a4e5c")
    h = Hero("rogo", 1.2, sw=.50, chest=.50, belly=.52, hip=.36, arm=.16, leg=.18, head=.27, hand=.17, skin=hexc("#d99a74"), hair=hexc("#2a1712"), top=hexc("#7a1820"), pants=hexc("#33303a"), boots=hexc("#2a2a32"), sleeve=hexc("#d99a74"), eyes=hexc("#c4541e"), cuff=iron, collar=iron, hand_r="none", hand_l="none",
             face=dict(brow=1.4, jaw=1.3, chin=1.2, nose=1.25, nose_w=1.3, lid=34, low=34, anger=1.0, brow_w=1.5))
    b = h.b
    r, z = h.hr, h.hz
    h.full_beard(hexc("#33190f"), length=1.05, moustache=1.5, clumps=5, wide=1.25, point=.70)
    tmp = ball(r * 1.14, r * 1.14, r * 1.1, 20, 14)
    bmesh.ops.bisect_plane(tmp, geom=tmp.verts[:] + tmp.edges[:] + tmp.faces[:], plane_co=(0, r * .4, r * .3), plane_no=(0, .75, -.66), clear_outer=True)
    b.add(tmp, T(0, -.02, z + .02), grad(iron, hexc("#7d8494"), z, z + r), "armor", "head")
    b.add(box(.08, .7, .13, .03), T(0, -.02, z + r * .92), GOLD, "armor", "head")
    b.add(limb([h.front(x, q, .10) for x, q in ((-.86, .22), (-.52, .40), (0, .50), (.52, .40), (.86, .22))], [r * .075] * 5, 8, 16, flat=.6, ref=(0, 1, 0)), None, GOLD, "armor", "head", angle=80)
    for k in (-1, 1):
        b.add(limb([(r * .95 * k, 0, z + .1), (r * 1.7 * k, .02, z + .16), (r * 2.05 * k, .1, z + .42), (r * 1.85 * k, .2, z + .64)], [.098, .088, .058, .006], 11, 24, [(.18, .30, .10)], 15), None, grad(hexc("#8d7346"), hexc("#f3ead6"), z + .05, z + .55), "leather", "head", angle=80)
        b.add(lathe([(.10, 0), (.125, .015), (.125, .055), (.10, .07)], 14), T(r * 1.02 * k, 0, z + .105) @ R('Y', 80 * k), GOLD, "armor", "head")
    P = near(h.B, ["hips", "spine", "chest"], 5)
    b.add(lathe([(.42, .86), (.56, .98), (.60, 1.12), (.56, 1.3), (.53, 1.42), (.38, 1.53)], 22, 1, .86, cap=False), None, grad(hexc("#6e1219"), red, .9, 1.4), "armor", P)
    b.add(lathe([(.02, .09), (.15, .075), (.24, .03), (.26, -.02)], 20), T(0, .47, 1.12) @ R('X', -86), GOLD, "armor", "spine")
    b.add(ball(.09, .09, .06), T(0, .57, 1.13) @ R('X', -86), hexc("#ff7a30"), "glow", "spine")
    for zz, rr in ((.94, .555), (1.38, .565)):
        b.add(lathe([(rr, 0), (rr + .035, .02), (rr + .035, .08), (rr, .1)], 24, 1, .86, cap=False), T(0, 0, zz), iron, "armor", P)
        for i in range(12):
            a = math.tau * i / 12
            b.add(ball(.032, .032, .032, 6, 4), T(math.cos(a) * (rr + .04), math.sin(a) * (rr + .04) * .86, zz + .05), GOLD, "armor", P)
    h.spaulder(.37, iron, GOLD, .04, spike=3)
    w = Vector(h.wrist)
    for k, s in ((1, "r"), (-1, "l")):
        F = T(w.x * k, w.y + .05, w.z - .14)
        b.add(box(.42, .46, .44, .13, 3, 1.05), F @ T(0, 0, -.2), grad(hexc("#343844"), hexc("#717a8c"), w.z - .4, w.z + .1), "armor", "hand_" + s)
        for i in range(4):
            b.add(box(.098, .17, .18, .045, 2), F @ T((-.15 + .1 * i) * k, .24, -.14), hexc("#8b94a6"), "armor", "hand_" + s)
        b.add(box(.36, .05, .06, .02), F @ T(0, .235, .08), hexc("#ff5a26"), "glow", "hand_" + s)
        b.add(lathe([(.18, 0), (.25, .05), (.27, .2), (.22, .24)], 14), F @ T(0, -.02, .2), red, "armor", "fore_" + s)
        b.add(lathe([(.2, .1), (.25, .12), (.26, .32), (.2, .36)], 14), T(.36 * .76 * k, .0, .1), iron, "armor", "shin_" + s)
        b.add(lathe([(.06, 0), (.035, .06), (0, .13)], 7), T(.27 * k, .24, .42) @ R('X', -70), GOLD, "armor", "shin_" + s)
    b.add(plate([(-.2, 0), (.2, 0), (.16, -.42), (0, -.52), (-.16, -.42)], .05, .015), T(0, .37, .93) @ R('X', 8), red, "cloth", h.hang(.90, .4, .55))
    slam = ({"arm_l": (165, 18, 0), "arm_r": (165, -18, 0), "fore_l": (40, 0, 0), "fore_r": (40, 0, 0), "spine": (18, 0, 0), "chest": (12, 0, 0), "hips": (0, 0, 0, 0, -.05, .22), "thigh_l": (30, 0, 0), "shin_l": (-60, 0, 0), "thigh_r": (20, 0, 0), "shin_r": (-60, 0, 0)},
            {"arm_l": (58, 6, 0), "arm_r": (58, -6, 0), "fore_l": (6, 0, 0), "fore_r": (6, 0, 0), "spine": (-36, 0, 0), "chest": (-20, 0, 0), "head": (30, 0, 0), "hips": (0, 0, 0, 0, .1, -.26), "thigh_l": (62, 14, 0), "shin_l": (-86, 0, 0), "thigh_r": (58, -14, 0), "shin_r": (-86, 0, 0)},
            {"arm_l": (52, 8, 0), "arm_r": (52, -8, 0), "fore_l": (10, 0, 0), "fore_r": (10, 0, 0), "spine": (-32, 0, 0), "chest": (-18, 0, 0), "head": (28, 0, 0), "hips": (0, 0, 0, 0, .1, -.24), "thigh_l": (58, 14, 0), "shin_l": (-80, 0, 0), "thigh_r": (54, -14, 0), "shin_r": (-80, 0, 0)})
    h.gait_style = dict(front=.42, back=-.38, stand=.42, time=.80, bounce=.046, sway=.055, lean=9, twist=1.2, low=.125, lift=.30)
    h.animate(punch("r"), punch("l"), {"arm_l": (14, 20, 0), "arm_r": (14, -20, 0), "fore_l": (54, 0, 0), "fore_r": (54, 0, 0), "thigh_l": (10, 10, 0), "thigh_r": (-2, -10, 0)}, .7, slam)
    h.finish()


def yakir():
    green, orange, blue = hexc("#18b070"), hexc("#ff9a2a"), hexc("#2f6fe0")
    h = Hero("yakir", .98, sw=.33, chest=.32, belly=.31, hip=.27, head=.32, skin=hexc("#e3aa80"), hair=hexc("#33211a"), top=green, pants=hexc("#3b4562"), boots=hexc("#f0f2f6"), sleeve=hexc("#e3aa80"), eyes=hexc("#6a4426"), cuff=orange, collar=hexc("#0f7a4c"), hand_l="open",
             face=dict(smile=1.2, teeth=.9, lid=27, nose=1.1, cheek=1.2, anger=-.15, lips=.3, brow_w=1.2))
    b = h.b
    r, z = h.hr, h.hz
    h.scalp(front=.36, side=-.36)
    h.full_beard(hexc("#33211a"), length=.22, moustache=.85, clumps=4, wide=.7, chin_only=True, point=.40)
    tmp = ball(r * 1.13, r * 1.13, r * 1.0, 20, 14)
    bmesh.ops.bisect_plane(tmp, geom=tmp.verts[:] + tmp.edges[:] + tmp.faces[:], plane_co=(0, 0, r * .28), plane_no=(0, 0, -1), clear_outer=True)
    b.add(tmp, T(0, -.01, z + .05), grad(hexc("#0f7a4c"), green, z, z + r), "cloth", "head")
    b.add(lathe([(r * .95, 0), (r * .92, .035), (0, .06)], 18, .85, .9), T(0, -r * .85, z + r * .38) @ R('X', 14), orange, "cloth", "head")
    b.add(ball(.035), T(0, 0, z + r * 1.05 + .05), orange, "cloth", "head")
    for i in range(6):
        a = math.tau * (i + .5) / 6
        b.add(limb([Vector((math.sin(a) * math.cos(e) * r * 1.135, math.cos(a) * math.cos(e) * r * 1.135 - .01, z + .05 + math.sin(e) * r * 1.005)) for e in (.30, .65, 1.0, 1.35)], [.010] * 4, 5, 7), None, hexc("#0c6a42"), "cloth", "head", angle=80)
    for k, n in ((1, "arm_r"), (-1, "arm_l")):
        b.add(limb([(.24 * k, 0, 1.43), (.33 * k, 0, 1.425), (.415 * k, -.02, 1.27)], [.10, .165, .158], 14, 9, [(.8, .25, .05)], 5, k), None, grad(hexc("#0f8a55"), green, 1.25, 1.45), "cloth", n, angle=80)
        b.add(limb([(.408 * k, -.018, 1.285), (.422 * k, -.022, 1.255)], [.166, .164], 14, 2), None, orange, "cloth", n, angle=50)
    b.add(plate([(-.2, .98), (.2, .98), (.24, .62), (.2, .5), (-.2, .5), (-.24, .62)], .03, .01), T(0, .27, 0), orange, "cloth", h.hang(.85, .3, .6))
    b.add(plate([(-.18, .98), (.18, .98), (.15, 1.36), (-.15, 1.36)], .03, .01), T(0, .265, 0) @ R('X', 1), orange, "cloth", near(h.B, ["spine", "chest"]))
    b.add(plate([(0, -.08), (.09, .08), (-.09, .08)], .03, .008), T(0, .30, 1.2), hexc("#ffe08a"), "cloth", "chest")
    b.add(plate([(-.13, .60), (.13, .60), (.12, .80), (-.12, .80)], .035, .012), T(0, .288, 0), hexc("#e07f16"), "cloth", h.hang(.85, .3, .6))
    b.add(limb([(-.236, .288, .62), (-.196, .288, .505), (0, .288, .503), (.196, .288, .505), (.236, .288, .62)], [.010] * 5, 5, 16), None, WHITE, "cloth", h.hang(.85, .3, .6), angle=80)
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
    b.add(limb([(math.cos(math.tau * i / 16) * .272, math.sin(math.tau * i / 16) * .272, .055) for i in range(17)], [.030, .034] * 8 + [.030], 6, 34), P, hexc("#c47a2c"), "leather", "hand_l", angle=80)
    b.add(lathe([(.3, 0), (.32, .02), (.3, .03), (0, .03)], 20), P, hexc("#c9ced6"), "armor", "hand_l")
    for i in range(5):
        a = 72 * i
        b.add(plate([(0, .02), (.13, .26), (-.13, .26)], .035, .01), P @ T(0, 0, .055) @ R('Z', a) @ R('X', -90), hexc("#ffc14a"), "cloth", "hand_l")
        b.add(lathe([(.035, 0), (.03, .012), (0, .014)], 8), P @ T(0, 0, .072) @ R('Z', a) @ T(0, -.19, 0), hexc("#d83a2a"), "cloth", "hand_l")
    h.gait_style = dict(time=.70, bounce=.046, sway=.038, twist=1.15, lean=5, level=1.0)
    h.animate(THROW, None, {"arm_l": (26, 18, 0), "fore_l": (62, 0, 0), "hand_l": (-88, 0, 0), "arm_r": (14, -12, 0), "fore_r": (50, 0, 0)}, .25)
    h.finish()


def edgy():
    pink, rose, white = hexc("#ff8fb8"), hexc("#eeb09a"), hexc("#fff4f8")
    h = Hero("edgy", 1.08, sw=.33, chest=.30, belly=.215, hip=.235, arm=.09, leg=.115, head=.29, skin=hexc("#f0c4a8"), hair=hexc("#f7e3b0"), top=white, pants=hexc("#e9d3e4"), boots=rose, gloves=white, eyes=hexc("#a04ac0"), cuff=rose, collar=rose,
             face=dict(eye=1.14, lid=24, low=41, lash=1.45, lips=.75, brow=.5, brow_w=.7, nose=.72, nose_w=.75, jaw=.7, chin=.75, cheek=.9, smile=.6, anger=.1))
    b = h.b
    r, z = h.hr, h.hz
    h.scalp(front=.40, side=-.36)
    # Parted in the middle: two waves frame the face, the rest is combed back.
    h.comb([(k * .12, .66, .70, k * .46, .20, .02, k * .20, -.10, -.66, .22) for k in (-1, 1)] + [(k * .52, .56, .56, k * .34, .14, -.42, k * .02, -.10, -.62, .21) for k in (-1, 1)] + [(k * .86, .20, .22, k * .10, .08, -1.10, -k * .06, .06, -.20, .19) for k in (-1, 1)]
           + [(x, .28, .92 - .3 * x * x, x * .30, -.62, .22, x * .10, -.24, -.50, .33) for x in (-.56, 0, .56)] + [(x, -.40, .80 - .3 * x * x, x * .14, -.56, -.10, 0, .0, -.66, .36) for x in (-.50, 0, .50)], tipc=hexc("#fff0cc"))
    flow = lambda p: {"head": max(0, min(1, (p.z - z + .5) * 2.2)), "cape1": 1 - max(0, min(1, (p.z - z + .5) * 2.2))}
    for i in range(6):
        x = -.75 + .3 * i
        h.lock([(x * r, -r * .58, z + r * .34), (x * r * 1.40, -r * 1.24, z - .10), (x * r * 1.55 + .02 * (-1) ** i, -r * 1.50, z - .42), (x * r * 1.35 - .03 * (-1) ** i, -r * 1.62, z - .74), (x * r * .95, -r * 1.80, z - 1.00 - .10 * (i % 2))], .108, hexc("#f7dfae"), hexc("#ff9ec4"), ref=(0, -1, 0), flat=.42, rings=11, bone=flow)
    b.add(tube([(-r * 1.0, .02, z + .1), (-r * .6, r * .85, z + r * .52), (0, r * 1.08, z + r * .62), (r * .6, r * .85, z + r * .52), (r * 1.0, .02, z + .1)], [.022] * 5, 7), None, rose, "armor", "head")
    b.add(crystal(.055, .2, 6, 4), T(0, r * 1.08, z + r * .5), hexc("#ffc4ea"), "glow", "head")
    h.cuirass([(.225, 1.02), (.245, 1.1), (.325, 1.32), (.31, 1.44), (.2, 1.51)], grad(rose, hexc("#f2e6ee"), 1.0, 1.3), rose)
    b.add(plate([(0, -.13), (.075, 0), (0, .13), (-.075, 0)], .05, .015), T(0, .305, 1.35), hexc("#ff7fd0"), "glow", "chest")
    h.spaulder(.205, white, rose, .01, spike=1); h.greaves(white, rose); h.bracer(white, rose, 1.4); h.belt(rose, hexc("#ff9ee0"), .245)
    for i in range(7):
        a = -120 + 40 * i
        front = abs(a) < 30
        b.add(plate([(-.12, 0), (.12, 0), (.17, -.5 - (0 if front else .16)), (0, -.62 - (0 if front else .2)), (-.17, -.5 - (0 if front else .16))], .025, .01), R('Z', a + 180) @ T(0, .20, .97) @ R('X', 16), grad(pink, white, .35, .95), "cloth",
              h.hang(.94, .30, .85) if not front else (lambda p: {"hips": .6, "cape2": .4}))
    h.cape(pink, rose, .5, 1.2, hexc("#c04a8c"))
    M = h.in_hand("l") @ T(-.10, .14, .14)
    out = [(0, -.72), (.27, -.4), (.37, .05), (.35, .45), (.2, .62), (0, .54), (-.2, .62), (-.35, .45), (-.37, .05), (-.27, -.4)]
    b.add(plate(out, .07, .025), M @ R('Z', 14), rose, "armor", "hand_l")
    b.add(plate([(x * .83, zz * .83 + .01) for x, zz in out], .10, .02), M @ R('Z', 14), hexc("#7fa9d8"), "mirror", "hand_l")
    Q = M @ R('Z', 14)
    for x, zz in out[1:5] + out[6:]:
        b.add(limb([(x * .16, .062, zz * .16 - .02), (x * .5, .066, zz * .5 - .01), (x * .82, .060, zz * .82)], [.017, .012, .007], 5, 5), Q, rose, "armor", "hand_l", angle=80)
    b.add(lathe([(.115, -.012), (.135, 0), (.115, .014), (.10, 0)], 20, cap=False), Q @ T(0, .058, .03) @ R('X', 90), rose, "armor", "hand_l", angle=50)
    for x, zz in ((0, .50), (0, -.62), (.33, .02), (-.33, .02)):
        b.add(ball(.032, .026, .032, 8, 6), Q @ T(x, .045, zz), hexc("#ff8fd8"), "glow", "hand_l")
    b.add(crystal(.10, .34, 6, 9), M @ R('Z', 14) @ T(0, .04, -.12), hexc("#ffb0ea"), "glow", "hand_l")
    M = h.in_hand() @ R('X', -80) @ T(0, 0, -.05)
    b.add(plate([(-.035, .16), (.035, .16), (.028, .95), (0, 1.1), (-.028, .95)], .03, .012), M @ R('Z', 90), white, "armor", "hand_r")
    b.add(tube([(0, 0, -.12), (0, 0, .16)], [.025, .03], 7), M, rose, "armor", "hand_r")
    b.add(lathe([(.03, 0), (.12, .03), (.03, .05)], 12), M @ T(0, 0, .13), rose, "armor", "hand_r")
    spin = ({"arm_l": (60, 60, 0), "arm_r": (60, -60, 0), "fore_l": (30, 0, 0), "fore_r": (30, 0, 0), "root": (0, 0, -60), "hips": (0, 0, 0, 0, 0, .05)},
            {"arm_l": (90, 70, 0), "arm_r": (110, -70, 0), "fore_l": (5, 0, 0), "fore_r": (5, 0, 0), "root": (0, 0, 230), "hips": (0, 0, 0, 0, 0, .14), "thigh_r": (40, 0, 0), "shin_r": (-90, 0, 0), "cape1": (-50, 0, 0)},
            {"arm_l": (70, 50, 0), "arm_r": (80, -50, 0), "fore_l": (10, 0, 0), "fore_r": (10, 0, 0), "root": (0, 0, 360), "hips": (0, 0, 0, 0, 0, .02), "cape1": (-30, 0, 0)})
    h.gait_style = dict(front=.46, back=-.46, stand=.31, lift=.36, bounce=.042, sway=.012, lean=9)
    h.animate(flip(punch("r")), SWEEP, {"arm_l": (30, 8, 0), "fore_l": (54, 0, 0), "hand_l": (-70, 0, 0), "arm_r": (8, -22, 0), "fore_r": (30, 0, 0), "thigh_l": (6, 1, 0), "thigh_r": (-8, -3, 0)}, .45, spin)
    h.finish()


class Duck(Hero):
    """A duck on the same skeleton: a bill with a jaw, webbed feet, feathers along the arms and a tail."""
    people = False
    BALL, SOLE = .24, (-.08, .36)
    gait_style = dict(front=.38, back=-.24, stand=.42, time=.58, low=.085, bounce=.022, lean=6, lift=.26, kick=.15, twist=.8, sway=.030, roll=.55)
    ORANGE, DEEP = hexc("#ff9d1c"), hexc("#d9660f")

    def extra_bones(self):
        return {"jaw": ((0, .16, 1.80), (0, .52, 1.77), "head")}

    def strand(self, way, width, col, tipc=None, ref=(0, 1, 0), flat=.6, segs=6, rings=6, bone="head", glow=.38):
        """A feather: black for most of its length, only the tip glows."""
        a, d = Vector(way[0]), Vector(way[-1]) - Vector(way[0])
        l2, n = max(1e-6, d.length_squared), len(way)
        rad = [width * (.62, 1.0, .86, .55)[min(3, int(i * 4 / n))] for i in range(n - 1)] + [width * .08]
        self.b.add(limb(way, rad, segs, rings, flat=flat, ref=ref), None, lambda p, n: mix(mix(col, BLACK, .25), tipc or mix(col, WHITE, .22), smooth(glow, 1.0, (p - a).dot(d) / l2)), "hair", bone, angle=80, jitter=.07, ao=.8)

    def boot(self, s, k, leg, hip, col):
        b, kw, at = self.b, dict(mat="leather", bone="shin_" + s), T(hip * .75 * k, 0, 0)
        O, D = self.ORANGE, self.DEEP
        b.add(lathe([(.058, .03), (.062, .10), (.056, .18), (.064, .24), (.060, .30), (.075, .40)], 14), at, grad(D, O, .02, .36), angle=70, **kw)
        for zz in (.12, .19, .26):
            b.add(lathe([(.058, -.012), (.070, 0), (.058, .012)], 14, cap=False), at @ T(0, 0, zz), D, angle=70, **kw)
        for i in range(9):  # Feather trousers.
            a = math.tau * i / 9
            c, q = math.cos(a), math.sin(a)
            self.strand([(hip * .75 * k + c * .075, q * .075, .50), (hip * .75 * k + c * .135, q * .135, .42), (hip * .75 * k + c * .120, q * .120, .30)], .062, mix(col, hexc("#5a34b4"), .25), hexc("#6d3fd6"), ref=(c, q, 0), bone="shin_" + s)
        turn = T(hip * .76 * k, .02, .035) @ R('Z', -9 * k)
        web = [(-.05, -.09), (-.075, .02), (-.19, .29), (-.10, .27), (0, .36), (.10, .27), (.19, .29), (.075, .02), (.05, -.09)]
        b.add(plate([(x, -y) for x, y in reversed(web)], .036, .012), turn @ R('X', 90), lambda p, n: mix(D, O, .55), angle=60, **kw)
        for x, y in ((-.175, .285), (0, .345), (.175, .285)):
            b.add(limb([(0, -.03, .045), (x * .55, y * .55, .040), (x, y, .016)], [.050, .036, .022], 9, 7), turn, O, angle=80, **kw)
            b.add(lathe([(.020, 0), (.013, .035), (0, .062)], 7), turn @ T(x, y, .014) @ R('Z', -math.degrees(math.atan2(x, y))) @ R('X', -96), hexc("#2a1a14"), **kw)
        b.add(limb([(0, -.05, .04), (0, -.13, .015)], [.034, .014], 8, 4), turn, D, angle=80, **kw)

    def face(self):
        b, r, plume = self.b, self.hr, self.c["hair"]
        z = self.hz = 1.66 + r * .86
        sheen, violet = hexc("#6a37e0"), hexc("#a45cff")
        self.front = lambda x, q, out=0.0: Vector((x * r, math.sqrt(max(0, 1 - x * x - q * q)) * r * (1 + out), z + q * r))
        skull = ball(r * .98, r, r, 32, 22)
        for v in skull.verts:  # Full cheeks, a narrow crown and a hint of feathers.
            q = v.co.z / r
            fat = 1 + .13 * gauss(q + .38, .36) - .07 * gauss(q - .85, .3)
            v.co.x, v.co.y = v.co.x * fat, v.co.y * fat
            v.co += v.co.normalized() * r * .010 * math.sin(math.atan2(v.co.x, v.co.y) * 19 + 7 * q)
        b.add(skull, T(0, 0, z), lambda p, n: mix(mix(plume, BLACK, .15), sheen, .24 * smooth(-.1, 1, n.z) + .16 * smooth(.2, 1, abs(n.x))), "cloth", "head", angle=80)
        O, D, mouth = self.ORANGE, self.DEEP, hexc("#7a1030")

        def bill(w, l, th, low):
            t = ball(1, 1, 1, 26, 16)
            for v in t.verts:
                x, y, q = v.co
                f, s = (y + 1) / 2, max(1e-3, math.sqrt(max(0, 1 - y * y)))
                blunt = s ** -.45
                wide = w * (.80 + .36 * smooth(.40, .92, f))
                lift = .055 * (1 - f) ** 2 + .040 * smooth(.62, 1, f) + .050 * abs(x * blunt) ** 3 * (1 - f)
                h = min(.006, q * blunt * th) if low else max(-.006, q * blunt * th * (1.55 - 1.05 * f))
                v.co = Vector((x * blunt * wide, l * f, h + lift))
            return t
        root = T(0, r * .70, z - r * .30)
        b.add(bill(.172, .43, .085, False), root, lambda p, n: mouth if n.z < -.6 else mix(O, mix(O, D, .75), smooth(r * .70 + .30, r * .70 + .43, p.y)), "skin", "head", angle=70)
        b.add(bill(.152, .385, .060, True), root @ T(0, .01, -.016), lambda p, n: mouth if n.z > .6 else mix(D, O, .35), "skin", "jaw", angle=70)
        b.add(ball(.070, .130, .020, 12, 8), root @ T(0, .20, .012), hexc("#ff6f8e"), "skin", "jaw")
        for k in (-1, 1):
            b.add(ball(.013, .026, .010, 8, 6), root @ T(.052 * k, .150, .105) @ R('Z', 14 * k), hexc("#5c2408"), "leather", "head")
            at = self.front(.40 * k, .26)
            M = T(at.x, at.y - r * .10, at.z) @ R('Z', -20 * k)
            b.add(ball(r * .30, r * .22, r * .35, 18, 12), M, hexc("#f1e8ff"), "skin", "head", angle=80, ao=.4)
            b.add(ball(r * .185, r * .06, r * .215, 16, 8), M @ T(-.012 * k, r * .185, -.004), hexc("#b03cff"), "glow", "head")
            b.add(ball(r * .082, r * .05, r * .150, 12, 8), M @ T(-.014 * k, r * .222, -.004), BLACK, "leather", "head")
            b.add(ball(r * .040, r * .02, r * .045, 8, 6), M @ T(.014, r * .262, r * .085), WHITE, "glow", "head")
            for size, slope, off, up in ((1.13, .62, .10, True), (1.10, -.10, -.20, False)):  # Heavy lids that slant inwards: he is not in the mood.
                lid = ball(r * .30 * size, r * .22 * size * 1.24, r * .35 * size, 18, 12)
                bmesh.ops.bisect_plane(lid, geom=lid.verts[:] + lid.edges[:] + lid.faces[:], plane_co=(0, 0, r * off), plane_no=(slope * k, 0, -1) if up else (slope * k, 0, 1), clear_outer=True)
                b.add(lid, M, mix(plume, sheen, .38 if up else .22), "hair", "head", angle=70)
            brow = [self.front(x * k, q, .16) for x, q in ((.10, .34), (.34, .50), (.62, .66), (.80, .72))]
            self.strand(brow, .046, mix(plume, BLACK, .4), violet, ref=(0, 1, 0), flat=.8)
        # A crest like a black flame, rooted along the middle of the skull.
        for col, lean, size in ((0, 0, 1.0), (-.27, -.42, .82), (.27, .42, .82)):
            for i in range(6 if col == 0 else 5):
                a = math.radians(50 - 25 * i - (12 if col else 0))
                d = Vector((col, math.sin(a), math.cos(a))).normalized()
                p, l = Vector((0, 0, z)) + d * r * .88, r * size * (.80, 1.16, 1.40, 1.38, 1.14, .82)[i]
                self.strand([p, p + d * l * .34 + Vector((lean * .10 * r, -.10 * l, 0)), p + d * l * .52 + Vector((lean * .34 * r, -.40 * l, .04 * l)), p + d * l * .60 + Vector((lean * .50 * r, -.72 * l, .06 * l)), p + d * l * .56 + Vector((lean * .72 * r, -1.10 * l, .12 * l))], .098 * size + .008, plume, hexc("#7436e6"), ref=(.85 if col == 0 else -lean * 2, .1, .5), flat=.5, rings=9, glow=.55)
        for x, dx, l in ((-.10, -.34, .62), (.10, -.16, .46)):  # Two stray feathers fall over the forehead.
            p = Vector((x * r, r * .62, z + r * .74))
            self.strand([p, p + Vector((dx * r * .2, r * .30, r * .16)), p + Vector((dx * r * .7, r * .50, -r * .02)), p + Vector((dx * r, r * .46, -l * r * .55))], .056, plume, violet, ref=(0, .8, .8), flat=.5, rings=8)

    def gait(self, p, t):
        """He waddles: the whole body leans over the foot that carries it, the head stays behind."""
        c = math.cos(t * math.tau)
        for bone, turn in (("hips", (0, 8 * c, 0, .035 * c)), ("chest", (0, -4 * c, 0)), ("head", (0, -6 * c, 0, 0, .03 * math.cos(2 * t * math.tau), 0))):
            p[bone] = tuple(x + y for x, y in zip((tuple(p.get(bone, ())) + (0,) * 6)[:6], tuple(turn) + (0,) * (6 - len(turn))))
        return p

    def more_clips(self, st, run_fn, strike):
        def arms(p, t, turns):
            """Both arms draw big circles beside the body."""
            a = math.tau * turns * t
            for s, k in (("l", 1), ("r", -1)):
                p["arm_" + s], p["fore_" + s], p["hand_" + s] = (math.degrees(a), 44 * k * math.cos(a), 44 * k * math.sin(a)), (10, 0, 0), (0, 0, 0)
            return p
        def warm(t):
            s = math.sin(t * math.tau * 2)
            return arms({**st, "chest": (9 * s, 0, 0), "spine": (-4 + 3 * s, 0, 0), "head": (-4, 13 * math.sin(t * math.tau), 0), "hips": (0, 0, 0, 0, 0, .045 * abs(s) - .03), "jaw": (-9 * max(0, s), 0, 0)}, t, 2)
        low = {"thigh_l": (66, 6, 0), "shin_l": (-62, 0, 0), "thigh_r": (-36, -6, 0), "shin_r": (-44, 0, 0)}
        bowl = ({"arm_r": (-82, -14, 0), "fore_r": (14, 0, 0), "arm_l": (52, 24, 0), "spine": (-14, 0, -12), "chest": (-6, 0, -24), "head": (12, 0, 26), "hips": (0, 0, 0, 0, -.10, -.06), "thigh_l": (30, 6, 0), "shin_l": (-40, 0, 0)},
                {"arm_r": (40, -4, 0), "fore_r": (6, 0, 0), "arm_l": (-46, 44, 0), "spine": (-34, 0, 8), "chest": (-16, 0, 18), "head": (36, 0, -16), "jaw": (-16, 0, 0), "hips": (0, 0, 0, 0, .30, -.26), **low},
                {"arm_r": (118, -8, 0), "fore_r": (16, 0, 0), "arm_l": (-40, 40, 0), "spine": (-20, 0, 10), "chest": (-8, 0, 22), "head": (22, 0, -18), "jaw": (-10, 0, 0), "hips": (0, 0, 0, 0, .28, -.20), **low})
        return [("jachnun_roll", 1.0, strike(*bowl), 1), ("shoulder_warm_up", 1.0, warm, 1), ("run_shoulder_warm_up-loop", Duck.gait_style["time"], lambda t: arms(run_fn(t), t, 1), 1)]


def duckduck():
    ink, shade, violet, iron = hexc("#1f1836"), hexc("#151023"), hexc("#8f45ff"), hexc("#474a60")
    h = Duck("duckduck", 1.14, sw=.40, chest=.40, belly=.47, hip=.34, arm=.125, leg=.125, head=.36, hand=.155, skin=ink, hair=hexc("#1e1734"), top=ink, pants=shade, boots=shade, sleeve=ink, gloves=hexc("#120e1e"), cuff=GOLD, collar=violet)
    b, P = h.b, near(h.B, ["hips", "spine", "chest"], 5)
    black, sheen, red, white = hexc("#1a1430"), hexc("#6f3be6"), hexc("#e0303c"), hexc("#fff3dc")
    cloth = (GOLD, red, white, red)
    for i in range(16):  # A thick ruff of feathers.
        a = math.tau * (i + .5) / 16
        c, q = math.cos(a), math.sin(a)
        h.strand([(c * .14, q * .12, 1.62), (c * .27, q * .23, 1.60), (c * .37, q * .31, 1.50), (c * .41, q * .34, 1.38 + .03 * (i % 2))], .092, black, sheen, ref=(c, q, .4), flat=.5, bone="chest")
    for s, k in (("r", 1), ("l", -1)):  # Wing feathers along the arms.
        S0, E, W = (Vector((p[0] * k, p[1], p[2])) for p in (h.B["arm_r"][0], h.B["fore_r"][0], h.wrist))
        for i in range(8):
            f = i / 7
            p = S0.lerp(E, f * 2) if f < .5 else E.lerp(W, f * 2 - 1)
            l = .24 + .20 * math.sin(math.pi * min(1, f * 1.15))
            d = Vector((.62 * k, -.62, -.55)).normalized()
            h.strand([p + Vector((0, -.05, 0)), p + d * l * .4 + Vector((0, 0, .03)), p + d * l * .75, p + d * l + Vector((0, 0, -.05))], .078, black, sheen if i % 2 else violet, ref=(k * .6, .5, .3), flat=.42, bone="arm_" + s if f < .5 else "fore_" + s)
    for i in range(7):  # Tail.
        a = (i - 3) * .30
        c, q = math.cos(a), math.sin(a)
        h.strand([(q * .10, -.24, .88), (q * .26, -.42, .82), (q * .42, -.36 - .24 * c, .74), (q * .52, -.38 - .42 * c, .80)], .092, black, violet, ref=(0, -.2, 1), flat=.4, bone="hips")
    # The cape: black, with an embroidered edge in gold and red and torn feathers for a hem.
    CW, CL, cw = .86, .62, near(h.B, ["cape1", "cape2"], 5)
    def cp(u, v, out=0.0):
        return Vector(((u - .5) * CW * (1 + .75 * v), -.25 - .10 * v - .13 * math.cos((u - .5) * 3.0) - (.052 * math.sin(u * 21) + .018 * math.sin(u * 47 + 1)) * v ** .8 - out, 1.5 - CL * v + .012 * math.sin(u * 21)))
    h.cape(hexc("#110c1f"), GOLD, CW, CL, hexc("#351a70"))
    for i in range(13):
        u = (i + .5) / 13
        p, x, l = cp(u, .95, -.005), (u - .5) * .30, .25 + .06 * ((i * 5) % 3 - 1)
        h.strand([p, p + Vector((x * .3, -.03, -l * .35)), p + Vector((x * .7, -.04, -l * .7)), p + Vector((x, -.02, -l))], .080, black, violet, ref=(0, -1, .2), flat=.35, bone=cw)
    for i in range(13):
        u = (i + .5) / 13
        b.add(box(.078, .030, .078, .008), T(*cp(u, .80, .026)) @ R('Z', 100 * (u - .5)) @ R('Y', 45), cloth[i % 4], "armor", cw)
    b.add(limb([cp(u / 20, .64, .012) for u in range(21)], [.015] * 21, 5, 34), None, GOLD, "armor", cw, angle=80)
    # A tall collar, torn at the edge, violet inside.
    def stand(u, v):
        a, e = math.radians(-112 + 224 * u), abs(2 * u - 1)
        q = .27 + .17 * v + .05 * v * v
        return Vector((math.sin(a) * q * 1.10, -math.cos(a) * q * .94 - .02, 1.48 + (.34 + .18 * e ** 3 + .030 * math.cos(u * math.tau * 5.5)) * v))
    b.add(sheet(stand, 34, 6, .022), None, lambda p, n: hexc("#6a2ad8") if n.x * p.x + n.y * (p.y + .02) < 0 else hexc("#110c1f"), "cloth", "chest", angle=70)
    b.add(limb([stand(u / 34, 1.0) for u in range(35)], [.014] * 35, 5, 44), None, GOLD, "armor", "chest", angle=80)
    h.pauldron(.215, iron, GOLD, .03, spike=3)
    for row, (z0, dip, size) in enumerate(((1.40, .20, .056), (1.325, .23, .044))):  # The necklace of his grandfathers.
        for i in range(13):
            u = (i - 6) / 6
            x, zz = u * (.31 - .02 * row), z0 - dip * (1 - abs(u) ** 1.6)
            y = .74 * math.sqrt(max(0, (.425 + .05 * smooth(1.35, 1.1, zz)) ** 2 - x * x)) + .012
            b.add(box(size, .026, size, .007), T(x, y, zz) @ R('Z', -math.degrees(x * 1.9)) @ R('Y', 45), cloth[(i + row) % 4], "armor", P)
    b.add(crystal(.058, .19, 6, 4), T(0, .378, 1.00), hexc("#7a26ff"), "glow", P)
    b.add(lathe([(.074, -.012), (.092, 0), (.074, .014)], 16, cap=False), T(0, .375, 1.10) @ R('X', 90), GOLD, "armor", P)
    h.belt(hexc("#4a2a1c"), GOLD, .392, .855)
    for k in (-1, 1):  # Spare jachnuns in the belt, like cartridges.
        for a in (32, 53, 74):
            q = math.radians(a)
            M = T(math.sin(q) * .425 * k, math.cos(q) * .425 * .80, .815) @ R('Z', -a * k)
            b.add(lathe([(.012, 0), (.040, .006), (.053, .03), (.056, .09), (.053, .15), (.040, .176), (.012, .182)], 12), M, grad(hexc("#8a4614"), hexc("#f0b050"), .81, 1.0), "leather", "hips", angle=70)
            b.add(lathe([(.054, -.010), (.064, 0), (.054, .010)], 12, cap=False), M @ T(0, 0, .085), hexc("#2e1a10"), "leather", "hips")
    butt = ({"spine": (18, 0, 0), "chest": (16, 0, 0), "head": (18, 0, 0), "arm_l": (-20, 46, 0), "arm_r": (-20, -46, 0), "hips": (0, 0, 0, 0, -.12, -.02)},
            {"spine": (-36, 0, 0), "chest": (-28, 0, 0), "head": (-20, 0, 0), "arm_l": (-58, 34, 0), "arm_r": (-58, -34, 0), "fore_l": (20, 0, 0), "fore_r": (20, 0, 0), "hips": (0, 0, 0, 0, .42, -.12), **_LUNGE},
            {"spine": (-24, 0, 0), "chest": (-18, 0, 0), "head": (6, 0, 0), "arm_l": (-40, 34, 0), "arm_r": (-40, -34, 0), "hips": (0, 0, 0, 0, .34, -.10), **_LUNGE})
    wrap = ({"arm_l": (64, -34, 0), "arm_r": (64, 34, 0), "fore_l": (104, 0, 0), "fore_r": (104, 0, 0), "spine": (-18, 0, 0), "chest": (-10, 0, 0), "head": (-12, 0, 0), "hips": (0, 0, 0, 0, 0, -.14), "thigh_l": (32, 10, 0), "thigh_r": (28, -10, 0), "shin_l": (-54, 0, 0), "shin_r": (-50, 0, 0)},
            {"arm_l": (34, 98, 0), "arm_r": (34, -98, 0), "fore_l": (4, 0, 0), "fore_r": (4, 0, 0), "spine": (12, 0, 0), "chest": (14, 0, 0), "head": (16, 0, 0), "jaw": (-26, 0, 0), "hips": (0, 0, 0, 0, 0, .12)},
            {"arm_l": (20, 76, 0), "arm_r": (20, -76, 0), "fore_l": (10, 0, 0), "fore_r": (10, 0, 0), "chest": (6, 0, 0), "jaw": (-10, 0, 0)})
    h.animate(punch("r"), butt, {"arm_l": (14, 24, 0), "arm_r": (14, -24, 0), "fore_l": (50, 0, 0), "fore_r": (50, 0, 0), "thigh_l": (10, 9, 0), "thigh_r": (-2, -9, 0)}, .8, wrap)
    h.finish()


ULTS["oran"] = ({"arm_l": (172, 16, 0), "fore_l": (6, 0, 0), "arm_r": (10, -30, 0), "fore_r": (40, 0, 0), "spine": (12, 0, 0), "chest": (10, 0, 14), "head": (24, 0, 0), "trunk1": (46, 0, 0), "trunk2": (40, 0, 0)},
                {"arm_l": (88, -10, -14), "fore_l": (4, 0, 0), "arm_r": (-20, -40, 0), "fore_r": (40, 0, 0), "spine": (-16, 0, -8), "chest": (-8, 0, -20), "head": (10, 0, 12), "trunk1": (30, 0, 0), "trunk2": (20, 0, 0), "hips": (0, 0, 0, 0, .16, -.12), **_LUNGE},
                {"arm_l": (84, -10, -18), "fore_l": (6, 0, 0), "arm_r": (-16, -44, 0), "fore_r": (44, 0, 0), "spine": (-12, 0, -8), "chest": (-6, 0, -20), "head": (12, 0, 12), "trunk1": (20, 0, 0), "trunk2": (10, 0, 0), "hips": (0, 0, 0, 0, .14, -.10), **_LUNGE})
# He waves an airplane to its place, and the trunk keeps time.
DANCES["oran"] = (2.0, {"arm_l": (112, 34, 0), "arm_r": (112, -34, 0), "fore_l": (46, 0, 0), "fore_r": (46, 0, 0), "head": (10, 0, 0), "trunk1": (24, 0, 0)},
                  [("fore_l", 0, 46, 4, 0), ("fore_r", 0, 46, 4, .5), ("hips", 5, .08, 2, 0, "hop"), ("hips", 2, 14, 2, 0), ("chest", 1, 7, 2, .1), ("trunk1", 1, 26, 2, 0), ("trunk2", 1, 30, 2, .1),
                   ("ear_l", 2, 24, 4, 0), ("ear_r", 2, -24, 4, 0)] + _STEP)


class Elephant(Hero):
    """An elephant on the same skeleton: trunk, tusks, big ears that flap."""
    people = False
    gait_style = dict(front=.38, back=-.34, stand=.42, time=.68, low=.090, bounce=.034, lean=6, lift=.26, kick=.17, twist=1.0, sway=.040)
    GREY, DARK, PINK = hexc("#6c7382"), hexc("#424856"), hexc("#b57d7a")

    def extra_bones(self):
        z, r = 1.62 + self.hr * .86, self.hr
        return {"trunk1": ((0, r * .85, z - r * .16), (0, r * 1.50, z - r * 1.10), "head"), "trunk2": ((0, r * 1.50, z - r * 1.10), (0, r * 1.62, z - r * 2.05), "trunk1"),
                "jaw": ((0, r * .30, z - r * .55), (0, r * .95, z - r * .72), "head"),
                "ear_l": ((-r * .82, -r * .05, z + r * .10), (-r * 2.0, -r * .40, z + r * .05), "head"), "ear_r": ((r * .82, -r * .05, z + r * .10), (r * 2.0, -r * .40, z + r * .05), "head")}

    def face(self):
        b, r, G, D, P = self.b, self.hr, self.GREY, self.DARK, self.PINK
        z = self.hz = 1.62 + r * .86
        self.front = lambda x, q, out=0.0: Vector((x * r, math.sqrt(max(0, 1 - x * x - q * q)) * r * (1 + out), z + q * r))
        skull = ball(r, r, r, 34, 24)
        for v in skull.verts:  # Two bumps on the forehead, hollow temples, full cheeks where the tusks sit.
            x, y, q = v.co.x / r, v.co.y / r, v.co.z / r
            fat = 1 + .09 * gauss(q + .42, .34) - .06 * gauss(q - .10, .22) * smooth(.45, .9, abs(x))
            v.co.x, v.co.y = v.co.x * fat, v.co.y * (1 + .05 * gauss(q + .35, .3))
            v.co.z += r * .075 * gauss(abs(x) - .34, .22) * smooth(.45, .95, q)
            v.co += v.co.normalized() * r * .007 * math.sin(q * 31 + 3 * math.sin(x * 5))
        b.add(skull, T(0, 0, z), lambda p, n: mix(mix(G, D, .5 * smooth(.1, -1, n.z)), P, .22 * gauss(p.x, .12) * smooth(.2, .9, n.y)), "skin", "head", angle=80, ao=.8)
        path = smooth_path([(0, r * .58, z - r * .12), (0, r * 1.02, z - r * .36), (0, r * 1.30, z - r * .88), (0, r * 1.38, z - r * 1.44), (0, r * 1.58, z - r * 1.90), (0, r * 1.98, z - r * 1.98), (0, r * 2.24, z - r * 1.70)], 30)
        rad = [(.43 - .275 * (i / 30) ** .75) * r * (1.035 if i % 2 else .965) for i in range(31)]
        b.add(tube(path, rad, 16), None, lambda p, n: mix(mix(G, D, .35 * smooth(.2, -.8, n.z)), P, .45 * smooth(z - r * 1.5, z - r * 2.1, p.z) * smooth(.1, .8, abs(n.y))), "skin", near(self.B, ["head", "trunk1", "trunk2"], 5), angle=80, ao=.8)
        tip = path[-1] - path[-2]
        b.add(ball(rad[-1] * 1.10, rad[-1] * 1.10, rad[-1] * .7, 14, 8), T(*path[-1]), P, "skin", "trunk2")
        b.add(ball(rad[-1] * .36, rad[-1] * .3, rad[-1] * .4, 8, 6), T(*(path[-1] + tip.normalized() * rad[-1] * .62)), hexc("#5d2f33"), "leather", "trunk2")
        b.add(ball(r * .50, r * .42, r * .20, 18, 10), T(0, r * .52, z - r * .74), mix(G, D, .25), "skin", "jaw", angle=80)
        b.add(ball(r * .40, r * .34, r * .09, 16, 8), T(0, r * .56, z - r * .60), hexc("#7a2a34"), "skin", "jaw")
        for k, s in ((1, "r"), (-1, "l")):
            def fan(u, v, k=k):
                """Hinged beside the cheek, round at the top, pointed at the bottom, a wavy rim that rolls forward."""
                a = math.radians(112 - 205 * v)
                far = r * 1.36 * (.30 + .70 * smooth(0, .20, v)) * (.86 + .26 * math.sin(v * math.pi) ** .8 + .16 * gauss(v - .80, .10) - .20 * smooth(.86, 1, v)) * (1 + .018 * math.sin(v * 40))
                q = u ** .92
                x, zz = .10 * r + math.cos(a) * far * q, math.sin(a) * far * q
                y = -r * (.34 * q * q + .07 * math.sin(q * 5 + v * 9) * q) + r * .13 * smooth(.80, 1, q)
                return Vector((k * (r * .78 + max(-.02, x)), -r * .02 + y, z + r * .10 + zz))
            root = Vector((k * r * .78, 0, z + r * .10))
            b.add(sheet(fan, 12, 34, r * .085), None, lambda p, n, root=root: mix(mix(G, D, .22), P, .60 * smooth(r * 1.25, r * .35, (p - root).length)) if n.y > .1 else mix(G, D, .32), "skin", near(self.B, ["head", "ear_" + s], 7), angle=85, ao=.7)
            way = smooth_path([(k * r * .42, r * .70, z - r * .46), (k * r * .60, r * 1.14, z - r * .78), (k * r * .66, r * 1.56, z - r * .74), (k * r * .60, r * 1.84, z - r * .42)], 10)
            tusk(b, way, r * .155, None, 12, mirror=False, mat="skin", bone="head")
            b.add(tube([way[1], way[2]], [r * .185, r * .180], 12, caps=False), None, GOLD, "armor", "head")
            at = self.front(.48 * k, .13)
            M = T(at.x, at.y - r * .07, at.z) @ R('Z', -24 * k)
            b.add(ball(r * .195, r * .155, r * .215, 16, 12), M, hexc("#fbf6ee"), "skin", "head", angle=80, ao=.4)
            b.add(ball(r * .105, r * .05, r * .122, 14, 8), M @ T(-.008 * k, r * .118, -.004), self.c.get("eyes", hexc("#6b3f1c")), "skin", "head")
            b.add(ball(r * .055, r * .04, r * .070, 10, 6), M @ T(-.009 * k, r * .143, -.004), BLACK, "leather", "head")
            b.add(ball(r * .026, r * .02, r * .030, 8, 6), M @ T(.010, r * .172, r * .045), WHITE, "glow", "head")
            for size, off, up in ((1.16, .045, True), (1.12, -.085, False)):
                lid = ball(r * .195 * size, r * .155 * size * 1.2, r * .215 * size, 16, 12)
                bmesh.ops.bisect_plane(lid, geom=lid.verts[:] + lid.edges[:] + lid.faces[:], plane_co=(0, 0, r * off), plane_no=(.12 * k, 0, -1) if up else (0, 0, 1), clear_outer=True)
                b.add(lid, M, mix(G, D, .45 if up else .2), "skin", "head", angle=70)
            brow = [self.front(x * k, q, .10) for x, q in ((.20, .37), (.38, .49), (.58, .48), (.74, .36))]
            self.strand(brow, .040, self.c["hair"], None, ref=(0, 1, 0), flat=.7)

    def gait(self, p, t):
        """The trunk swings against the walk and the ears flap."""
        a = math.sin(t * math.tau)
        p["trunk1"], p["trunk2"] = (4 + 4 * math.cos(2 * t * math.tau), 9 * a, 0), (6, 12 * a, 0)
        p["ear_l"], p["ear_r"] = (0, 0, 10 * math.sin(2 * t * math.tau)), (0, 0, -10 * math.sin(2 * t * math.tau))
        return p

    def more_clips(self, st, run_fn, strike):
        order = ({"arm_l": (150, 20, 0), "fore_l": (60, 0, 0), "chest": (6, 0, 10), "head": (10, 0, 0), "trunk1": (30, 0, 0)},
                 {"arm_l": (168, 8, 0), "fore_l": (4, 0, 0), "arm_r": (-14, -24, 0), "chest": (10, 0, 16), "spine": (6, 0, 0), "head": (16, 0, 0), "trunk1": (62, 0, 0), "trunk2": (50, 0, 0), "hips": (0, 0, 0, 0, 0, .03)},
                 {"arm_l": (150, 14, 0), "fore_l": (16, 0, 0), "chest": (6, 0, 10), "head": (12, 0, 0), "trunk1": (36, 0, 0), "trunk2": (26, 0, 0)})
        sit = {**st, "thigh_l": (74, 26, 0), "thigh_r": (74, -26, 0), "shin_l": (-78, 0, 0), "shin_r": (-78, 0, 0), "spine": (-16, 0, 0), "arm_l": (60, 6, 0), "arm_r": (150, -30, 0), "fore_l": (30, 0, 0), "fore_r": (20, 0, 0), "head": (14, 0, 0), "trunk1": (52, 0, 0), "trunk2": (44, 0, 0)}
        def ride(t):
            q = math.sin(t * math.tau * 3)
            return {**sit, "hips": (0, 0, 0, 0, 0, .05 * q), "arm_r": (150 + 14 * q, -30, 0), "ear_l": (0, 0, 34), "ear_r": (0, 0, -34)}
        return [("cleared_for_takeoff", .8, strike(*order), 1), ("jumbo_jet", 1.0, ride, 1)]


def oran():
    suit, suit_d, silver, sky, hide = hexc("#f07f1c"), hexc("#b9540c"), hexc("#dfe6ee"), hexc("#38a8ea"), hexc("#6b4228")
    G = Elephant.GREY
    h = Elephant("oran", 1.12, sw=.385, chest=.38, belly=.43, hip=.33, arm=.128, leg=.155, head=.36, hand=.15, skin=G, hair=hexc("#33241c"), top=suit, pants=suit, boots=hexc("#4b382c"), sleeve=G, gloves=hexc("#9a6236"), cuff=hexc("#9a6236"), collar=suit_d, eyes=hexc("#7a4a20"))
    b, r, z = h.b, h.hr, h.hz
    P = near(h.B, ["hips", "spine", "chest"], 5)
    # The overall: silver stripes around the body, over the shoulders and around the legs, short rolled sleeves, a zip.
    b.add(lathe([(.404, 0), (.418, .008), (.408, .058), (.394, .064)], 26, 1, .745, cap=False), T(0, 0, 1.115), silver, "armor", P, angle=70)
    for k, s in ((1, "r"), (-1, "l")):
        b.add(tube(smooth_path([(.185 * k, .315, 1.03), (.20 * k, .285, 1.22), (.195 * k, .262, 1.38), (.17 * k, .13, 1.515), (.17 * k, -.12, 1.50), (.19 * k, -.27, 1.34), (.19 * k, -.30, 1.10)], 18), [.030] * 19, 8, .45), None, silver, "armor", P, angle=70)
        b.add(limb([(.27 * k, 0, 1.43), (.375 * k, 0, 1.425), (.468 * k, -.02, 1.265)], [.12, .192, .182], 16, 9, [(.8, .25, .05)], 5, k), None, grad(suit_d, suit, 1.22, 1.45), "cloth", "arm_" + s, angle=80)
        b.add(limb([(.458 * k, -.018, 1.285), (.474 * k, -.022, 1.245)], [.196, .194], 16, 2), None, suit_d, "cloth", "arm_" + s, angle=50)
        b.add(lathe([(.158, 0), (.166, .008), (.166, .046), (.158, .054)], 16, cap=False), T(.33 * .735 * k, .012, .44) @ R('Y', -3 * k), silver, "armor", "shin_" + s, angle=70)
    b.add(tube([(0, .330, 1.02), (0, .308, 1.22), (0, .292, 1.40)], [.012] * 3, 6), None, GOLD, "armor", P)
    b.add(plate([(-.055, -.05), (.055, -.05), (.055, .05), (-.055, .05)], .02, .006), T(.105, .292, 1.345) @ R('X', 4), sky, "cloth", "chest")
    pine = [(0, .115), (.050, .040), (.022, .040), (.066, -.030), (.028, -.030), (.080, -.105), (.016, -.105), (.016, -.145), (-.016, -.145), (-.016, -.105), (-.080, -.105), (-.028, -.030), (-.066, -.030), (-.022, .040), (-.050, .040)]
    # Tool belt with pouches, screwdrivers, a hammer and the little pine tree.
    h.belt(hide, GOLD, .352)
    for x, y, a in ((.285, .13, -60), (-.285, .13, 60), (.31, -.10, -105)):
        b.add(box(.13, .07, .15, .02), T(x, y, .80) @ R('Z', a), mix(hide, BLACK, .15), "leather", "hips")
        b.add(box(.14, .08, .045, .014), T(x, y, .925) @ R('Z', a), hide, "leather", "hips")
    for x, y, col in ((.255, .175, hexc("#d8352a")), (.305, .085, hexc("#f3c63a")), (-.30, .10, hexc("#2f8fe0"))):
        b.add(lathe([(.018, 0), (.024, .02), (.022, .085), (.012, .10)], 9), T(x, y, .965), col, "leather", "hips")
    b.add(tube([(-.245, .215, .93), (-.25, .245, .885)], [.004] * 2, 5), None, WHITE, "cloth", "hips")
    b.add(plate(pine, .022, .006), T(-.252, .262, .775) @ R('Z', 34) @ S(.80), hexc("#2fbf5b"), "cloth", "hips")
    # A sky-blue pilot scarf.
    b.add(lathe([(.17, -.03), (.235, -.01), (.258, .045), (.232, .10), (.17, .11)], 24, 1, .92), T(0, .005, 1.485), lambda p, n: mix(sky, WHITE, .10 + .10 * math.sin(p.z * 160)), "cloth", "chest", angle=70)
    for x, l, w in ((-.10, 1.0, .095), (.06, .74, .080)):
        b.add(limb([(x, -.19, 1.52), (x * 1.5, -.36, 1.40), (x * 1.9, -.46, 1.40 - .30 * l), (x * 2.2, -.50, 1.40 - .62 * l)], [w * .5, w, w * 1.05, w * .9], 10, 9, flat=.22, ref=(0, 1, .3)), None, lambda p, n: mix(sky, hexc("#1f6fb4"), smooth(1.4, .8, p.z)), "cloth", near(h.B, ["chest", "cape1", "cape2"], 5), angle=80)
    # Aviator cap and goggles.
    cap = ball(r * 1.075, r * 1.06, r * 1.06, 26, 18)
    bmesh.ops.bisect_plane(cap, geom=cap.verts[:] + cap.edges[:] + cap.faces[:], plane_co=(0, 0, r * .40), plane_no=(0, .34, -1), clear_outer=True)
    b.add(cap, T(0, -.004, z + .008), grad(mix(hide, BLACK, .2), hide, z + r * .3, z + r), "leather", "head", angle=70)
    b.add(tube([Vector((0, math.cos(a) * r * 1.075, z + .008 + math.sin(a) * r * 1.085)) for a in (math.radians(34 + 11 * i) for i in range(12))], [.014] * 12, 6), None, hexc("#c08a55"), "leather", "head")
    b.add(tube([Vector((math.sin(a) * r * .925, math.cos(a) * r * .915, z + r * (.60 + .02 * math.cos(a)))) for a in (math.tau * i / 28 for i in range(29))], [.030] * 29, 8), None, BLACK, "leather", "head")
    for k in (1, -1):
        M = T(k * r * .36, r * .80, z + r * .70) @ R('Z', -16 * k) @ R('X', -58)
        b.add(lathe([(r * .24, -.02), (r * .315, 0), (r * .330, .030), (r * .300, .058), (r * .245, .052), (r * .245, .03)], 20), M, hexc("#d9a441"), "armor", "head", angle=60)
        b.add(lathe([(r * .25, .030), (r * .20, .052), (r * .10, .066), (0, .070)], 18), M, hexc("#58c8ff"), "mirror", "head", angle=80)
        b.add(plate([(-r * .16, .10), (-r * .06, .14), (r * .10, -.05), (0, -.09)], .006, .002), M @ T(-.01, 0, .066) @ R('X', 90) @ S(.55), WHITE, "glow", "head")
    b.add(tube([(-r * .10, r * 1.00, z + r * .80), (r * .10, r * 1.00, z + r * .80)], [.018] * 2, 7), None, hexc("#d9a441"), "armor", "head")
    for k in (1, -1):  # Side flaps of the cap, each with a radio cup.
        b.add(limb([(k * r * .90, r * .30, z + r * .42), (k * r * 1.00, r * .30, z + r * .12), (k * r * .985, r * .34, z - r * .20), (k * r * .87, r * .42, z - r * .50)], [r * .17, r * .20, r * .17, r * .08], 12, 10, flat=.34, ref=(k, .25, 0)), None, grad(mix(hide, BLACK, .3), hide, z - r * .5, z + r * .4), "leather", "head", angle=80)
        b.add(lathe([(0, -.02), (r * .17, -.02), (r * .21, .0), (r * .20, .030), (r * .13, .046), (0, .048)], 18), T(k * r * 1.045, r * .31, z + r * .05) @ R('Y', 90 * k), hexc("#d9a441"), "armor", "head", angle=50)
        b.add(lathe([(0, .046), (r * .11, .046), (r * .09, .058), (0, .060)], 14), T(k * r * 1.045, r * .31, z + r * .05) @ R('Y', 90 * k), sky, "armor", "head", angle=50)
    # An engine on his back: cowling, propeller and two short riveted wings.
    E = T(0, -.36, 1.20)
    b.add(lathe([(.10, -.17), (.150, -.15), (.168, -.06), (.168, .08), (.140, .16), (.08, .19), (0, .195)], 20), E @ R('X', 90), lambda p, n: hexc("#d23a2c") if p.y < -.42 else silver, "armor", "chest", angle=50)
    b.add(lathe([(.052, 0), (.045, .05), (0, .095)], 12), E @ T(0, -.19, 0) @ R('X', 90), GOLD, "armor", "chest")
    for i in range(3):
        b.add(plate([(-.018, .02), (-.045, .15), (-.030, .30), (.012, .31), (.034, .16), (.018, .02)], .016, .005), E @ T(0, -.215, 0) @ R('Y', 120 * i + 20), hexc("#3b2f2a"), "leather", "chest")
    for k in (1, -1):
        W = E @ T(.13 * k, .03, .02) @ R('Z', 16 * k) @ R('Y', -14 * k)
        b.add(plate([(0, -.10), (.40 * k, -.045), (.47 * k, .0), (.42 * k, .06), (0, .12)][::k], .045, .014), W @ R('X', 90), lambda p, n: suit if abs(p.x) > .42 else silver, "armor", "chest", angle=50)
        for i in range(4):
            b.add(ball(.008, .008, .006, 6, 4), W @ T((.07 + .09 * i) * k, .0, .026), STEEL_D, "armor", "chest")
    # The wrench of a giant, and the wand that says who flies.
    M = h.in_hand() @ R('X', -90 + 14) @ T(0, 0, -.32)
    b.add(plate([(-.030, 0), (.030, 0), (.044, .20), (.034, .86), (-.034, .86), (-.044, .20)], .052, .016), M, STEEL, "armor", "hand_r", angle=50)
    b.add(plate([(-.012, .48), (.012, .48), (.010, .80), (-.010, .80)], .060, .004), M, mix(STEEL, STEEL_D, .4), "armor", "hand_r")
    jaw = [(-.034, .82), (-.135, .93), (-.150, 1.06), (-.105, 1.18), (-.052, 1.20), (-.052, 1.05), (.052, 1.05), (.052, 1.20), (.105, 1.18), (.150, 1.06), (.135, .93), (.034, .82)]
    b.add(plate(list(reversed(jaw)), .085, .020), M, lambda p, n: mix(STEEL, WHITE, .25), "armor", "hand_r", angle=50)
    b.add(lathe([(.045, 0), (.082, 0), (.082, .06), (.045, .06)], 18), M @ T(0, .03, -.07) @ R('X', 90), STEEL, "armor", "hand_r", angle=50)
    b.add(tube([M @ Vector((0, 0, .20)), M @ Vector((0, 0, .44))], [.052, .050], 10), None, suit, "leather", "hand_r")
    N = h.in_hand("l") @ R('X', -90 + 30) @ T(0, 0, -.06)
    b.add(lathe([(.026, 0), (.030, .02), (.028, .15), (.036, .16), (.036, .19)], 12), N, BLACK, "leather", "hand_l")
    b.add(lathe([(.034, .19), (.040, .21), (.036, .52), (.022, .56), (0, .57)], 14), N, hexc("#ff7a1e"), "glow", "hand_l", angle=80)
    h.animate(THROW, None, {"arm_l": (20, 16, 0), "arm_r": (16, -16, 0), "fore_l": (54, 0, 0), "fore_r": (44, 0, 0), "thigh_l": (10, 9, 0), "thigh_r": (-2, -9, 0), "trunk1": (4, 0, 0), "trunk2": (10, 0, 0)}, .45)
    h.finish()


# --- Rotem ---
_BALL = {"spine": (-52, 0, 0), "chest": (-44, 0, 0), "head": (-46, 0, 0), "arm_l": (86, 16, 0), "arm_r": (86, -16, 0), "fore_l": (96, 0, 0), "fore_r": (96, 0, 0),
         "thigh_l": (112, 10, 0), "thigh_r": (112, -10, 0), "shin_l": (-128, 0, 0), "shin_r": (-128, 0, 0), "quills": (-14, 0, 0), "tail": (-30, 0, 0)}
# He calls her down from the sky with both arms, his mouth wide open.
ULTS["rotem"] = ({"arm_l": (70, 40, 0), "arm_r": (70, -40, 0), "fore_l": (100, 0, 0), "fore_r": (100, 0, 0), "spine": (-22, 0, 0), "chest": (-10, 0, 0), "head": (-6, 0, 0), "hips": (0, 0, 0, 0, 0, -.16), "thigh_l": (40, 10, 0), "shin_l": (-66, 0, 0), "thigh_r": (36, -10, 0), "shin_r": (-66, 0, 0)},
                 {"arm_l": (24, 136, 0), "arm_r": (24, -136, 0), "fore_l": (8, 0, 0), "fore_r": (8, 0, 0), "spine": (14, 0, 0), "chest": (12, 0, 0), "head": (28, 0, 0), "jaw": (-34, 0, 0), "quills": (-26, 0, 0), "tail": (30, 0, 0), "hips": (0, 0, 0, 0, 0, .10), "thigh_l": (6, 8, 0), "thigh_r": (0, -8, 0)},
                 {"arm_l": (104, 12, 0), "arm_r": (104, -12, 0), "fore_l": (6, 0, 0), "fore_r": (6, 0, 0), "spine": (-14, 0, 0), "chest": (-6, 0, 0), "head": (14, 0, 0), "jaw": (-24, 0, 0), "quills": (-12, 0, 0), "hips": (0, 0, 0, 0, .10, -.08), **_LUNGE})
# The belly goes one way and the quills the other.
DANCES["rotem"] = (2.0, {"arm_l": (16, 116, 0), "arm_r": (16, -116, 0), "fore_l": (22, 0, 0), "fore_r": (22, 0, 0), "head": (10, 0, 0)},
                   [("hips", 3, .10, 2, 0), ("hips", 1, 11, 2, 0), ("hips", 5, .06, 2, 0, "hop"), ("chest", 1, -9, 2, 0), ("spine", 2, 12, 2, .1), ("head", 1, 13, 2, .1), ("arm_l", 1, 26, 2, 0), ("arm_r", 1, 26, 2, .0), ("fore_l", 1, 20, 4, 0), ("fore_r", 1, 20, 4, .5),
                    ("quills", 2, 12, 2, .3), ("tail", 2, 34, 2, .2), ("jaw", 0, -20, 4, 0, "up")] + _STEP)


class Porcupine(Hero):
    """A porcupine on the same skeleton: a hood of shaggy quills around a round bare face, long quills on the back, buck teeth."""
    people = False
    BALL, SOLE = .20, (-.12, .28)
    gait_style = dict(front=.38, back=-.30, stand=.40, time=.62, low=.090, bounce=.026, lean=6, lift=.25, kick=.16, twist=.9, sway=.030, roll=.75)
    HIDE, PAW = hexc("#935a3a"), hexc("#38261e")
    ROOT, STRAW = hexc("#7c6346"), hexc("#ecd6a4")
    LEMON, PITH, LEAF = hexc("#ffd92a"), hexc("#fff6cf"), hexc("#4fae3a")

    def extra_bones(self):
        z, r = 1.62 + self.hr * .86, self.hr
        return {"jaw": ((0, r * .25, z - r * .40), (0, r * 1.05, z - r * .62), "head"), "quills": ((0, -.20, 1.34), (0, -.62, 1.62), "chest"), "tail": ((0, -.30, .92), (0, -.72, .86), "hips")}

    def quill(self, p, d, l, w=.020, bone="quills", tip=None, bend=.06):
        """A long one: dark, straw, dark, and lemon at the tip."""
        p, d = Vector(p), Vector(d).normalized()
        way = [p, p + d * l * .35 + Vector((0, 0, bend * l * .5)), p + d * l * .70 + Vector((0, 0, bend * l)), p + d * l + Vector((0, 0, bend * l * .6))]
        dark, tip = hexc("#3a281f"), tip or self.LEMON
        def bands(q, n):
            t = (q - p).dot(d) / l
            return mix(mix(mix(dark, self.STRAW, smooth(.20, .30, t)), dark, smooth(.48, .56, t)), tip, smooth(.70, .78, t))
        self.b.add(limb(way, [w * .8, w, w * .72, w * .06], 5, 9), None, bands, "hair", bone, angle=80, ao=.7)

    def tuft(self, way, w, col, tipc, ref, bone):
        """A lock of coarse fur: thick at the root, thin as a needle at the end."""
        a, d = Vector(way[0]), Vector(way[-1]) - Vector(way[0])
        self.b.add(limb(way, [w * v for v in ((.95, 1.0, .62, .05) if len(way) == 4 else (1.0, .80, .05))], 4, 3, flat=.55, ref=ref), None,
                   lambda p, n: mix(mix(col, BLACK, .18), tipc, smooth(.05, .95, (p - a).dot(d) / d.length_squared)), "hair", bone, angle=80, jitter=.09, ao=.75)

    def lemon(self, M, s, bone, mat="leather"):
        """One lemon, s high, standing on the origin of M."""
        self.b.add(lathe([(0, -.02), (.10, 0), (.13, .06), (.27, .17), (.345, .34), (.355, .50), (.31, .68), (.19, .83), (.11, .90), (.075, .98), (0, 1.0)], 16), M @ S(s), lambda p, n: mix(self.LEMON, hexc("#f0a81a"), .45 * smooth(.2, -1, n.z)), mat, bone, angle=80, ao=.6)

    def slice(self, M, s, bone):
        """A slice of lemon of radius s that faces +Y."""
        b = self.b
        b.add(lathe([(0, -.012), (s * .96, -.012), (s, 0), (s * .96, .016), (s * .86, .020), (0, .020)], 26), M @ R('X', -90), lambda p, n: self.LEMON if (M.inverted() @ p).length > s * .90 else self.PITH, "leather", bone, angle=60)
        for i in range(8):
            a = math.tau * i / 8
            wedge = [(math.cos(a + o) * s * q, math.sin(a + o) * s * q) for q, o in ((.14, .36), (.76, .06), (.80, .20), (.81, .39), (.80, .58), (.76, .72))]
            b.add(plate(wedge, .016, .004), M @ T(0, .022, 0), hexc("#ffe75c"), "glow", bone)

    def boot(self, s, k, leg, hip, col):
        """Bare feet: broad, dark, with claws."""
        b, D, kw = self.b, self.PAW, dict(mat="skin", bone="shin_" + s)
        x = hip * .76 * k
        b.add(limb([(hip * .74 * k, -.01, .40), (hip * .75 * k, -.005, .22), (x, .0, .07)], [leg * 1.02, leg * .92, leg * .88], 14, 7), None, grad(D, mix(D, self.ROOT, .8), .05, .36), angle=80, **kw)
        turn = T(x, .06, .058) @ R('Z', -13 * k)
        foot = ball(.130, .205, .084, 16, 10)
        for v in foot.verts:
            v.co.x *= 1 + .22 * smooth(-.1, .2, v.co.y)
            v.co.z = max(-.052, v.co.z)
        b.add(foot, turn, mix(D, self.HIDE, .22), angle=80, **kw)
        for i in range(4):
            a = (i - 1.5) * .072
            b.add(ball(.042, .052, .042, 10, 7), turn @ T(a, .180 - abs(i - 1.5) * .014, -.012), D, angle=80, **kw)
            b.add(limb([(a, .205, .004), (a * 1.05, .262, .008), (a * 1.08, .298, -.030)], [.019, .015, .002], 7, 5), turn, hexc("#b9a37c"), "leather", "shin_" + s)
        for row, (zz, n, far) in enumerate(((.56, 12, .055), (.46, 12, .052), (.36, 12, .046), (.27, 11, .036))):
            for i in range(n):
                a = math.tau * (i + .5 * row) / n
                c, q = math.cos(a), math.sin(a)
                o = Vector((hip * .73 * k, .015, 0))
                self.tuft([o + Vector((c * leg * .8, q * leg * .8, zz)), o + Vector((c * (leg + far), q * (leg + far), zz - .06)), o + Vector((c * (leg + far * .9), q * (leg + far * .9), zz - .17))], .046, self.ROOT, mix(self.STRAW, self.ROOT, .25), (c, q, 0), "shin_" + s)

    def face(self):
        b, r, H, D = self.b, self.hr, self.HIDE, self.PAW
        z = self.hz = 1.62 + r * .86
        snout = lambda x, q: .27 * gauss(x, .46) * gauss(q + .26, .32) + .05 * gauss(abs(x) - .50, .22) * gauss(q + .22, .24)
        def surf(x, q, out=0.0):
            """A place on his face: x to the side, q up, both in radii."""
            y = math.sqrt(max(0, 1 - x * x - q * q))
            n = Vector((x * .8, y + .25, q * .5)).normalized()
            return Vector((x * (1.02 + .13 * gauss(q + .40, .36)), y * .93 + snout(x, q), q * .98)) * r + n * out * r + Vector((0, 0, z))
        self.front = surf
        skull = ball(1, 1, 1, 44, 30)
        for v in skull.verts:
            x, y, q = v.co
            v.co = Vector((x * (1.02 + .13 * gauss(q + .40, .36)), y * .93 + (snout(x, q) * smooth(0, .35, y) if y > 0 else 0), q * .98)) * r
        chin = lambda p: smooth(-.42, -.62, (p.z - z) / r) * smooth(.15, .60, p.y / r) * gauss(p.x / r, .62)
        warm, light = mix(H, BLUSH, .35), mix(H, hexc("#d49a6c"), .40)
        def tone(p, n):
            x, q = abs(p.x) / r, (p.z - z) / r
            if p.y < 0:
                return self.ROOT
            t = mix(H, light, .8 * gauss(x, .40) * gauss(q + .30, .26))
            t = mix(t, warm, .7 * gauss(x - .52, .17) * gauss(q + .12, .15))
            return mix(t, mix(H, D, .55), .55 * gauss(x - .37, .24) * gauss(q - .27, .24))
        b.add(skull, T(0, 0, z), tone, "skin", lambda p: {"head": 1 - chin(p), "jaw": chin(p)}, angle=180, ao=.5)
        # The mouth: one corner higher than the other, and it opens with the jaw.
        W = .46
        top = lambda x: -.40 + .62 * x * x + .13 * x
        low = lambda x: top(x) - .23 * max(0, 1 - (x / W) ** 2) ** .62
        def gape(u, v):
            x = (2 * u - 1) * W
            return surf(x, top(x) + (low(x) - top(x)) * v, .012)
        n_mouth = lambda p: {"jaw": min(1, max(0, (top(p.x / r / 1.1) - (p.z - z) / r) / .20)), "head": 1 - min(1, max(0, (top(p.x / r / 1.1) - (p.z - z) / r) / .20))}
        b.add(sheet(gape, 22, 6, r * .02), None, hexc("#4a1016"), "skin", n_mouth, angle=180, ao=.2)
        b.add(ball(r * .18, r * .045, r * .055, 14, 8), T(*surf(.02, low(.02) + .040, .008)), hexc("#e0696f"), "skin", "jaw", angle=80, ao=.2)
        xs = [W * (i / 6 - 1) * 1.03 for i in range(13)]
        b.add(limb([surf(x, top(x) + .014, .018 + .020 * (1 - (x / W / 1.03) ** 2)) for x in xs], [r * v for v in [.012] + [.034] * 11 + [.012]], 7, 20), None, mix(H, D, .45), "skin", "head", angle=80, ao=.3)
        b.add(limb([surf(x * .97, low(x * .97) - .015, .022) for x in xs], [r * v for v in [.012] + [.040] * 11 + [.012]], 7, 20), None, light, "skin", "jaw", angle=80, ao=.3)
        # The teeth grow out from under the upper lip and lie inside the mouth: in front of its dark ground, behind the lip.
        for x, w, l, turn in ((-.082, .150, .145, 2), (.082, .155, .152, -2), (.232, .095, .092, -4), (-.226, .088, .086, 4)):
            q = top(x) - .010 - l * .5
            p, e = surf(x, q, .012), .06
            side, rise = (surf(x + e, q) - surf(x - e, q)).normalized(), (surf(x, q + e) - surf(x, q - e)).normalized()
            out = rise.cross(side).normalized()
            M = Matrix((side, out, side.cross(out))).transposed().to_4x4()
            M.translation = p + out * r * .026
            b.add(box(r * w, r * .030, r * l, r * .012, 2, .92), M @ R('Y', turn), lambda p, n: mix(hexc("#fff7e2"), hexc("#ecd9a8"), smooth(-.2, .9, n.z)), "skin", "head", angle=50, ao=.3)
        # The nose.
        nose = surf(0, -.05, .0)
        b.add(ball(r * .205, r * .125, r * .135, 18, 12), T(nose.x, nose.y, nose.z) @ R('X', -12), hexc("#2b1713"), "leather", "head", angle=180, ao=.3)
        for k in (-1, 1):
            b.add(ball(r * .042, r * .03, r * .034, 8, 6), T(r * .085 * k, nose.y + r * .098, nose.z - r * .055), BLACK, "leather", "head")
        b.add(ball(r * .046, r * .018, r * .024, 8, 6), T(-r * .065, nose.y + r * .098, nose.z + r * .070) @ R('X', 34), WHITE, "glow", "head")
        # Two big eyes. Each socket turns outwards with the face, so each eye turns back in by as much: both look at the same spot in front of him.
        R0 = r * .235
        for k, side, up, lid in ((-1, -15, 3, 33), (1, 15, 3, 33)):
            at = surf(.375 * k, .29)
            M = T(at.x, at.y - r * .085, at.z) @ R('Z', -13 * k)
            E = M @ S(1, .82, 1.14)
            b.add(ball(R0, R0, R0, 22, 16), E, lambda p, n: mix(hexc("#fbf7ee"), hexc("#cdbfb0"), smooth(.05, .24, (p.z - at.z) / r)), "skin", "head", angle=180, ao=.3)
            G = E @ R('Z', side) @ R('X', up)
            for rad, a, col, mat in ((1.012, 27, hexc("#3a1f12"), "skin"), (1.020, 23, hexc("#8a5427"), "skin"), (1.032, 13, hexc("#0b0a10"), "skin")):
                b.add(dome(R0 * rad, a), G, col, mat, "head", angle=180, ao=.1)
            b.add(dome(R0 * 1.050, 6.5, 8, 1), G @ R('Z', 11) @ R('X', 13), WHITE, "glow", "head")
            for size, el, sign, tilt in ((1.12, lid, 1, 7 * k), (1.10, -40, -1, 0)):
                t = ball(R0 * size, R0 * size, R0 * size, 18, 12)
                a = math.radians(el)
                bmesh.ops.bisect_plane(t, geom=t.verts[:] + t.edges[:] + t.faces[:], plane_co=(0, 0, 0), plane_no=(0, -math.sin(a) * sign, math.cos(a) * sign), clear_inner=True)
                b.add(t, E @ R('Y', tilt), mix(H, D, .38 if sign > 0 else .12), "skin", "head", angle=180, ao=.3)
            brow = [surf(x * k, q, .10) for x, q in ((.15, .52 + .04 * k), (.36, .665 + .05 * k), (.62, .57 + .05 * k))]
            self.strand(brow, r * .085, mix(D, H, .3), mix(self.ROOT, D, .3), ref=(0, 1, 0), flat=.7, rings=8)
            for i in range(3):  # Whiskers.
                p = surf(.36 * k, -.20 - .07 * i)
                b.add(limb([p, p + Vector((.30 * k, .07, .03 - .06 * i)) * r, p + Vector((.66 * k, .03, .02 - .15 * i)) * r], [r * .012, r * .010, r * .003], 5, 6), None, self.STRAW, "hair", "head")
            ear = Vector((.86 * k, .10, .50)) * r + Vector((0, 0, z))
            b.add(ball(r * .19, r * .10, r * .21, 14, 10), T(*ear) @ R('Z', -28 * k) @ R('Y', 26 * k), mix(H, D, .35), "skin", "head", angle=80)
            b.add(ball(r * .125, r * .06, r * .145, 12, 8), T(*ear) @ R('Z', -28 * k) @ R('Y', 26 * k) @ T(0, r * .062, 0), mix(H, hexc("#d98f78"), .6), "skin", "head", angle=80)
        self.hood()

    def hood(self):
        """Shaggy quills, combed back from the face; a few longer ones stand up on top."""
        r, z, rnd = self.hr, self.hz, random.Random(11)
        o = Vector((0, 0, z))
        def one(c, l, w, lift=.30, out=.0):
            d = (c + Vector((0, -.62, .10 + out - .95 * smooth(.25, 1, -c.y) * (1 - .5 * c.z)))).normalized()
            p = o + Vector((c.x * 1.04, c.y * .95, c.z)) * r * .95
            l *= r * rnd.uniform(.86, 1.16)
            turn = Vector((rnd.uniform(-.12, .12), rnd.uniform(-.10, .10), rnd.uniform(-.08, .08))) * l
            col = mix(self.ROOT, hexc("#4a3a30"), rnd.random() * .6)
            self.strand([p, p + c * l * lift + d * l * .20, p + c * l * lift * 1.35 + d * l * .60 + turn * .5, p + c * l * lift * 1.1 + d * l + turn], r * w, col, mix(self.STRAW, hexc("#ffe98a"), rnd.random() * .5), ref=c, flat=.65, segs=4, rings=4)
        for i in range(190):
            q, a = 1 - 2 * (i + .5) / 190, i * 2.39996
            f = math.sqrt(1 - q * q)
            c = Vector((math.sin(a) * f, math.cos(a) * f, q))
            if q < -.72 or c.y > 0 and (c.x / .86) ** 2 + ((c.z + .14) / .86) ** 2 < 1:
                continue
            one(c, .46 + .24 * smooth(.15, 1, q), .098)
        for i in range(35):  # The rim around the face.
            a = math.radians(-128 + 256 * i / 34)
            c = Vector((math.sin(a) * .90, .36, math.cos(a) * .88 - .04)).normalized()
            one(c, .40 + .16 * smooth(.1, 1, math.cos(a)), .092, .62, .12)
        for i in range(9):  # A crest that never lies down.
            x = (i - 4) / 4
            c = Vector((x * .52, .34 - .30 * (i % 2), .92)).normalized()
            one(c, .66 - .18 * abs(x), .088, .72, .55)

    def pelt(self, B, chest, belly, hip):
        """Fur in rows around the trunk, light in front and grey behind, and tufts along the arms."""
        P = near(B, ["hips", "spine", "chest"], 5)
        rnd = random.Random(5)
        line = [(p.x, p.z) for p, _ in spline([(v, 0, q) for v, q in ((hip * .55, .74), (hip, .82), (hip * 1.02, .93), (belly, 1.05), (chest * .96, 1.25), (chest, 1.38), (chest * .80, 1.48), (.15, 1.54))], [1] * 8, 40)]
        def rad(zz):
            return max((x for x, q in line if abs(q - zz) < .03), default=chest)
        for row in range(10):
            zz, n = 1.50 - .076 * row, 30
            for i in range(n):
                a = math.tau * (i + .5 * (row % 2)) / n + rnd.uniform(-.05, .05)
                c, q = math.cos(a), math.sin(a)
                e, l = Vector((c, q * .86, 0)).normalized(), rnd.uniform(.17, .22)
                p = Vector((c * rad(zz), q * rad(zz) * .74, zz))
                front = smooth(-.1, .75, q)
                col, tipc = mix(self.ROOT, hexc("#c29a63"), front), mix(mix(self.STRAW, self.ROOT, .30), hexc("#f3d596"), front)
                self.tuft([p - e * .02, p + e * .030 - Vector((0, 0, l * .28)), p + e * .044 - Vector((0, 0, l * .66)), p + e * .040 - Vector((0, 0, l))], .046, col, tipc, e, P)
        for s, k in (("r", 1), ("l", -1)):
            S0, E, W = (Vector((p[0] * k, p[1], p[2])) for p in (B["arm_" + "r"][0], B["fore_" + "r"][0], self.wrist))
            for j, (f, size) in enumerate(((.05, 1.35), (.24, 1.25), (.43, 1.12), (.60, 1.05), (.76, .95))):
                p = S0.lerp(E, f * 2) if f < .5 else E.lerp(W, f * 2 - 1)
                along = ((E - S0) if f < .5 else (W - E)).normalized()
                u = along.cross(Vector((0, 1, 0))).normalized()
                w = along.cross(u)
                for i in range(11):
                    a = math.tau * (i + .5 * (j % 2)) / 11
                    e = u * math.cos(a) + w * math.sin(a)
                    g, l = p + e * self.armr * size * .82, .19 * rnd.uniform(.85, 1.15)
                    self.tuft([g, g + e * .036 + along * l * .34, g + e * .050 + along * l * .7, g + e * .046 + along * l], .044, self.ROOT, mix(self.STRAW, self.ROOT, .2), e, ("arm_" if f < .5 else "fore_") + s)

    def gait(self, p, t):
        """A quick waddle: he leans over the foot that carries him, and everything on his back rattles."""
        c, s2 = math.cos(t * math.tau), math.sin(2 * t * math.tau)
        for bone, turn in (("hips", (0, 9 * c, 0, .035 * c)), ("chest", (0, -5 * c, 0)), ("head", (3 * s2, -7 * c, 0))):
            p[bone] = tuple(x + y for x, y in zip((tuple(p.get(bone, ())) + (0,) * 6)[:6], tuple(turn) + (0,) * (6 - len(turn))))
        p["quills"], p["tail"], p["jaw"] = (5 * s2, 0, 5 * c), (6 * s2, 0, 16 * c), (-4 - 3 * s2, 0, 0)
        return p

    def more_clips(self, st, run_fn, strike):
        pluck = ({"arm_r": (176, -14, 0), "fore_r": (104, 0, 0), "chest": (18, 0, -42), "spine": (14, 0, -14), "head": (4, 0, 30), "arm_l": (92, 6, 0), "fore_l": (14, 0, 0), "quills": (-16, 0, 0), "hips": (0, 0, 0, 0, -.14, -.02), "thigh_l": (46, 4, 0), "shin_l": (-60, 0, 0)},
                 {"arm_r": (98, 6, 18), "fore_r": (4, 0, 0), "hand_r": (-16, 0, 0), "chest": (-20, 0, 44), "spine": (-24, 0, 14), "head": (22, 0, -34), "jaw": (-22, 0, 0), "arm_l": (-44, 34, 0), "quills": (10, 0, 0), "hips": (0, 0, 0, 0, .30, -.12), **_LUNGE},
                 {"arm_r": (52, 16, 40), "fore_r": (12, 0, 0), "chest": (-20, 0, 46), "spine": (-22, 0, 16), "head": (20, 0, -36), "jaw": (-14, 0, 0), "arm_l": (-40, 34, 0), "hips": (0, 0, 0, 0, .26, -.10), **_LUNGE})
        whistle = ({"arm_l": (66, 0, -40), "fore_l": (100, 0, 0), "head": (10, 0, 0), "chest": (6, 0, 8), "arm_r": (10, -26, 0)},
                   {"arm_l": (70, 0, -44), "fore_l": (104, 0, 0), "head": (18, 0, 0), "chest": (12, 0, 10), "jaw": (-10, 0, 0), "arm_r": (6, -30, 0), "hips": (0, 0, 0, 0, 0, .05)},
                   {"arm_l": (92, 4, 0), "fore_l": (6, 0, 0), "head": (12, 0, 0), "chest": (-6, 0, -26), "spine": (-12, 0, -8), "jaw": (-22, 0, 0), "arm_r": (-10, -30, 0), "hips": (0, 0, 0, 0, .12, -.06), **_LUNGE})
        def roll(t):
            """Twice over the ground as a ball of quills."""
            tuck, turn = smooth(0, .14, t) * (1 - smooth(.76, .95, t)), smooth(.04, .84, t)
            p = {k: tuple(x + (y - x) * tuck for x, y in zip((tuple(st.get(k, ())) + (0,) * 6)[:6], (tuple(_BALL.get(k, ())) + (0,) * 6)[:6])) for k in set(st) | set(_BALL)}
            p["hips"] = (-720 * turn, 0, 0, 0, 0, -.025 - .24 * tuck + .10 * math.sin(math.pi * min(1, t / .8)))
            return p
        return [("lemon_quill", 1.0, strike(*pluck), 1), ("arias_hunt", 1.0, strike(*whistle), 1), ("roll_up", 1.0, roll, 1)]


def rotem():
    hide, root = Porcupine.HIDE, Porcupine.ROOT
    lemon, pith, leaf, strap = Porcupine.LEMON, Porcupine.PITH, Porcupine.LEAF, hexc("#6b4128")
    dims = dict(sw=.375, chest=.38, belly=.49, hip=.43)
    h = Porcupine("rotem", 1.10, arm=.118, leg=.135, head=.385, hand=.145, skin=hide, hair=root, top=mix(root, BLACK, .2), pants=mix(root, BLACK, .2), boots=Porcupine.PAW, sleeve=root, gloves=Porcupine.PAW, cuff=root, collar=lemon, hand_l="relaxed", **dims)
    b, r, z = h.b, h.hr, h.hz
    h.pelt(h.B, dims["chest"], dims["belly"], dims["hip"])
    # The long quills on his back.
    for row, (zz, n, l, up, far) in enumerate(((1.55, 7, .92, .95, 70), (1.43, 8, .98, .66, 84), (1.30, 7, .92, .42, 78), (1.16, 8, .80, .24, 84), (1.02, 7, .64, .08, 76))):
        for i in range(n):
            a = math.radians((2 * i / (n - 1) - 1) * far)
            c, q = math.sin(a), -math.cos(a)
            wide = .34 + .10 * smooth(1.4, 1.1, zz)
            h.quill((c * wide * .92, q * wide * .74, zz), (c * .95, q, up), l * (1 - .20 * abs(a) / 1.4) * (1.06 if (i + row) % 2 else .94), .027, "quills" if row < 4 else "hips")
    for i in range(11):  # A tail like a brush.
        a = (i - 5) * .19
        h.quill((math.sin(a) * .16, -.27, .90 - .02 * (i % 2)), (math.sin(a) * .9, -1, .10 - .34 * (i % 2)), .56 - .03 * abs(i - 5), .025, "tail")
    # A lemon scarf with a white hem.
    b.add(lathe([(.19, -.03), (.265, -.018), (.300, .020), (.285, .052), (.296, .070), (.262, .098), (.18, .105)], 26, 1, .94), T(0, .01, 1.480) @ R("X", -5), lambda p, n: mix(lemon, hexc("#e8a713"), .35 * smooth(.1, -.9, n.z) + .10 * math.sin(p.z * 150)), "cloth", "chest", angle=70)
    def bib(u, v):
        x = (2 * u - 1) * (1 - v) ** .85
        return Vector((x * .30, (.385 + .075 * smooth(0, .8, v)) * math.sqrt(max(.05, 1 - (x * .62) ** 2)), 1.50 - .29 * v - .05 * (1 - abs(x)) * (1 - v)))
    b.add(sheet(bib, 16, 9, .022), None, lambda p, n: mix(lemon, hexc("#eeb01c"), .5 * smooth(1.42, 1.22, p.z)), "cloth", "chest", angle=70)
    b.add(limb([bib(0, v / 12) for v in range(12)] + [bib(.5, .985)] + [bib(1, v / 12) for v in range(11, -1, -1)], [.015] * 25, 6, 34), None, pith, "cloth", "chest", angle=80)
    for u, v in ((.32, .16), (.68, .16), (.5, .40), (.38, .52), (.62, .52)):
        b.add(ball(.017, .010, .017, 8, 5), T(*(bib(u, v) + Vector((0, .012, 0)))), pith, "cloth", "chest", angle=80)
    b.add(ball(.055, .045, .050, 10, 8), T(0, -.262, 1.52), lemon, "cloth", "chest")
    # Straps: ammunition of the sour kind across the chest, a bag for her carrot on the hip.
    ring = [Vector((math.sin(a) * .545, math.cos(a) * .435, 1.215 + .235 * -math.sin(a + .15))) for a in (math.tau * i / 28 for i in range(29))]
    for p in ring:
        wide = .82 + .18 * smooth(1.42, 1.15, p.z)
        p.x, p.y = p.x * wide, p.y * wide
    P = near(h.B, ["hips", "spine", "chest"], 5)
    b.add(tube(ring, [.046] * 29, 8, .42, caps=False), None, strap, "leather", P, angle=70)
    for i, a in enumerate((-.62, -.30, .02, .34, .66)):
        p = Vector((math.sin(a) * .545, math.cos(a) * .435, 1.215 + .235 * -math.sin(a + .15)))
        wide = .82 + .18 * smooth(1.42, 1.15, p.z)
        M = T(p.x * wide, p.y * wide + .035, p.z - .055) @ R('Z', -math.degrees(a) * .8) @ R('Y', 24)
        if i % 2 == 0:
            h.lemon(M, .175, P)
            b.add(lathe([(.050, -.014), (.060, 0), (.050, .014)], 14, cap=False), M @ T(0, 0, .072), mix(strap, BLACK, .3), "leather", P)
        else:
            h.quill(M @ Vector((0, .01, -.10)), M.to_3x3() @ Vector((0, .05, 1)), .30, .015, P, bend=0)
    h.belt(strap, GOLD, .535, .845)
    h.slice(T(0, .455, .905), .115, "hips")
    bag = T(-.515, .10, .74) @ R('Z', 72)
    b.add(box(.23, .12, .22, .04, 2), bag, mix(strap, hexc("#c98a4a"), .45), "leather", "hips", angle=50)
    b.add(box(.25, .14, .11, .03, 2), bag @ T(0, .008, .075), mix(strap, hexc("#c98a4a"), .20), "leather", "hips", angle=50)
    b.add(ball(.022, .016, .022, 8, 6), bag @ T(0, .080, .035), GOLD, "armor", "hips")
    carrot = bag @ T(.045, -.01, .12) @ R('Y', 16)
    b.add(lathe([(0, .20), (.036, .195), (.045, .165), (.038, .08), (.028, 0)], 12), carrot, lambda p, n: mix(hexc("#ff8a1f"), hexc("#d85c0c"), .4 * (math.sin(p.z * 190) > .6)), "leather", "hips", angle=80)
    for i in range(5):
        a = math.tau * i / 5
        h.strand([carrot @ Vector((0, 0, .19)), carrot @ Vector((math.cos(a) * .03, math.sin(a) * .03, .26)), carrot @ Vector((math.cos(a) * .075, math.sin(a) * .075, .33))], .026, leaf, hexc("#a6e25a"), bone="hips", segs=5, rings=5)
    # A twig of the lemon tree behind the ear.
    twig = T(-r * .73, r * .76, z + r * .78) @ R('Z', 34) @ R('Y', -40)
    for turn, l in ((-46, .30), (18, .34), (74, .26)):
        blade = [(0, 0), (l * .20, l * .28), (l * .22, l * .58), (0, l), (-l * .22, l * .58), (-l * .20, l * .28)]
        b.add(plate(list(reversed(blade)), .016, .005), twig @ R('Y', turn) @ R('X', 16), lambda p, n: mix(leaf, hexc("#8fd84e"), .5 * smooth(0, 1, n.y)), "cloth", "head", angle=50)
    h.lemon(twig @ T(.03, .012, -.02) @ R('Y', 150), .150, "head")
    bloom = twig @ T(-.055, .050, .045)
    for i in range(5):
        a = math.tau * i / 5
        b.add(ball(.030, .012, .044, 8, 6), bloom @ R('Y', math.degrees(a)) @ T(0, 0, .040), WHITE, "cloth", "head", angle=80, ao=.3)
    b.add(ball(.020, .018, .020, 8, 6), bloom @ T(0, .012, 0), hexc("#ffc21a"), "glow", "head")
    # In his hand: the next one, with a lemon on it.
    M = h.in_hand() @ R('Z', -26) @ R('X', -90 - 12)
    dark = hexc("#3a281f")
    def bands(p, n):
        t = (M.inverted() @ p).z
        return mix(mix(mix(mix(dark, Porcupine.STRAW, smooth(-.36, -.30, t)), dark, smooth(-.06, .0, t)), Porcupine.STRAW, smooth(.26, .32, t)), hexc("#fff3a0"), smooth(.86, .96, t))
    b.add(limb([(0, 0, -.52), (0, 0, -.1), (0, 0, .45), (0, 0, 1.12)], [.020, .034, .032, .003], 9, 26), M, bands, "hair", "hand_r", angle=80, ao=.6)
    h.lemon(M @ T(0, 0, .50), .33, "hand_r")
    for turn in (-40, 60):
        b.add(plate([(0, 0), (-.05, .07), (-.052, .13), (0, .21), (.052, .13), (.05, .07)], .014, .004), M @ T(0, 0, .50) @ R('Z', turn) @ R('X', 118), leaf, "cloth", "hand_r", angle=50)
    h.animate(THROW, None, {"arm_l": (14, 24, 0), "arm_r": (18, -22, 0), "fore_l": (40, 0, 0), "fore_r": (54, 0, 0), "thigh_l": (9, 9, 0), "thigh_r": (-2, -9, 0), "jaw": (-3, 0, 0)}, .65)
    h.finish()


# --- Not a hero of his own: whoever Edgy calls with his ultimate ---
ULTS["yogev"] = ({"arm_l": (128, 10, 0), "fore_l": (40, 0, 0), "hand_l": (-96, 0, 0), "arm_r": (120, -30, 0), "fore_r": (50, 0, 0), "spine": (12, 0, 0), "chest": (8, 0, 0), "head": (6, 0, 0), "hips": (0, 0, 0, 0, 0, .34), "cape1": (-50, 0, 0), **_LEAP},
                 {"arm_l": (34, 4, 0), "fore_l": (44, 0, 0), "hand_l": (-52, 0, 0), "arm_r": (40, -52, 0), "fore_r": (60, 0, 0), "spine": (-26, 0, 0), "chest": (-6, 0, 0), "head": (28, 0, 0), "hips": (0, 0, 0, 0, .06, -.30), "thigh_l": (70, 16, 0), "shin_l": (-80, 0, 0), "thigh_r": (-8, -18, 0), "shin_r": (-60, 0, 0), "cape1": (-40, 0, 0)},
                 {"arm_l": (34, 6, 0), "fore_l": (48, 0, 0), "hand_l": (-60, 0, 0), "arm_r": (30, -40, 0), "fore_r": (60, 0, 0), "spine": (-16, 0, 0), "head": (18, 0, 0), "hips": (0, 0, 0, 0, .04, -.18), "thigh_l": (48, 14, 0), "shin_l": (-56, 0, 0), "thigh_r": (-6, -16, 0), "shin_r": (-36, 0, 0), "cape1": (-20, 0, 0)})
DANCES["yogev"] = (2.4, {"arm_r": (150, -30, 0), "fore_r": (20, 0, 0)}, [("arm_r", 1, 20, 2, 0), ("hips", 5, .06, 2, 0, "hop"), ("chest", 1, 6, 1, 0), ("head", 1, 8, 1, .2)] + _STEP)


class Guard(Hero):
    HOLD = {"arm_l": (34, 6, 0), "fore_l": (50, 0, 0), "hand_l": (-72, 0, 0)}

    def gait(self, p, t):
        """The great shield stays in front of him while he runs."""
        q = math.sin(t * math.tau * 2)
        return {**p, "arm_l": (36 + 3 * q, 6, 0), "fore_l": (54, 0, 0), "hand_l": (-66 - 3 * q, 0, 0)}


def yogev():
    navy, rose, white, pink = hexc("#4b5fb4"), hexc("#f9c6b2"), hexc("#fff4f8"), hexc("#ff8fb8")
    h = Guard("yogev", 1.24, sw=.43, chest=.42, belly=.36, hip=.30, arm=.14, leg=.165, head=.285, hand=.15, skin=hexc("#d9a27c"), hair=hexc("#2b1a14"), top=navy, pants=hexc("#3d4a8c"), boots=hexc("#5a5480"), sleeve=navy, gloves=hexc("#6a6296"), eyes=hexc("#5a3a1e"), cuff=rose, collar=pink,
              face=dict(brow=1.15, jaw=1.2, chin=1.1, nose=1.1, nose_w=1.1, lid=26, low=38, brow_w=1.25, smile=1.0, anger=0, teeth=.5))
    b, r, z = h.b, h.hr, h.hz
    # Short hair, combed up at the front.
    h.scalp(front=.42)
    h.full_beard(hexc("#2b1a14"), length=.28, moustache=.9, clumps=6, wide=.8)
    h.comb([(x, .60 - .25 * x * x, .72 - .26 * x * x, x * .24, .10, .44, x * .08, -.42, -.04, .28) for x in (-.54, -.18, .18, .54)] + [(x, .18, .92 - .34 * x * x, x * .26, -.20, .34, 0, -.34, -.18, .32) for x in (-.56, 0, .56)]
           + [(x, -.34, .86 - .34 * x * x, x * .12, -.42, .06, 0, -.10, -.36, .34) for x in (-.46, 0, .46)] + [(x, -.74, .46, x * .06, -.22, -.24, 0, .04, -.22, .33) for x in (-.40, 0, .40)])
    P = near(h.B, ["hips", "spine", "chest"], 5)
    h.cuirass([(.36, 1.0), (.385, 1.12), (.455, 1.32), (.43, 1.45), (.27, 1.53)], grad(hexc("#dfe3f2"), white, 1.0, 1.4), rose)
    # A heart that glows, in a frame of rose gold.
    heart = [(math.sin(a) ** 3 * .105, (13 * math.cos(a) - 5 * math.cos(2 * a) - 2 * math.cos(3 * a) - math.cos(4 * a)) / 16 * .105) for a in (math.tau * i / 26 for i in range(26))]
    b.add(plate([(x * 1.35, y * 1.35) for x, y in heart], .05, .012), T(0, .405, 1.345) @ R('X', -6), rose, "armor", "chest", angle=60)
    b.add(plate(heart, .08, .02), T(0, .415, 1.345) @ R('X', -6), hexc("#ff6fb4"), "glow", "chest", angle=60)
    h.spaulder(.30, white, rose, .02, spike=1); h.greaves(white, rose)
    h.bracer(white, rose, 1.4)
    h.belt(rose, hexc("#ff9ee0"), .375)
    for i in range(7):
        a = -120 + 40 * i
        front = abs(a) < 30
        b.add(plate([(-.15, 0), (.15, 0), (.19, -.40), (0, -.50), (-.19, -.40)], .03, .01), R('Z', a + 180) @ T(0, .31, .97) @ R('X', 14), grad(hexc("#1c2348"), pink if front else navy, .45, .95), "cloth",
              h.hang(.94, .30, .85) if not front else (lambda p: {"hips": .6, "cape2": .4}))
    h.cape(pink, rose, .74, 1.15, hexc("#c04a8c"))
    # The great mirror: as high as Edgy, a frame of rose gold and panes of glass.
    M = h.in_hand("l") @ T(.14, .22, .06)
    out = [(0, -.90), (.38, -.66), (.60, -.12), (.58, .40), (.36, .60), (0, .68), (-.36, .60), (-.58, .40), (-.60, -.12), (-.38, -.66)]
    frame = bmesh.new()
    rings = [[frame.verts.new((x * q, y, zz * q)) for x, zz in out] for q, y in ((1.0, -.03), (1.05, .02), (1.0, .075), (.86, .075), (.84, .02), (.86, -.03))]
    for A, B in zip(rings, rings[1:] + rings[:1]):
        for i in range(len(out)):
            j = (i + 1) % len(out)
            frame.faces.new((A[i], A[j], B[j], B[i]))
    bmesh.ops.recalc_face_normals(frame, faces=frame.faces[:])
    b.add(frame, M, rose, "armor", "hand_l", angle=40)
    b.add(plate([(x * .87, zz * .87) for x, zz in out], .05, .01), M @ T(0, .02, 0), hexc("#9fc0ea"), "mirror", "hand_l")
    for x, zz in out:  # The bars between the panes run to the heart in the middle.
        b.add(limb([(x * .20, .062, zz * .20), (x * .55, .070, zz * .55), (x * .88, .062, zz * .88)], [.024, .018, .020], 6, 5), M, rose, "armor", "hand_l", angle=80)
        b.add(ball(.040, .034, .040, 8, 6), M @ T(x * .95, .075, zz * .95), hexc("#ff8fd8"), "glow", "hand_l")
    b.add(plate([(x * 2.2, y * 2.2) for x, y in heart], .07, .015), M @ T(0, .085, 0), rose, "armor", "hand_l", angle=60)
    b.add(plate([(x * 1.7, y * 1.7) for x, y in heart], .12, .03), M @ T(0, .10, 0), hexc("#ff6fb4"), "glow", "hand_l", angle=60)
    for k in (-1, 1):  # Straps on the inside.
        b.add(tube([(-.20 - .30 * k * .5, -.03, .10), (-.20 - .30 * k * .5, -.10, 0), (-.20 - .30 * k * .5, -.03, -.10)], [.022] * 3, 7), M, hexc("#3a3550"), "leather", "hand_l")
    h.gait_style = dict(front=.42, back=-.38, stand=.42, time=.82, bounce=.040, sway=.045, lean=6, low=.115, lift=.28)
    h.animate(punch("r"), punch("r"), {**Guard.HOLD, "arm_r": (10, -24, 0), "fore_r": (44, 0, 0), "thigh_l": (14, 10, 0), "thigh_r": (-8, -12, 0)}, .5)
    h.finish()


class Sporty(Hero):
    """A tracksuit: soft trousers that end in a cuff, and trainers on a thick sole."""

    def extra_bones(self):
        """What comes and goes hangs on a bone of its own (see HeroProps.gd): the cap, the tefillin, the chair and the knife."""
        sw, top = self.sw, 1.62 + self.hr * .86
        m = lambda k: (k * (sw + .17), .15, .76)
        up = lambda p: (p[0], p[1], p[2] + .1)
        return {"head_cap": ((0, 0, top), (0, 0, top + .1), "head"), "head_tef": ((0, 0, top), (0, 0, top + .1), "head"),
                "hand_chair": (m(1), up(m(1)), "hand_r"), "hand_knife": (m(-1), up(m(-1)), "hand_l"),
                "arm_tef": ((-sw, 0, 1.42), (-sw, 0, 1.52), "arm_l"), "fore_tef": ((-sw - .13, -.03, 1.13), (-sw - .13, -.03, 1.23), "fore_l")}

    def boot(self, s, k, leg, hip, col):
        b, x = self.b, hip * .77 * k
        foot, shin = dict(mat="leather", bone="foot_" + s), dict(mat="cloth", bone="shin_" + s)
        pants, sole, mark = self.c["pants"], WHITE, self.c["mark"]
        at = T(hip * .75 * k, 0, 0)
        # The cuff of the trousers, a white sock, the shoe.
        b.add(lathe([(leg * .60, .135), (leg * .74, .140), (leg * .78, .165), (leg * .76, .195), (leg * .66, .205)], 16), at, mix(pants, BLACK, .45), angle=70, **shin)
        b.add(lathe([(leg * .56, .075), (leg * .60, .110), (leg * .58, .150)], 14), at, lambda p, n: WHITE, mat="cloth", bone=lambda p: {"foot_" + s: 1 - smooth(.07, .17, p.z), "shin_" + s: smooth(.07, .17, p.z)}, angle=70)
        M = T(x, .085, 0) @ R('Z', -7 * k)
        def last(a, q=1.0):  # The outline of a foot: a round heel, a waist, a broad ball.
            f = -math.cos(a)
            w = leg * (.66 + .20 * smooth(-.4, .6, f) - .10 * gauss(f + .1, .3))
            return Vector((math.sin(a) * w * q, f * leg * 1.60 * (q if f > 0 else 1), 0))
        ring = lambda q, z, tip=0: [last(math.tau * i / 22, q) + Vector((0, 0, z + tip * smooth(.3, 1, -math.cos(math.tau * i / 22)))) for i in range(22)]
        def skin(rows, close=True):
            bm = bmesh.new()
            vs = [[bm.verts.new(p) for p in row] for row in rows]
            for a, c in zip(vs, vs[1:]):
                for i in range(len(a)):
                    j = (i + 1) % len(a)
                    bm.faces.new((a[i], a[j], c[j], c[i]))
            if close:
                bm.faces.new(vs[0]); bm.faces.new(vs[-1])
            bmesh.ops.recalc_face_normals(bm, faces=bm.faces[:])
            return bm
        b.add(skin([ring(.90, 0, .012), ring(1.04, .006, .012), ring(1.07, .030, .010), ring(1.02, .052, .006), ring(.94, .054, .006)]), M, lambda p, n: mix(sole, hexc("#aeb9cc"), .55) if p.z < .012 else sole, angle=50, **foot)
        b.add(skin([ring(1.045, .026, .010), ring(1.082, .030, .010), ring(1.082, .038, .010), ring(1.045, .042, .010)], False), M, mark, angle=50, **foot)
        h = lambda f: .050 + leg * (.62 - .42 * smooth(-.15, .75, f) - .10 * smooth(.6, 1, f))
        rows = [ring(.97, .050, .006)]
        for t in (.35, .68, .90, 1.0):
            rows.append([Vector((p.x * (1 - .50 * t ** 2.4), p.y * (1 - .16 * t ** 3) - leg * .10 * t ** 3, .050 + (h(p.y / (leg * 1.6)) - .050) * math.sin(t * math.pi / 2))) for p in ring(.97, 0)])
        b.add(skin(rows), M, lambda p, n: mix(col, mix(col, BLACK, .18), smooth(.085 + leg * .9, .085 + leg * 1.1, p.y)), angle=70, **foot)
        b.add(limb([(0, -leg * .60, .165), (0, -leg * .05, .155), (0, leg * .55, .104)], [.040, .046, .036], 8, 6, flat=.40, ref=(0, .4, 1)), M, mix(col, hexc("#aeb9cc"), .5), angle=70, **foot)
        for i in range(4):
            y = leg * (.02 + .17 * i)
            z = h(y / (leg * 1.6)) + .012
            b.add(limb([(-.046, y, z - .014), (0, y + .004, z + .004), (.046, y, z - .014)], [.0085] * 3, 5, 6), M, mark, angle=80, **foot)
        b.add(limb([(0, -leg * 1.38, .085), (0, -leg * 1.34, .150), (0, -leg * 1.16, .176)], [.020, .018, .014], 6, 5, flat=.5), M, mark, angle=80, **foot)
        for side in (-1, 1):
            self.badge(M @ T(side * .19, -leg * .42, .096), (-side, 0, 0), .125, WHITE if sum(col[:3]) < 1.2 else mark, "foot_" + s, "leather", .004, side, 0)

    def badge(self, M, toward, size, col, bone, mat="cloth", out=.006, flip=1, back=.35):
        """The sign of a brand that does not exist: a hook with a wave in its tail and a cut right through it, looking the wrong way.
        It is laid on whatever lies in the direction `toward`."""
        b = self.b
        b.bm.normal_update()
        tree = BVHTree.FromBMesh(b.bm)
        toward = Vector(toward).normalized()
        side = toward.cross(Vector((0, 0, 1))).normalized() * -flip
        up = side.cross(toward).normalized()
        up = up if up.z > 0 else -up
        line = [(.46, .22, .014), (.475, .02, .075), (.36, -.13, .108), (.17, -.11, .098), (0, -.01, .074), (-.16, .060, .062), (-.30, .035, .050), (-.42, .080, .038), (-.54, .190, .010)]
        depth = None  # Where it hangs over an edge it stays as deep as beside it.
        for part in ((0, .58), (.63, 1)):
            bm, rows, count = bmesh.new(), [], 9
            for i in range(count + 1):
                t = (part[0] + (part[1] - part[0]) * i / count) * (len(line) - 1)
                j = min(len(line) - 2, int(t))
                p0, p1, p2, p3 = (Vector(line[max(0, min(len(line) - 1, j + o))]) for o in (-1, 0, 1, 2))
                f = t - j
                p = .5 * ((2 * p1) + (p2 - p0) * f + (2 * p0 - 5 * p1 + 4 * p2 - p3) * f * f + (3 * p1 - p0 - 3 * p2 + p3) * f ** 3)
                d = (p2 - p0) * (1 - f) + (p3 - p1) * f
                nx, ny = -d.y, d.x
                l = math.hypot(nx, ny) or 1
                row = []
                for w in (-1, 0, 1):
                    at = M @ Vector() + side * (p.x + nx / l * p.z * w) * size + up * (p.y + ny / l * p.z * w) * size
                    hit, normal, _, _ = tree.ray_cast(at - toward * back, toward, 1.0)
                    if hit is not None:
                        depth = (hit - at).dot(toward)
                    row.append(bm.verts.new(at + toward * ((depth or 0) - out)))
                rows.append(row)
            for r0, r1 in zip(rows, rows[1:]):
                for k in range(2):
                    bm.faces.new((r0[k], r0[k + 1], r1[k + 1], r1[k]))
            bm.normal_update()
            for face in bm.faces:
                if face.normal.dot(toward) > 0:
                    face.normal_flip()
            b.add(bm, None, lambda p, n: col, mat, bone, angle=180, ao=.3)

    def more_clips(self, st, run_fn, strike):
        return [("plastic_chair", 1.05, strike(*SLAM), 1), ("pocket_knife", .9, strike(*STAB), 1), ("tefillin", 1.0, strike(*PRAY), 1),
                ("round_1", .62, strike(*STAB), 1), ("round_2", .62, strike(*SWEEP), 1), ("round_3", .80, strike(*SLAM), 1)]


SLAM = ({"arm_r": (172, -14, 0), "fore_r": (34, 0, 0), "hand_r": (16, 0, 0), "arm_l": (120, 30, 0), "fore_l": (60, 0, 0), "chest": (18, 0, -14), "spine": (16, 0, -6), "head": (10, 0, 0), "hips": (0, 0, 0, 0, -.10, .03), "thigh_l": (40, 4, 0), "shin_l": (-58, 0, 0)},
        {"arm_r": (66, 2, 14), "fore_r": (6, 0, 0), "hand_r": (-34, 0, 0), "arm_l": (-30, 40, 0), "fore_l": (40, 0, 0), "chest": (-20, 0, 18), "spine": (-30, 0, 8), "head": (22, 0, 0), "hips": (0, 0, 6, 0, .22, -.16), "thigh_l": (56, 4, 0), "shin_l": (-58, 0, 0), "thigh_r": (-30, -4, 0), "shin_r": (-18, 0, 0)},
        {"arm_r": (46, 6, 20), "fore_r": (14, 0, 0), "hand_r": (-30, 0, 0), "arm_l": (-24, 40, 0), "fore_l": (40, 0, 0), "chest": (-18, 0, 20), "spine": (-26, 0, 8), "head": (20, 0, 0), "hips": (0, 0, 6, 0, .20, -.14), "thigh_l": (52, 4, 0), "shin_l": (-54, 0, 0), "thigh_r": (-26, -4, 0), "shin_r": (-18, 0, 0)})
STAB = ({"arm_l": (-46, 34, 0), "fore_l": (104, 0, 0), "hand_l": (-20, 0, 0), "arm_r": (30, -50, 0), "fore_r": (60, 0, 0), "chest": (4, 0, 38), "spine": (4, 0, 14), "head": (4, 0, -26), "hips": (0, 0, 10, 0, -.10, -.08), "thigh_r": (34, 0, 0), "shin_r": (-50, 0, 0)},
        {"arm_l": (88, -8, 0), "fore_l": (4, 0, 0), "hand_l": (-84, 0, 0), "arm_r": (-44, -40, 0), "fore_r": (40, 0, 0), "chest": (-12, 0, -40), "spine": (-20, 0, -18), "head": (16, 0, 26), "hips": (0, 0, -12, 0, .34, -.14), "thigh_r": (56, 0, 0), "shin_r": (-56, 0, 0), "thigh_l": (-34, 0, 0), "shin_l": (-14, 0, 0)},
        {"arm_l": (70, -2, 0), "fore_l": (26, 0, 0), "hand_l": (-70, 0, 0), "arm_r": (-34, -40, 0), "fore_r": (40, 0, 0), "chest": (-8, 0, -30), "spine": (-14, 0, -14), "head": (12, 0, 20), "hips": (0, 0, -10, 0, .28, -.12), "thigh_r": (50, 0, 0), "shin_r": (-50, 0, 0), "thigh_l": (-30, 0, 0), "shin_l": (-14, 0, 0)})
# He bows his head over the arm he has laid in front of his heart, and then stands up straight.
PRAY = ({"arm_l": (34, -18, 0), "fore_l": (112, 0, 26), "arm_r": (20, -16, 0), "fore_r": (40, 0, 0), "spine": (-16, 0, 0), "chest": (-8, 0, 0), "head": (-26, 0, 0), "hips": (0, 0, 0, 0, 0, -.08), "thigh_l": (22, 4, 0), "shin_l": (-34, 0, 0), "thigh_r": (18, -4, 0), "shin_r": (-34, 0, 0)},
        {"arm_l": (62, 2, 0), "fore_l": (84, 0, 10), "arm_r": (26, -44, 0), "fore_r": (24, 0, 0), "spine": (10, 0, 0), "chest": (10, 0, 0), "head": (22, 0, 0), "hips": (0, 0, 0, 0, 0, .07)},
        {"arm_l": (54, 4, 0), "fore_l": (80, 0, 10), "arm_r": (22, -40, 0), "fore_r": (24, 0, 0), "spine": (8, 0, 0), "chest": (8, 0, 0), "head": (16, 0, 0), "hips": (0, 0, 0, 0, 0, .02)})
ULTS["luria"] = STAB
DANCES["luria"] = (2.0, {"arm_r": (158, -20, 0), "fore_r": (22, 0, 0), "hand_r": (-20, 0, 0), "arm_l": (70, 30, 0), "fore_l": (80, 0, 0), "head": (10, 0, 0)},
                   [("arm_r", 0, 22, 4, 0), ("arm_r", 1, 14, 2, .25), ("arm_l", 0, 26, 2, .1), ("fore_l", 0, 24, 4, 0), ("hips", 2, 18, 2, 0), ("chest", 2, -14, 2, 0), ("hips", 5, .07, 2, 0, "hop"), ("head", 0, 10, 4, .1), ("hips", 3, .06, 2, .2)] + _STEP)


def luria():
    grey, coal, white, red = hexc("#a3adbd"), hexc("#1d2029"), hexc("#f6f8fc"), hexc("#ff4a2e")
    h = Sporty("luria", 1.0, sw=.345, chest=.325, belly=.275, hip=.255, arm=.110, leg=.140, head=.315, hand=.12, skin=hexc("#dda37a"), hair=hexc("#1f1713"), top=grey, pants=mix(grey, BLACK, .12), boots=white, eyes=hexc("#5a3b22"), cuff=mix(coal, grey, .15), collar=coal, mark=red,
               face=dict(brow=1.15, jaw=1.1, chin=1.05, nose=1.1, lid=30, low=37, anger=.45, smile=.9, brow_w=1.35, cheek=.95))
    b, r, z = h.b, h.hr, h.hz
    h.scalp(front=.40, side=-.34)
    h.full_beard(hexc("#241a15"), length=.13, moustache=.85, clumps=7, wide=.8, point=.3)
    trunk = near(h.B, ["hips", "spine", "chest"], 5)
    b.bm.normal_update()
    body = BVHTree.FromBMesh(b.bm)
    def skin_at(x, q, out=0.0):
        hit, n, _, _ = body.ray_cast(Vector((x, 1.5, q)), Vector((0, -1, 0)), 3)
        return (hit if hit is not None else Vector((x, .2, q))) + Vector((0, out, 0))
    # The jacket: a black yoke, a taped zip from the hem to the chin, a pocket across the chest, a ribbed hem.
    b.add(lathe([(.250, .855), (.272, .862), (.276, .900), (.270, .935), (.250, .945)], 26, 1, .77, cap=False), None, coal, "cloth", trunk, angle=70)
    b.add(limb([skin_at(0, q, .004) for q in (.93, 1.02, 1.12, 1.22, 1.32, 1.41, 1.47)] + [(0, .168, 1.535), (0, .166, 1.575)], [.019] * 9, 6, 22, flat=.5, ref=(0, 1, 0)), None, coal, "cloth", trunk, angle=80)
    b.add(limb([skin_at(0, q, .013) for q in (.94, 1.05, 1.18, 1.32, 1.43)], [.0055] * 5, 5, 16), None, STEEL, "armor", trunk, angle=80)
    b.add(plate([(-.013, 0), (.013, 0), (.009, -.060), (-.009, -.060)], .014, .004), T(*skin_at(0, 1.445, .022)) @ R('X', 10), white, "armor", "chest")
    for k in (-1, 1):  # The tape of the chest pockets, and the seam over the shoulder.
        b.add(limb([skin_at(.105 * k, 1.16, .002), skin_at(.140 * k, 1.25, .003), skin_at(.170 * k, 1.34, .002)], [.011] * 3, 5, 8, flat=.5, ref=(0, 1, 0)), None, coal, "cloth", trunk, angle=80)
        b.add(limb([(.235 * k, .01, 1.505), (.335 * k, .005, 1.480), (.405 * k, -.010, 1.395), (.432 * k, -.016, 1.30)], [.080, .140, .146, .137], 16, 9), None, mix(coal, grey, .18), "cloth", h._sided("arm", "fore", "r" if k > 0 else "l"), angle=80)
        b.add(limb([(.190 * k, .165, .84), (.225 * k, .140, .72), (.228 * k, .130, .60)], [.011, .012, .009], 5, 8, flat=.6), None, coal, "cloth", h._sided("thigh", "shin", "r" if k > 0 else "l"), angle=80)
    # The pocket on the left sleeve.
    e = Vector(h.B["arm_l"][1])
    b.add(limb([(-.505, .060, 1.30), (-.525, .060, 1.18)], [.014, .014], 5, 5, flat=.6), None, coal, "cloth", "arm_l", angle=80)
    # The hood lies on his back; its edge runs round to the front.
    b.add(limb([(math.sin(a) * (.185 + .020 * math.cos(a)), -.015 - math.cos(a) * .165, 1.565 + .030 * math.cos(a)) for a in (math.radians(-142 + 20.3 * i) for i in range(15))], [.026, .042, .052, .056, .060, .062, .064, .065, .064, .062, .060, .056, .052, .042, .026], 9, 34, [(.3, .2, .08), (.7, .2, .08)], 9), None, grad(mix(grey, BLACK, .30), grey, 1.50, 1.62), "cloth", "chest", angle=180)
    bag = ball(.150, .095, .165, 16, 10)
    for v in bag.verts:
        v.co.y -= .05 * smooth(.02, -.15, v.co.z)
        v.co *= 1 + .04 * math.sin(v.co.x * 46 + v.co.z * 20)
    b.add(bag, T(0, -.235, 1.455) @ R('X', -8), grad(mix(grey, BLACK, .30), grey, 1.32, 1.58), "cloth", "chest", angle=180)
    for k in (-1, 1):
        b.add(limb([(.062 * k, .170, 1.535), (.066 * k, .222, 1.475), (.062 * k, .250, 1.42)], [.0075] * 3, 5, 9), None, white, "cloth", "chest", angle=80)
        b.add(tube([(.062 * k, .250, 1.425), (.061 * k, .254, 1.395)], [.010, .010], 6), None, red, "leather", "chest")
    # The cap, with the same sign, sits well back: the eyes must be seen from above.
    tilt = T(0, -.02 * r, z + .06 * r) @ R('X', 9)
    crown = ball(r * 1.085, r * 1.115, r * 1.06, 26, 18)
    bmesh.ops.bisect_plane(crown, geom=crown.verts[:] + crown.edges[:] + crown.faces[:], plane_co=(0, 0, r * .30), plane_no=(0, 0, -1), clear_outer=True)
    b.add(crown, tilt, grad(mix(coal, BLACK, .3), mix(coal, WHITE, .07), z + r * .3, z + r * 1.1), "cloth", "head_cap", angle=180)
    edge = lambda a, q=1.0: Vector((math.sin(a) * r * 1.085 * .955 * q, math.cos(a) * r * 1.115 * .955 * q, r * .30))
    b.add(limb([edge(math.tau * i / 28, 1.0) for i in range(29)], [.016] * 29, 6, 56, flat=1.6), tilt, coal, "cloth", "head_cap", angle=180)
    def brim(u, v):
        a = math.radians(-58 + 116 * u)
        p = edge(a, .98)
        return Vector((p.x * (1 + .16 * v), p.y + v * r * (.62 - .36 * (2 * u - 1) ** 2), r * (.31 + .10 * v - .20 * v * (2 * u - 1) ** 2)))
    b.add(sheet(brim, 14, 5, .018), tilt, lambda p, n: mix(coal, BLACK, .2) if n.z > 0 else red, "cloth", "head_cap", angle=60)
    for i in range(6):
        a = math.tau * (i + .5) / 6
        b.add(limb([Vector((math.sin(a) * math.cos(q) * r * 1.090, math.cos(a) * math.cos(q) * r * 1.120, math.sin(q) * r * 1.066)) for q in (.34, .7, 1.05, 1.4)], [.006] * 4, 4, 7), tilt, mix(coal, WHITE, .10), "cloth", "head_cap", angle=80)
    b.add(ball(.022, .022, .014, 10, 6), tilt @ T(0, 0, r * 1.065), red, "cloth", "head_cap")
    h.badge(T(0, 0, z + r * .70), (0, -1, 0), .250, white, "head_cap", "cloth", .010)
    # The sign on the chest and on the thigh.
    h.badge(T(-.185, 0, 1.345), (0, -1, 0), .165, white, trunk, "cloth", .010)
    h.badge(T(.185, 0, .715), (0, -1, 0), .165, white, h._sided("thigh", "shin", "r"), "cloth", .010)
    # Tefillin: the box at the roots of the hair and its strap around the head, the box on the arm facing the heart, seven turns below.
    box_col, strap = hexc("#15151a"), hexc("#1b1a1e")
    H = T(0, 0, z) @ R('X', 24)
    ring = [(math.sin(a) * r * .885, math.cos(a) * r * .925, r * .44) for a in (math.tau * i / 24 for i in range(25))]
    b.add(limb(ring, [.016] * 25, 6, 48, flat=.45, ref=(0, 0, 1)), H, strap, "leather", "head_tef", angle=80)
    F = H @ T(0, r * .945, r * .46) @ R('X', -26)
    b.add(box(.128, .034, .108, .008), F, box_col, "leather", "head_tef")
    b.add(box(.092, .084, .086, .007), F @ T(0, .050, .004), box_col, "leather", "head_tef")
    b.add(box(.028, .030, .028, .006), H @ T(0, -r * .95, r * .44), strap, "leather", "head_tef")
    for k in (-1, 1):
        b.add(limb([(.02 * k, -r * 1.00, z + r * .02), (.07 * k, -r * .98, z - r * .45), (.10 * k, -r * .80, z - r * .78)], [.014] * 3, 5, 8, flat=.4), None, strap, "leather", "head_tef", angle=80)
    a0, a1 = Vector(h.B["arm_l"][0]), Vector(h.B["arm_l"][1])
    mid, way = a0.lerp(a1, .62), (a1 - a0).normalized()
    A = T(*mid) @ (-way).to_track_quat('Z', 'Y').to_matrix().to_4x4()
    for q in (.030, -.030):
        b.add(lathe([(h.armr * 1.16, -.014), (h.armr * 1.24, -.010), (h.armr * 1.24, .010), (h.armr * 1.16, .014)], 18, cap=False), A @ T(0, 0, q), strap, "leather", "arm_tef", angle=60)
    b.add(box(.135, .030, .125, .008), A @ R('Z', -28) @ T(0, h.armr * 1.24, 0), box_col, "leather", "arm_tef")
    b.add(box(.098, .095, .098, .007), A @ R('Z', -28) @ T(0, h.armr * 1.24 + .055, 0), box_col, "leather", "arm_tef")
    f0, f1 = Vector(h.B["fore_l"][0]), Vector(h.B["fore_l"][1])
    q = (f0 - f1).normalized().to_track_quat('Z', 'Y').to_matrix().to_4x4()
    turns = []
    for i in range(7 * 12 + 1):
        t = i / (7 * 12)
        c, rad = f0.lerp(f1, .14 + .68 * t), h.armr * (1.10 - .10 * t)
        turns.append(c + (q @ Vector((math.cos(math.tau * i / 12) * rad, math.sin(math.tau * i / 12) * rad, 0))))
    b.add(limb(turns, [.0080] * len(turns), 5, 7 * 14, flat=1.0), None, strap, "leather", "fore_tef", angle=80)
    # The chair hangs from its back, the legs in front; the knife waits in the other hand.
    garden_chair(b, h.in_hand() @ R('X', 90) @ T(0, .335, -.845) @ S(1.0), hexc("#f4f7fc"), "hand_chair", "leather")
    pocket_knife(b, h.in_hand("l") @ R('X', -90) @ S(1.25), "hand_knife")
    h.gait_style = dict(time=.64, bounce=.044, sway=.030, twist=1.1, lean=8, level=.7)
    h.animate(SWEEP, SLAM, {"arm_r": (10, -16, 0), "fore_r": (26, 0, 0), "hand_r": (-22, 0, -42), "arm_l": (4, 14, 0), "fore_l": (34, 0, 0)}, .5)
    h.finish()


ALL = dict(yogev=yogev, erez=erez, stephen=stephen, amit=amit, nissim=nissim, rogo=rogo, yakir=yakir, edgy=edgy, duckduck=duckduck, oran=oran, rotem=rotem, luria=luria)
names = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else list(ALL)
for n in names:
    reset()
    random.seed(5)
    ALL[n]()
