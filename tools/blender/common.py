"""Shared modelling helpers for the Pilim MOBA asset scripts (run inside Blender, background mode).

Conventions: Blender is Z-up and characters face +Y, which becomes -Z (forward) in Godot.
Colours are written as sRGB values into the vertex colours; the Godot shaders convert them to linear.
Materials carry only a name (stone, metal, cloth, glow, ...): Godot replaces them with shared shaders.
"""
import bpy, bmesh, math, random, os, sys
from mathutils import Vector, Matrix, Quaternion, noise
from mathutils.bvhtree import BVHTree

ROOT = os.path.abspath(os.path.join(os.path.dirname(__file__), "..", ".."))
OUT = os.path.join(ROOT, "assets", "models")


def hexc(h):
    h = h.lstrip("#")
    return tuple(int(h[i:i + 2], 16) / 255.0 for i in (0, 2, 4))


def mix(a, b, t):
    t = max(0.0, min(1.0, t))
    return tuple(x + (y - x) * t for x, y in zip(a, b))


def grad(c0, c1, z0, z1, axis=2):
    return lambda p, n: mix(c0, c1, (p[axis] - z0) / (z1 - z0))


def T(x=0, y=0, z=0):
    return Matrix.Translation((x, y, z))


def R(axis, deg):
    return Matrix.Rotation(math.radians(deg), 4, axis)


def S(x, y=None, z=None):
    if y is None:
        y = z = x
    return Matrix.Diagonal((x, y, z, 1.0))


# --- Primitives: each returns a temporary bmesh ------------------------------------------------

def _bevel(bm, width, seg):
    if width > 0:
        edges = [e for e in bm.edges if len(e.link_faces) == 2 and e.calc_face_angle(0) > 0.5]
        bmesh.ops.bevel(bm, geom=edges, offset=width, segments=seg, profile=0.6, affect='EDGES', clamp_overlap=True)
    return bm


def box(sx, sy, sz, bevel=0.03, seg=1, taper=1.0, cuts=0):
    """Box standing on z=0. `taper` scales the top."""
    bm = bmesh.new()
    bmesh.ops.create_cube(bm, size=1.0)
    for v in bm.verts:
        k = taper if v.co.z > 0 else 1.0
        v.co = Vector((v.co.x * sx * k, v.co.y * sy * k, (v.co.z + 0.5) * sz))
    if cuts:
        bmesh.ops.subdivide_edges(bm, edges=bm.edges[:], cuts=cuts, use_grid_fill=True)
    return _bevel(bm, bevel, seg)


def lathe(profile, segs=16, sx=1.0, sy=1.0, cap=True):
    """Revolves [(radius, z), ...] around Z."""
    bm = bmesh.new()
    rings = []
    for r, z in profile:
        if r <= 1e-5:
            rings.append([bm.verts.new((0, 0, z))])
        else:
            rings.append([bm.verts.new((math.cos(math.tau * i / segs) * r * sx, math.sin(math.tau * i / segs) * r * sy, z)) for i in range(segs)])
    for a, b in zip(rings, rings[1:]):
        for i in range(segs):
            j = (i + 1) % segs
            if len(a) == 1 and len(b) == 1:
                continue
            if len(a) == 1:
                bm.faces.new((a[0], b[j], b[i]))
            elif len(b) == 1:
                bm.faces.new((a[i], a[j], b[0]))
            else:
                bm.faces.new((a[i], a[j], b[j], b[i]))
    if cap:
        if len(rings[0]) > 1:
            bm.faces.new(list(reversed(rings[0])))
        if len(rings[-1]) > 1:
            bm.faces.new(rings[-1])
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces[:])
    return bm


def ball(rx, ry=None, rz=None, u=16, v=10):
    ry = rx if ry is None else ry
    rz = rx if rz is None else rz
    bm = bmesh.new()
    bmesh.ops.create_uvsphere(bm, u_segments=u, v_segments=v, radius=1.0)
    for vert in bm.verts:
        vert.co = Vector((vert.co.x * rx, vert.co.y * ry, vert.co.z * rz))
    return bm


def tube(points, radii, segs=10, flat=1.0, caps=True):
    """Swept tube through points; `flat` squashes the section."""
    bm = bmesh.new()
    pts = [Vector(p) for p in points]
    if caps:
        d0, d1 = (pts[0] - pts[1]).normalized(), (pts[-1] - pts[-2]).normalized()
        pts = [pts[0] + d0 * radii[0] * 0.7] + pts + [pts[-1] + d1 * radii[-1] * 0.7]
        radii = [radii[0] * 0.55] + list(radii) + [radii[-1] * 0.55]
    up = Vector((0, 0, 1)) if abs((pts[-1] - pts[0]).normalized().z) < 0.9 else Vector((0, 1, 0))
    rings = []
    for i, p in enumerate(pts):
        d = (pts[min(i + 1, len(pts) - 1)] - pts[max(i - 1, 0)]).normalized()
        side = d.cross(up).normalized()
        up2 = side.cross(d).normalized()
        rings.append([bm.verts.new(p + (side * math.cos(math.tau * k / segs) + up2 * math.sin(math.tau * k / segs) * flat) * radii[i]) for k in range(segs)])
    for a, b in zip(rings, rings[1:]):
        for i in range(segs):
            j = (i + 1) % segs
            bm.faces.new((a[i], a[j], b[j], b[i]))
    bm.faces.new(rings[0])
    bm.faces.new(rings[-1])
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces[:])
    return bm


def plate(outline, thick, bevel=0.02, seg=1):
    """Extrudes a 2D outline in the XZ plane, centred on Y."""
    bm = bmesh.new()
    front = [bm.verts.new((x, thick / 2, z)) for x, z in outline]
    back = [bm.verts.new((x, -thick / 2, z)) for x, z in outline]
    bm.faces.new(front)
    bm.faces.new(list(reversed(back)))
    n = len(outline)
    for i in range(n):
        j = (i + 1) % n
        bm.faces.new((front[i], front[j], back[j], back[i]))
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces[:])
    _bevel(bm, bevel, seg)
    bmesh.ops.triangulate(bm, faces=[f for f in bm.faces if len(f.verts) > 4])
    return bm


def sheet(fn, nu, nv, thick=0.02):
    """Cloth-like surface: fn(u, v) -> position, u and v in 0..1."""
    bm = bmesh.new()
    g = [[bm.verts.new(fn(i / nu, j / nv)) for i in range(nu + 1)] for j in range(nv + 1)]
    for j in range(nv):
        for i in range(nu):
            bm.faces.new((g[j][i], g[j][i + 1], g[j + 1][i + 1], g[j + 1][i]))
    bm.normal_update()
    bmesh.ops.solidify(bm, geom=bm.faces[:], thickness=thick)
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces[:])
    return bm


def rock(rx, ry, rz, seed=0, sub=2, amp=0.35, freq=1.1, facet=True):
    """Chiselled rock: a displaced sphere cut by random planes."""
    rng = random.Random(seed)
    bm = bmesh.new()
    bmesh.ops.create_icosphere(bm, subdivisions=sub, radius=1.0)
    planes = [(Vector((rng.uniform(-1, 1), rng.uniform(-1, 1), rng.uniform(-0.6, 1))).normalized(), rng.uniform(0.62, 0.9)) for _ in range(9)] if facet else []
    off = Vector((seed * 3.7, seed * 1.3, seed * 7.1))
    for v in bm.verts:
        p = v.co.normalized()
        p = p * (1.0 + amp * noise.noise(p * freq + off))
        for n, d in planes:
            over = p.dot(n) - d
            if over > 0:
                p -= n * over
        v.co = Vector((p.x * rx, p.y * ry, p.z * rz))
    return bm


def crystal(r, h, sides=6, seed=0, tip=0.3, base=0.55):
    rng = random.Random(seed)
    bm = bmesh.new()
    a0 = rng.random() * 6.28
    def ring(rad, z):
        return [bm.verts.new((math.cos(a0 + math.tau * i / sides) * rad * k[i], math.sin(a0 + math.tau * i / sides) * rad * k[i], z)) for i in range(sides)]
    k = [rng.uniform(0.8, 1.15) for _ in range(sides)]
    r0, r1 = ring(r * base, 0.0), ring(r, h * (1 - tip) * 0.45)
    r2 = ring(r * 0.86, h * (1 - tip))
    top = bm.verts.new((rng.uniform(-.2, .2) * r, rng.uniform(-.2, .2) * r, h))
    for a, b in ((r0, r1), (r1, r2)):
        for i in range(sides):
            j = (i + 1) % sides
            bm.faces.new((a[i], a[j], b[j], b[i]))
    for i in range(sides):
        bm.faces.new((r2[i], r2[(i + 1) % sides], top))
    bm.faces.new(list(reversed(r0)))
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces[:])
    return bm


# --- Builder ---------------------------------------------------------------------------------

# What a part of a hero is made of, stored in the alpha of the vertex colour (see hero.gdshader).
KINDS = {"skin": .1, "cloth": .3, "leather": .5, "hair": .7, "armor": .9, "glow": 1.0}


class Builder:
    """Collects coloured parts into one mesh, with optional bone weights. `unified` puts all KINDS into one
    surface called "body" and adds UVs in metres, measured on the body at rest."""

    def __init__(self, name, unified=False):
        self.name, self.unified = name, unified
        self.bm = bmesh.new()
        self.col = self.bm.loops.layers.float_color.new("Col")
        self.dl = self.bm.verts.layers.deform.verify()
        self.soft = self.bm.verts.layers.float.new("soft")
        self.uv = self.bm.loops.layers.uv.new("UVMap") if unified else None
        self.mats, self.groups = [], []

    def _gid(self, bone):
        if bone not in self.groups:
            self.groups.append(bone)
        return self.groups.index(bone)

    def add(self, tmp, M=None, color=(0.5, 0.5, 0.5), mat="stone", bone=None, angle=38, jitter=0.0, mirror=False, ao=1.0):
        """`bone` is a bone name, or a function (pos) -> {bone: weight}. `mirror` also adds the X-flipped copy
        with _l bones swapped to _r."""
        kind = KINDS.get(mat, 1.0) if self.unified else 1.0
        if self.unified and mat in KINDS:
            mat = "body"
        if mat not in self.mats:
            self.mats.append(mat)
        mi = self.mats.index(mat)
        M = M or Matrix()
        for flip in ((False, True) if mirror else (False,)):
            tint = 1.0 + random.uniform(-jitter, jitter)
            vmap = {}
            for v in tmp.verts:
                co = M @ v.co
                src = co.copy()
                if flip:
                    co.x = -co.x
                nv = self.bm.verts.new(co)
                nv[self.soft] = ao
                vmap[v] = nv
                if bone is not None:
                    w = bone(src) if callable(bone) else {bone: 1.0}
                    for b, k in w.items():
                        if k > 0.001:
                            if flip and b.endswith("_l"):
                                b = b[:-2] + "_r"
                            nv[self.dl][self._gid(b)] = k
            flipped = (M.determinant() < 0) != flip
            for f in tmp.faces:
                vs = [vmap[v] for v in f.verts]
                if flipped:
                    vs.reverse()
                try:
                    nf = self.bm.faces.new(vs)
                except ValueError:
                    continue
                nf.material_index = mi
                nf.smooth = angle > 0
                nf.normal_update()
                for lo in nf.loops:
                    c = color(lo.vert.co, nf.normal) if callable(color) else color
                    lo[self.col] = (min(1, c[0] * tint), min(1, c[1] * tint), min(1, c[2] * tint), kind)
                if self.uv:
                    n = nf.normal
                    a = max(range(3), key=lambda i: abs(n[i]))
                    for lo in nf.loops:
                        q = lo.vert.co
                        lo[self.uv].uv = (q.y if a == 0 else q.x, q.y if a == 2 else q.z)
            for e in tmp.edges:
                if len(e.link_faces) == 2 and e.calc_face_angle(0) > math.radians(angle):
                    ne = self.bm.edges.get((vmap[e.verts[0]], vmap[e.verts[1]]))
                    if ne:
                        ne.smooth = False
        tmp.free()
        return self

    def shade(self, ao=0.75, dist=0.6, samples=20, edge=0.35, ground=0.0, skip=("glow", "team_glow")):
        """Paints ambient occlusion and worn edge highlights into the vertex colours."""
        bm = self.bm
        bm.normal_update()
        bm.verts.ensure_lookup_table()
        tree = BVHTree.FromBMesh(bm)
        rng = random.Random(7)
        dirs = []
        while len(dirs) < samples:
            d = Vector((rng.gauss(0, 1), rng.gauss(0, 1), rng.gauss(0, 1))).normalized()
            dirs.append(d)
        fac = {}
        for v in bm.verts:
            n = v.normal
            if n.length < 0.1:
                fac[v] = 1.0
                continue
            o = v.co + n * dist * 0.03
            hit = 0.0
            for d in dirs:
                d2 = d if d.dot(n) > 0 else -d
                loc, _, _, t = tree.ray_cast(o, d2, dist)
                if loc is not None:
                    hit += (1.0 - t / dist) ** 0.5
            f = 1.0 - ao * v[self.soft] * min(1.0, hit / samples * 1.35)
            curv = 0.0
            for e in v.link_edges:
                curv -= n.dot((e.other_vert(v).co - v.co).normalized())
            curv /= max(1, len(v.link_edges))
            f *= 1.0 + edge * max(-0.5, min(1.0, curv * 1.6))
            if ground > 0:
                f *= 0.6 + 0.4 * min(1.0, max(0.0, v.co.z) / ground)
            fac[v] = f
        skip_i = {i for i, m in enumerate(self.mats) if m in skip}
        for face in bm.faces:
            if face.material_index in skip_i:
                continue
            for lo in face.loops:
                f = fac[lo.vert]
                c = lo[self.col]
                if self.unified and c[3] > .95:
                    continue
                lo[self.col] = (min(1, c[0] * f), min(1, c[1] * f), min(1, c[2] * f), c[3])
        return self

    def object(self, arm=None):
        me = bpy.data.meshes.new(self.name)
        self.bm.to_mesh(me)
        self.bm.free()
        ob = bpy.data.objects.new(self.name, me)
        bpy.context.scene.collection.objects.link(ob)
        for m in self.mats:
            me.materials.append(bpy.data.materials.get(m) or bpy.data.materials.new(m))
        me.color_attributes.active_color = me.color_attributes["Col"]
        for g in self.groups:
            ob.vertex_groups.new(name=g)
        if arm:
            ob.parent = arm
            mod = ob.modifiers.new("Armature", 'ARMATURE')
            mod.object = arm
        return ob


# --- Rig and animation ---------------------------------------------------------------------------

def make_armature(name, bones):
    """bones: {name: (head, tail, parent)}"""
    data = bpy.data.armatures.new(name)
    arm = bpy.data.objects.new(name, data)
    bpy.context.scene.collection.objects.link(arm)
    bpy.context.view_layer.objects.active = arm
    bpy.ops.object.mode_set(mode='EDIT')
    for bn, (h, t, p) in bones.items():
        b = data.edit_bones.new(bn)
        b.head, b.tail = Vector(h), Vector(t)
        if p:
            b.parent = data.edit_bones[p]
    bpy.ops.object.mode_set(mode='OBJECT')
    for pb in arm.pose.bones:
        pb.rotation_mode = 'QUATERNION'
    return arm


def gauss(x, s):
    return math.exp(-(x / s) ** 2)


def smooth(a, b, x):
    t = max(0.0, min(1.0, (x - a) / (b - a)))
    return t * t * (3 - 2 * t)


def spline(points, radii, n):
    """Smooth curve through the points: n + 1 pairs of position and radius."""
    pts = [Vector(p) for p in points]
    pts = [pts[0] * 2 - pts[1]] + pts + [pts[-1] * 2 - pts[-2]]
    out, m = [], len(points) - 1
    for i in range(n + 1):
        t = i / n * m
        k = min(int(t), m - 1)
        f = t - k
        a, b, c, d = pts[k:k + 4]
        out.append((0.5 * (2 * b + (c - a) * f + (2 * a - 5 * b + 4 * c - d) * f * f + (3 * b - a - 3 * c + d) * f ** 3),
                    radii[k] + (radii[k + 1] - radii[k]) * f * f * (3 - 2 * f)))
    return out


def limb(points, radii, segs=14, rings=14, folds=(), freq=9.0, seed=0.0, flat=1.0, ref=None, caps=True):
    """Smooth sleeve, finger or strand of hair. folds = [(where, width, depth)] press soft cloth folds into it;
    `flat` squashes it along `ref`."""
    bm = bmesh.new()
    line = spline(points, radii, rings)
    rows, side = [], None
    for i, (p, r) in enumerate(line):
        d = (line[min(rings, i + 1)][0] - line[max(0, i - 1)][0]).normalized()
        if side is None:
            n = Vector(ref) if ref is not None else (Vector((0, 1, 0)) if abs(d.y) < 0.9 else Vector((0, 0, 1)))
            side = d.cross(n)
            side = side.normalized() if side.length > 1e-4 else d.orthogonal().normalized()
        else:
            side = (side - d * side.dot(d)).normalized()
        up, t, row = side.cross(d), i / rings, []
        for k in range(segs):
            a = math.tau * k / segs
            q = r
            for at, w, depth in folds:
                q += r * depth * gauss(t - at, w) * math.sin(freq * math.tau * t + 1.7 * math.sin(a + seed) + seed)
            row.append(bm.verts.new(p + (side * math.cos(a) + up * math.sin(a) * flat) * q))
        rows.append(row)
    for a, b in zip(rows, rows[1:]):
        for i in range(segs):
            j = (i + 1) % segs
            bm.faces.new((a[i], a[j], b[j], b[i]))
    if caps:
        bm.faces.new(rows[0])
        bm.faces.new(rows[-1])
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces[:])
    return bm


def dome(rad, angle, segs=14, rings=2):
    """Cap of a sphere around +Y: iris, pupil, light in the eye."""
    bm = bmesh.new()
    pole = bm.verts.new((0, rad, 0))
    rows = [[bm.verts.new((rad * math.sin(a) * math.cos(math.tau * i / segs), rad * math.cos(a), rad * math.sin(a) * math.sin(math.tau * i / segs))) for i in range(segs)]
            for a in (math.radians(angle) * (j + 1) / rings for j in range(rings))]
    for i in range(segs):
        bm.faces.new((pole, rows[0][i], rows[0][(i + 1) % segs]))
    for a, b in zip(rows, rows[1:]):
        for i in range(segs):
            j = (i + 1) % segs
            bm.faces.new((a[i], b[i], b[j], a[j]))
    for f in bm.faces:
        f.normal_update()
        if f.normal.dot(f.calc_center_median()) < 0:
            f.normal_flip()
    return bm


def near(bones, names, falloff=6.0):
    """Smooth weights from the distance to the given bone segments."""
    segs = [(n, Vector(bones[n][0]), Vector(bones[n][1])) for n in names]
    def fn(p):
        w = {}
        for n, a, b in segs:
            ab = b - a
            t = max(0.0, min(1.0, (p - a).dot(ab) / max(1e-6, ab.length_squared)))
            w[n] = 1.0 / (0.02 + (p - (a + ab * t)).length) ** falloff
        s = sum(w.values())
        return {k: v / s for k, v in w.items()}
    return fn


def add_action(arm, name, length, pose, fps=30, step=2):
    """pose(t in 0..1) -> {bone: (rx, ry, rz[, dx, dy, dz])}: degrees and metres in armature axes, relative to rest."""
    if arm.animation_data is None:
        arm.animation_data_create()
    act = bpy.data.actions.new(name)
    act.use_fake_user = True
    arm.animation_data.action = act
    frames = max(2, int(round(length * fps)))
    for f in sorted(set(list(range(0, frames, step)) + [frames])):
        p = pose(f / frames)
        for pb in arm.pose.bones:
            v = tuple(p.get(pb.name, (0, 0, 0)))
            v = v + (0,) * (6 - len(v))
            rest = pb.bone.matrix_local.to_3x3()
            q = (Matrix.Rotation(math.radians(v[2]), 3, 'Z') @ Matrix.Rotation(math.radians(v[1]), 3, 'Y') @ Matrix.Rotation(math.radians(v[0]), 3, 'X'))
            pb.rotation_quaternion = (rest.inverted() @ q @ rest).to_quaternion()
            pb.location = rest.inverted() @ Vector(v[3:6])
            pb.keyframe_insert("rotation_quaternion", frame=f)
            pb.keyframe_insert("location", frame=f)
    arm.animation_data.action = None
    for pb in arm.pose.bones:
        pb.rotation_quaternion = (1, 0, 0, 0)
        pb.location = (0, 0, 0)
    return act


def reset():
    bpy.ops.wm.read_factory_settings(use_empty=True)
    bpy.context.scene.render.fps = 30


def export(filename, animations=False, uvs=False):
    os.makedirs(OUT, exist_ok=True)
    path = os.path.join(OUT, filename)
    kw = dict(filepath=path, export_format='GLB', export_yup=True, export_apply=not animations,
              export_vertex_color='NAME', export_vertex_color_name='Col', export_all_vertex_colors=False, export_texcoords=uvs, export_tangents=False,
              export_animations=animations, export_skins=animations, export_morph=False)
    if animations:
        kw.update(export_animation_mode='ACTIONS', export_force_sampling=True, export_optimize_animation_size=True)
    bpy.ops.export_scene.gltf(**kw)
    tris = sum(len(o.data.loop_triangles) or sum(len(p.vertices) - 2 for p in o.data.polygons) for o in bpy.data.objects if o.type == 'MESH')
    print("EXPORTED %s tris=%d size=%dKB" % (filename, tris, os.path.getsize(path) // 1024))
    sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
    import bake_shade
    bake_shade.bake(os.path.splitext(filename)[0])
    if animations:
        import line_normals
        line_normals.add(path)
