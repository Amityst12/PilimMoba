"""Gives a hero a painting of his own (hero.gdshader, own_tex).

  python -X utf8 tools/paint_hero.py base <hero>   draws the hero at rest: tools/paint_src/<hero>/base_front.png, base_back.png, base_face.png
  ... have each of them painted over, same framing, and save it beside the base as paint_front.webp (or .jpg) and so on ...
  python -X utf8 tools/paint_hero.py bake <hero>   lays the paintings on the model: TEXCOORD_2 in the glb and assets/textures/own_<hero>.webp

What is kept is how much brighter or darker the painting is than the plain colour, so other looks (SkinDB) keep the painting.
shape.npz is the model the paintings were made on. After build_champions.py has made a hero anew, `bake` alone is enough: pieces that
have moved take their paint along. Draw new bases only together with new paintings.

`units` stands for the elephants of the lane and the baby mammoth: they share two pictures, front and back (see GROUPS).
`towers` stands for the tower and the nexus: one picture, from where the camera of the match always looks."""
import json, os, struct, sys, zlib
from concurrent.futures import ProcessPoolExecutor

import cv2
import numpy as np
from scipy.ndimage import distance_transform_edt
from scipy.sparse import coo_matrix
from scipy.sparse.csgraph import connected_components
from scipy.spatial import cKDTree

ROOT = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..")
SRC = os.path.join(ROOT, "tools", "paint_src")
N = 1024     # Pictures handed to the painter.
T = 2048     # The finished texture: front, face and back in a corner each, the fourth corner stays unpainted.
CELLS = {"front": (0, 0), "face": (1024, 0), "back": (0, 1024)}
NONE, CALM = np.array([1200 / T, 2039 / T]), np.array([1900 / T, 2039 / T])     # Not painted; and plain colour without any grain: eyes, lips, brows.
EPS = 0.06
STRONG, BROAD = float(os.environ.get("STRONG", 1.35)), float(os.environ.get("BROAD", 2.6))     # How thick all of the painting, and its broad light and shade, are laid on.
SKIN, CLOTH, LEATHER, HAIR, ARMOR, GLOW = .1, .3, .5, .7, .9, 1.0
LUM = np.array([.3, .59, .11], np.float32)
TYPES = {5126: "<f4", 5123: "<u2", 5121: "u1", 5125: "<u4"}
WIDTH = {"SCALAR": 1, "VEC2": 2, "VEC3": 3, "VEC4": 4, "MAT4": 16}

# twins: hair pieces with these numbers of triangles exist many times over; the ones nobody sees borrow the paint of one that is seen.
# fur: his skin takes the full painting. whiskers: sides of his whiskers, whose painted shadows are taken out of the fur.
# dark: part of the painted light that stays on large dark parts which are not hair, where it would look like stains.
# plain: extra boxes whose pieces keep their plain colour. calm: boxes whose pieces get no common brush strokes where the painting does not reach.
HEROES = {
	"nissim": {"plain": ((.44, .53, 1.03, 1.085, -.385, -.33),)},      # The dark board: painted it was as light as its squares.
	"erez": {"plain": ((.5, .62, 1.0, 1.1, -1.2, -.8),), "calm": ((-1.2, -.8, 0, 1, -.3, 1), (.8, 1.2, 0, 1, -.3, 1))},      # The blade, seen edge-on in the pictures; the two foxes.
	"duckduck": {"plain": ((-.19, .19, 2.33, 2.37, -.34, -.30),), "dark": .2},      # The white of the eyes: the lids had left paint on it.
	"rotem": {"twins": (28, 36, 96), "fur": True, "whiskers": 66, "strong": 1.0, "broad": 1.7},
	"amit": {"plain": ((-.05, .05, 1.35, 1.55, -.24, -.15),)},          # The shirt behind the guitar: too little of it is ever seen.
}

# Several small models in one picture: file, then who stands where in it. Each one: column, size in the picture, and its parts with their
# places at rest as in MinionModel.gd and PoroCritter.gd (a fourth number of -1 mirrors the part). Last, the pictures: name, turn and height
# of the view. Buildings are drawn as small as heroes, since everything below is measured for those.
GROUPS = {
	"units": ("units.glb", (
		(0, 1.0, (("melee_body", 0, 0, 0), ("melee_arm", .36, .80, 0), ("unit_leg", -.17, .32, 0), ("unit_leg", .17, .32, 0))),
		(0, 1.0, (("caster_body", 0, 0, 0), ("caster_arm", .27, .80, 0))),
		(1, .70, (("siege_body", 0, 0, 0), ("siege_head", 0, 1.30, -.80), ("siege_leg", .31, .80, -.5), ("siege_leg", -.31, .80, -.5), ("siege_leg", .31, .80, .5), ("siege_leg", -.31, .80, .5))),
		(1, .75, (("pilon_body", 0, 0, 0), ("pilon_head", 0, .62, -.30), ("pilon_ear", .23, .74, -.38), ("pilon_ear", -.23, .74, -.38, -1),
			("pilon_leg", -.18, .28, -.2), ("pilon_leg", -.18, .28, .28), ("pilon_leg", .18, .28, -.2), ("pilon_leg", .18, .28, .28))),
	), (("front", 180, 28), ("back", 0, 28))),
	"towers": ("env.glb", (
		(0, .28, (("tower", 0, 0, 0),)),
		(1, .28, (("nexus", 0, 0, 0),)),
	), (("front", -45, 50),)),          # CameraRig.gd: turned by 45 degrees and never otherwise, 56 up; a little lower shows more of the walls.
}
FLAG = np.array([.25, .62, 1.0])             # The colour of the team in the pictures.
MADE_OF = {"cloth": LEATHER, "team_char": CLOTH, "armor": ARMOR, "team_glow": GLOW, "stone": LEATHER, "metal": ARMOR, "team_crystal": GLOW}


def read(path):
	d = open(path, "rb").read()
	n = struct.unpack("<I", d[12:16])[0]
	return json.loads(d[20:20 + n]), d[20 + n + 8:]


def accessor(j, b, i):
	a = j["accessors"][i]
	v = j["bufferViews"][a["bufferView"]]
	w, t = WIDTH[a["type"]], np.dtype(TYPES[a["componentType"]])
	assert v.get("byteStride", t.itemsize * w) == t.itemsize * w
	return np.frombuffer(b, t, a["count"] * w, v.get("byteOffset", 0) + a.get("byteOffset", 0)).reshape(-1, w)


class Shape:
	"""The body of a hero: places, normals, colours, hidden share, leading bone and triangles."""

	def __init__(self, path):
		if path.endswith(".npz"):
			z = np.load(path)
			self.P, self.N, self.C, self.H, self.B = (z[k].astype(float) for k in "PNCHB")
			self.I, self.bones, self.views = z["I"].astype(int), json.loads(str(z["bones"])), json.loads(str(z["views"]))
		else:
			j, b = read(path)
			p = j["meshes"][0]["primitives"][0]
			A = {k: accessor(j, b, i) for k, i in p["attributes"].items()}
			C = A["COLOR_0"]
			self.C = C / {"u1": 255., "u2": 65535.}[C.dtype.str[1:]] if C.dtype.kind == "u" else C.astype(float)
			self.P, self.N, self.H = A["POSITION"].astype(float), A["NORMAL"].astype(float), A["TEXCOORD_1"][:, :1].astype(float)
			self.B = A["JOINTS_0"][np.arange(len(self.P)), A["WEIGHTS_0"].argmax(1)].astype(float)
			self.I = accessor(j, b, p["indices"]).reshape(-1, 3).astype(int)
			self.bones = [j["nodes"][k]["name"] for k in j["skins"][0]["joints"]]
			self.views = {}
		self.number()

	@classmethod
	def group(cls, name):
		"""All models of a group beside each other as one shape. Every part of every copy counts as a bone of its own."""
		file, people, looks = GROUPS[name]
		j, b = read(os.path.join(ROOT, "assets", "models", file))
		mesh = {m["name"]: m["primitives"] for m in j["meshes"]}
		s = cls.__new__(cls)
		P, NN, C, H, B, I, s.bones, s.views, count = [], [], [], [], [], [], [], {}, 0
		ups = [axes(yaw, up)[1] for _, yaw, up in looks]
		side = axes(*looks[0][1:])[0] if len(looks) == 1 else np.array([1, 0, 0])       # Along this they stand beside each other.
		left, high = {}, {}
		for who, (column, size, parts) in enumerate(people):
			mine = []
			for part in parts:
				flip = np.array([part[4] if len(part) > 4 else 1, 1, 1])
				for q, p in enumerate(mesh[part[0]]):
					A = {k: accessor(j, b, i) for k, i in p["attributes"].items()}
					key = j["materials"][p["material"]]["name"]
					c = A["COLOR_0"] / {"u1": 255., "u2": 65535.}[A["COLOR_0"].dtype.str[1:]]
					c = np.c_[c[:, :3] * (FLAG if key.startswith("team_") else 1), np.full(len(c), MADE_OF[key])]
					x = (A["POSITION"] * flip + np.array(part[1:4])) * size
					i = accessor(j, b, p["indices"]).reshape(-1, 3).astype(int)
					mine.append(x)
					P.append(x), NN.append(A["NORMAL"] * flip), C.append(c), H.append(A["TEXCOORD_1"][:, :1].astype(float))
					B.append(np.full(len(x), len(s.bones), float)), I.append((i if flip[0] > 0 else i[:, ::-1]) + count)
					s.bones.append("%s/%d/%d" % (part[0], q, flip[0]))
					count += len(x)
			x = np.concatenate(mine)
			lo, hi = min((x @ u).min() for u in ups), max((x @ u).max() for u in ups)
			wide = np.abs(x @ side).max()
			down = high.get(column, 0) + hi + .06
			high[column] = down - lo
			left[column] = max(left.get(column, 0), wide)
			for k in range(1, len(mine) + 1):        # Up and down in the world is up and down in both pictures.
				P[-k] = P[-k] + np.array([0, -down / np.cos(np.radians(looks[0][2])), 0])
				P[-k] = np.c_[P[-k], np.full(len(P[-k]), column)]
		P = np.concatenate(P)
		gap = (left[0] + left[1] + .06) / 2
		s.P = P[:, :3] + np.where(P[:, 3:] == 0, -gap, gap) * side
		s.N, s.C, s.H, s.B, s.I = (np.concatenate(k) for k in (NN, C, H, B, I))
		s.number()
		return s

	def number(self):
		self.kind = self.C[self.I[:, 0], 3].round(1)
		self.piece = self.pieces()
		self.sizes = np.bincount(self.piece)
		self.first = np.r_[0, np.cumsum(self.sizes)]
		assert (np.diff(self.piece) >= 0).all()

	def save(self, path):
		np.savez_compressed(path, P=self.P.astype(np.float32), N=self.N.astype(np.float16), C=self.C.astype(np.float32), H=self.H.astype(np.float16),
				B=self.B.astype(np.uint8), I=self.I.astype(np.uint32), bones=json.dumps(self.bones), views=json.dumps(self.views))

	def pieces(self):
		"""Numbers the parts that hang together, in the order in which they lie in the file."""
		own = self.B.astype(np.int64) if "/" in self.bones[0] else np.zeros(len(self.P), np.int64)
		_, w = np.unique(np.c_[np.round(self.P / 2e-4).astype(np.int64), own], axis=0, return_inverse=True)
		t = w.reshape(-1)[self.I]
		g = coo_matrix((np.ones(len(t) * 2), (np.r_[t[:, 0], t[:, 1]], np.r_[t[:, 1], t[:, 2]])), (t.max() + 1,) * 2)
		l = connected_components(g, False)[1][t[:, 0]]
		_, first, inv = np.unique(l, return_index=True, return_inverse=True)
		rank = np.empty(len(first), int)
		rank[np.argsort(first)] = np.arange(len(first))
		p = rank[inv]
		if (np.diff(p) < 0).any():           # Parts whose triangles lie mixed in the file count as one.
			top = np.maximum.accumulate(p)
			low = np.minimum.accumulate(p[::-1])[::-1]
			cut = np.r_[True, low[1:] > top[:-1]]
			p = np.cumsum(cut) - 1
		return p

	def table(self):
		"""For each piece: triangles, kind, bone, middle, size, mean colour."""
		out = []
		for i in range(len(self.sizes)):
			t = self.I[self.first[i]:self.first[i + 1]]
			x = self.P[np.unique(t)]
			out.append((int(self.sizes[i]), float(self.kind[self.first[i]]), self.bones[int(self.B[t[0, 0]])], (x.max(0) + x.min(0)) / 2, np.ptp(x, axis=0), self.C[t[:, 0], :3].mean(0)))
		return out


def axes(yaw, up):
	a, e = np.radians(yaw), np.radians(up)
	back = np.array([np.sin(a) * np.cos(e), np.sin(e), np.cos(a) * np.cos(e)])
	right = np.array([np.cos(a), 0, -np.sin(a)])
	return right, np.cross(back, right), back


def inside(c, box):
	return all(lo <= c[k] <= hi for k, (lo, hi) in enumerate(zip(box[::2], box[1::2])))


def project(P, view, n):
	yaw, up, c, m = view
	r, u, b = axes(yaw, up)
	q = P - np.array(c)
	return np.stack([(q @ r / m + .5) * n, (.5 - q @ u / m) * n, q @ b], -1)


def draw(P, I, view, n):
	"""Which triangle is seen in which pixel, and where in it."""
	s = project(P, view, n)
	z, ids, bar = np.full((n, n), -1e9), np.full((n, n), -1), np.zeros((n, n, 3), np.float32)
	for k, t in enumerate(s[I]):
		x0, y0 = np.maximum(np.ceil(t[:, :2].min(0) - .5), 0).astype(int)
		x1, y1 = np.minimum(np.floor(t[:, :2].max(0) - .5), n - 1).astype(int)
		if x1 < x0 or y1 < y0:
			continue
		d = (t[1, 1] - t[2, 1]) * (t[0, 0] - t[2, 0]) + (t[2, 0] - t[1, 0]) * (t[0, 1] - t[2, 1])
		if abs(d) < 1e-9:
			continue
		X, Y = np.meshgrid(np.arange(x0, x1 + 1) + .5, np.arange(y0, y1 + 1) + .5)
		a = ((t[1, 1] - t[2, 1]) * (X - t[2, 0]) + (t[2, 0] - t[1, 0]) * (Y - t[2, 1])) / d
		b = ((t[2, 1] - t[0, 1]) * (X - t[2, 0]) + (t[0, 0] - t[2, 0]) * (Y - t[2, 1])) / d
		c = 1 - a - b
		Z = a * t[0, 2] + b * t[1, 2] + c * t[2, 2]
		w = z[y0:y1 + 1, x0:x1 + 1]
		ok = (a >= -1e-6) & (b >= -1e-6) & (c >= -1e-6) & (Z > w)
		w[ok] = Z[ok]
		ids[y0:y1 + 1, x0:x1 + 1][ok] = k
		bar[y0:y1 + 1, x0:x1 + 1][ok] = np.stack([a, b, c], -1)[ok]
	return ids, bar


def frame_views(s, hero):
	"""Chooses what each picture shows."""
	for v, yaw, up in GROUPS[hero][2] if hero in GROUPS else (("front", 180, 28), ("back", 0, 28), ("face", 180, 8)):
		P = s.P
		r, u, b = axes(yaw, up)
		if v == "face":
			head = np.unique(s.I[(s.B[s.I[:, 0]] == s.bones.index("head")) & np.isin(s.kind, (SKIN, HAIR))])
			P = P[head]
		x, y = P @ r, P @ u
		m = max(np.ptp(x), np.ptp(y)) * (1.45 if v == "face" else 1.05)
		c = (x.max() + x.min()) / 2 * r + (y.max() + y.min()) / 2 * u
		s.views[v] = (yaw, up, c.tolist(), float(m))


def view_job(a):
	"""Draws one view; cached beside the build, since it only depends on the shape."""
	hero, v = a
	folder = os.path.join(ROOT, "build", "paint", hero)
	os.makedirs(folder, exist_ok=True)
	s = Shape(os.path.join(SRC, hero, "shape.npz"))
	P = s.P
	stamp = zlib.crc32(json.dumps(s.views[v]).encode(), zlib.crc32(P.astype(np.float32).tobytes()))
	file = os.path.join(folder, "%s_%08x.npz" % (v, stamp))
	if os.path.exists(file):
		z = np.load(file)
		return v, z["ids"], z["bar"]
	ids, bar = draw(P, s.I, s.views[v], 2 * N)
	np.savez(file, ids=ids.astype(np.int32), bar=bar)
	return v, ids, bar


def base(hero):
	folder = os.path.join(SRC, hero)
	os.makedirs(folder, exist_ok=True)
	s = Shape.group(hero) if hero in GROUPS else Shape(os.path.join(ROOT, "assets", "models", "champ_%s.glb" % hero))
	frame_views(s, hero)
	s.save(os.path.join(folder, "shape.npz"))
	draw_bases(hero, s, list(s.views))


def draw_bases(hero, s, views):
	folder = os.path.join(SRC, hero)
	with ProcessPoolExecutor(3) as e:
		for v, ids, bar in e.map(view_job, [(hero, v) for v in views]):
			Nn = s.N
			m = ids >= 0
			f, w = s.I[ids[m]], bar[m][..., None]
			c, nn = (s.C[f][..., :3] * w).sum(1), (Nn[f] * w).sum(1)
			nn /= np.linalg.norm(nn, axis=1)[:, None] + 1e-9
			hid = np.clip((s.H[f][..., 0] * w[..., 0]).sum(1), 0, 1)
			r, u, b = axes(*s.views[v][:2])
			L = r * -.35 + u * .55 + b * .75
			lit = .62 + .42 * np.clip(nn @ (L / np.linalg.norm(L)), 0, 1)
			img = np.full((2 * N, 2 * N, 3), .5)
			img[m] = np.clip(c * lit[:, None] * (1 - .45 * hid)[:, None], 0, 1)
			out = cv2.resize((img[..., ::-1] * 255 + .5).astype(np.uint8), (N, N), interpolation=cv2.INTER_AREA)
			cv2.imwrite(os.path.join(folder, "base_%s.png" % v), out)
			print(v, "%.2f m across, %.0f%% of the picture" % (s.views[v][3], m.mean() * 100))


def picture(hero, v):
	for kind in ("webp", "jpg", "png"):
		p = os.path.join(SRC, hero, "paint_%s.%s" % (v, kind))
		if os.path.exists(p):
			q = cv2.imread(p)[..., ::-1].astype(np.float32) / 255
			return q if q.shape[:2] == (N, N) else cv2.resize(q, (N, N), interpolation=cv2.INTER_AREA)
	return None


def spread(r, good):
	"""Fills what is not good with the nearest that is."""
	j = distance_transform_edt(~good, return_indices=True)[1]
	return r[j[0], j[1]]


def smooth(r, m, sigma):
	w = cv2.GaussianBlur(m.astype(np.float32), (0, 0), sigma) + 1e-3
	return cv2.GaussianBlur(r * (m[..., None] if r.ndim == 3 else m).astype(np.float32), (0, 0), sigma) / (w[..., None] if r.ndim == 3 else w)


def bake(hero):
	set_up = HEROES.get(hero, {})
	s = Shape(os.path.join(SRC, hero, "shape.npz"))
	P, C, I, pa = s.P, s.C, s.I, s.piece
	paints = {v: picture(hero, v) for v in CELLS}
	views = [v for v in CELLS if paints[v] is not None]
	with ProcessPoolExecutor(3) as e:
		seen = {v: (ids, bar) for v, ids, bar in e.map(view_job, [(hero, v) for v in views])}
	table = s.table()
	# ---- What stays plain: eyes, brows, teeth, everything small in the face, and what shines by itself.
	plain = np.zeros(len(s.sizes), bool)
	skull, front = -1, 0
	if hero not in GROUPS:
		head = s.bones.index("head")
		skull = max((i for i in range(len(table)) if s.B[I[s.first[i], 0]] == head and table[i][1] == SKIN), key=lambda i: table[i][0])
		front = s.P[np.unique(I[pa == skull])][:, 2].min()
	for i, (n, kind, bone, c, size, col) in enumerate(table):
		if hero in GROUPS:                       # Eyes, and what shines.
			plain[i] = kind == GLOW or (kind == LEATHER and size.max() < .14 and ("head" in bone or "body" in bone) and (col.max() < .12 or col.min() > .8))
		elif kind == GLOW or any(inside(c, b) for b in set_up.get("plain", ())):
			plain[i] = True
		elif set_up.get("fur"):
			plain[i] = (kind == HAIR and n not in set_up["twins"] and size.max() < .45) or (kind == LEATHER and col.min() > .72 and n > 300)
		elif bone in ("head", "jaw") and i != skull and size.max() < .17 and c[2] < front + .22 and abs(c[0]) < .22 and (kind != HAIR or size.max() < .13):
			plain[i] = True
	print("plain pieces:", [(i, table[i][0], table[i][1]) for i in np.nonzero(plain)[0]][:60])
	# ---- How much brighter or darker than the plain picture, every spot where it belongs.
	ratio, baseimg, M, vis, score, sheets = {}, {}, {}, np.zeros((len(I), len(views))), np.zeros((len(I), len(views))), {}
	turned, gain = np.zeros_like(vis), np.zeros((len(s.sizes), len(views)))
	for k, v in enumerate(views):
		ids = seen[v][0]
		b, q = cv2.imread(os.path.join(SRC, hero, "base_%s.png" % v))[..., ::-1].astype(np.float32) / 255, paints[v]
		m = ids[::2, ::2] >= 0
		g = lambda a: (cv2.GaussianBlur(cv2.cvtColor(a, cv2.COLOR_RGB2GRAY), (0, 0), 1.2) * 255).astype(np.uint8)
		flow = cv2.DISOpticalFlow_create(cv2.DISOPTICAL_FLOW_PRESET_MEDIUM).calc(g(b), g(q), None)
		far = np.linalg.norm(flow, axis=-1)
		edge = cv2.GaussianBlur(np.hypot(*(cv2.Sobel(g(b), cv2.CV_32F, *d) for d in ((1, 0), (0, 1)))), (0, 0), 1.5)
		ok = (far < 3) & m & (edge > 12)        # Only edges say where something lies.
		flow = smooth(flow, ok, 14)
		print("%s: off by %.2f px, %.0f%% trusted, moved back by up to %.2f px" % (v, np.median(far[m]), ok[m].mean() * 100, np.linalg.norm(flow, axis=-1)[m].max()))
		y, x = np.mgrid[0:N, 0:N].astype(np.float32)
		q = cv2.remap(q, x + flow[..., 0], y + flow[..., 1], cv2.INTER_LINEAR)
		ratio[v], baseimg[v], M[v] = np.log((q + EPS) / (b + EPS)), b, m
		if hero in GROUPS:                       # The flag of the other team has another colour: only light and shade count there.
			flag = m & (s.kind[np.maximum(ids[::2, ::2], 0)] == CLOTH)
			ratio[v][flag] = np.log((q @ LUM + EPS) / (b @ LUM + EPS))[flag][:, None]
		Pv = P
		fn = np.cross(Pv[I[:, 1]] - Pv[I[:, 0]], Pv[I[:, 2]] - Pv[I[:, 0]])
		area = np.linalg.norm(fn, axis=1) / 2
		fn /= (area * 2 + 1e-12)[:, None]
		back = axes(*s.views[v][:2])[2]
		full = area * np.abs(fn @ back) * (2 * N / s.views[v][3]) ** 2
		vis[:, k] = np.where(full > 1, np.minimum(np.bincount(ids[ids >= 0], minlength=len(I)) / np.maximum(full, 1), 1), 0)
		c = project(Pv, s.views[v], 1.0)[I][..., :2]
		vis[((c < .015) | (c > .985)).any((1, 2)), k] = 0
		turned[:, k] = np.clip(fn @ back, 0, 1)
		gain[:, k] = np.bincount(pa, area * turned[:, k] * vis[:, k])
	# Each part wears either the picture of the face or that of the whole body, never both: no seam across a sleeve.
	use = np.ones_like(gain, bool)
	if "face" in views and "front" in views and not set_up.get("fur"):
		a, b = views.index("face"), views.index("front")
		use[:, a] = gain[:, a] * 1.25 > gain[:, b]
		use[:, b] = ~use[:, a]
	for k, v in enumerate(views):
		if not set_up.get("fur"):
			sheets.update(covered(s, v, k, s.P, *seen[v], turned[:, k], plain | ~use[:, k], vis))
			vis[:, k] = np.where(vis[:, k] > .05, np.maximum(vis[:, k], .6), 0)     # What hides the rest of it lies right on top.
		score[:, k] = np.where((vis[:, k] > .4) & use[pa, k], vis[:, k] * turned[:, k] * (1.6 if v == "face" else 1), 0)
	best = np.where((score.max(1) > .05) & ~plain[pa], score.argmax(1), -1)
	# ---- One colour gets one paint in all pictures. Most of the shift of a whole colour is only the painter's light.
	cv2.setRNGSeed(3)
	sample = np.concatenate([baseimg[v][M[v]][::7] for v in views])
	cen = cv2.kmeans(sample, 10, None, (3, 40, 1e-4), 3, cv2.KMEANS_PP_CENTERS)[2]
	def soft(b):
		w = np.exp(-((b[..., None, :] - cen) ** 2).sum(-1) / .012) + 1e-9
		return (w / w.sum(-1, keepdims=True)).astype(np.float32)
	W = {v: soft(baseimg[v]) for v in views}
	cnt = np.stack([W[v][M[v]].sum(0) for v in views])
	mean = np.stack([W[v][M[v]].T @ ratio[v][M[v]] for v in views]) / np.maximum(cnt, 1)[..., None]
	goal = set_up.get("shift", .5) * (mean * cnt[..., None]).sum(0) / np.maximum(cnt.sum(0), 1)[..., None]
	for c, g in zip(cen, goal):
		print("  colour", (c[:3] * 255).astype(int), "becomes x", np.exp(g).round(2))
	for k, v in enumerate(views):
		ratio[v] = ratio[v] + W[v] @ ((goal - mean[k]) * np.clip(cnt[k] / 400, 0, 1)[:, None]).astype(np.float32)
		# The broad light and shade is all that is left of the painting when he is small on the screen: it is laid on thicker.
		rel = ratio[v] - W[v] @ goal.astype(np.float32)
		broad = smooth(rel @ LUM, M[v], .020 / s.views[v][3] * N)
		strong, wide = set_up.get("strong", STRONG), set_up.get("broad", BROAD)
		ids = seen[v][0][::2, ::2]
		body = ~((ids >= 0) & (s.kind[np.maximum(ids, 0)] == SKIN))[..., None]
		ratio[v] = (ratio[v] + body * ((strong - 1) * rel + (wide - strong) * broad[..., None])).astype(np.float32)
	# ---- Edges: what the painter let run over the edge gives way to the paint further in.
	for v in views:
		ids = seen[v][0][::2, ::2]
		t = np.maximum(ids, 0)
		pc, kd = np.where(ids >= 0, pa[t], -1), np.where(ids >= 0, s.kind[t], 0)
		big = np.bincount(pc[pc >= 0], minlength=len(s.sizes))
		shy = cv2.dilate(np.isin(pc, np.nonzero(plain)[0]).astype(np.uint8), np.ones((9, 9) if v == "face" else (5, 5), np.uint8)) > 0
		same = np.ones_like(M[v])
		for rad in range(1, 5):                 # How far each pixel lies inside its own piece.
			e = np.ones_like(M[v])
			for dy, dx in ((0, rad), (0, -rad), (rad, 0), (-rad, 0), (rad, rad), (-rad, -rad), (rad, -rad), (-rad, rad)):
				e &= np.roll(pc, (dy, dx), (0, 1)) == pc
			same = same & e
			if rad == 1: near1 = same.copy()
			if rad == 2: near2 = same.copy()
		skin_in = same if v == "face" else near2
		for i in np.nonzero(big > 60)[0]:
			kind = table[i][1]
			if kind == HAIR and set_up.get("fur"):
				continue
			m = pc == i
			deep = (skin_in if kind == SKIN else near1) & m
			if deep.sum() < 30:
				continue
			y, x = np.nonzero(m)
			cut = np.s_[max(y.min() - 1, 0):y.max() + 2, max(x.min() - 1, 0):x.max() + 2]
			r, d, mm = ratio[v][cut], deep[cut], m[cut]
			put = mm & ~d
			filled = spread(r, d)
			r[put] = filled[put]
			if kind == SKIN and i == skull:      # Beside eyes, brows and lips: a soft mean instead of the smear of the nearest spot.
				soft_ = smooth(r, d & ~shy[cut], 6)
				r[mm & shy[cut]] = soft_[mm & shy[cut]]
			if kind == SKIN and i == skull and "whiskers" in set_up:
				hairs = np.isin(pc, [k for k in np.nonzero(plain)[0] if table[k][0] == set_up["whiskers"]])
				far = 9 if v == "face" else 5
				band = cv2.dilate(hairs.astype(np.uint8), cv2.getStructuringElement(cv2.MORPH_ELLIPSE, (2 * far + 1,) * 2)) > 0
				good, todo = deep & ~band, (m | hairs) & band
				fur, done = ratio[v].copy(), np.zeros_like(todo)
				for dy in [q * w for q in range(far * 2, far * 9, 3) for w in (1, -1)]:      # Fur from right above or below.
					src, fits = np.roll(ratio[v], dy, 0), np.roll(good, dy, 0) & todo & ~done
					fur[fits] = src[fits]
					done |= fits
				w = cv2.GaussianBlur(done.astype(np.float32), (0, 0), 1.5)[..., None] * done[..., None]
				ratio[v] = np.where(hairs[..., None] & done[..., None], fur, ratio[v] * (1 - w) + fur * w).astype(np.float32)
		lo, hi = np.log(.30), np.log(1.98)
		if not set_up.get("fur"):                # Deep shade never turns into holes.
			r = (ratio[v] @ LUM)[..., None]
			tint = .30 * np.tanh((ratio[v] - r) / .30)                       # And no part takes on the colour of its neighbour.
			ratio[v] = (np.where(r < 0, .75 * np.tanh(r / .75), r) + tint).astype(np.float32)
		if not set_up.get("fur"):                # Faces and hands stay calm.
			sk = (kd == np.float64(SKIN))[..., None]
			ratio[v] = np.where(sk, np.clip(ratio[v] * .6, np.log(.72), np.log(1.3)), ratio[v]).astype(np.float32)
		# Nothing gets so bright that the sun makes it glow.
		mm, bar = M[v], seen[v][1][::2, ::2]
		own = (C[I[ids[mm]]][..., :3] * bar[mm][..., None]).sum(1)
		if "dark" in set_up:
			x = ratio[v][mm]
			less = set_up["dark"] + (1 - set_up["dark"]) * np.clip((own.max(1) - .4) / .2, 0, 1)      # Little by little, without an edge.
			x *= np.where((kd[mm] != np.float64(HAIR)) & (x @ LUM > 0), less, 1)[:, None]
			ratio[v][mm] = x
		room = np.minimum(np.log((.86 + EPS) / (own.max(1) + EPS)), np.log((.66 + EPS) / (own @ LUM + EPS)))
		over = np.zeros((N, N), np.float32)
		over[mm] = np.maximum((ratio[v][mm] @ LUM) - np.maximum(room, .03), 0)
		ratio[v] = np.clip(ratio[v] - over[..., None], lo, hi).astype(np.float32)
		if hero in GROUPS:                       # And the cloth of the flag ends without any colour of its own.
			flag = mm & (kd == np.float64(CLOTH))
			ratio[v][flag] = (ratio[v] @ LUM)[flag][:, None]
	# ---- One texture. Towards the sides the painting fades into the plain surface, so front and back never meet in a seam.
	atlas, alpha, place = np.zeros((T, T, 3), np.float32), np.zeros((T, T), np.float32), {}
	for v in views:
		ids, bar = (a[::2, ::2] for a in seen[v])
		m = ids >= 0
		f = I[ids[m]]
		nn = (s.N[f] * bar[m][..., None]).sum(1)
		nn /= np.linalg.norm(nn, axis=1)[:, None] + 1e-9
		x = np.clip((nn @ axes(*s.views[v][:2])[2] - .14) / .30, 0, 1)
		x = x * x * (3 - 2 * x)
		a = np.ones((N, N), np.float32)
		a[m] = np.where(s.kind[ids[m]] == HAIR, np.maximum(x, 1 if set_up.get("fur") else .6), x)
		a = spread(a, m)
		ys, xs = np.nonzero(m)
		x0, x1, y0, y1 = max(xs.min() - 3, 0), min(xs.max() + 4, N), max(ys.min() - 3, 0), min(ys.max() + 4, N)
		z = (1024 - 16) / max(x1 - x0, y1 - y0)
		cx, cy = CELLS[v]
		place[v] = (z, cx + 8 - x0 * z, cy + 8 - y0 * z)
		A = np.float32([[z, 0, place[v][1]], [0, z, place[v][2]]])
		cell = np.s_[cy:cy + 1024, cx:cx + 1024]
		atlas[cell] = cv2.warpAffine(spread(ratio[v], m), A, (T, T), flags=cv2.INTER_CUBIC, borderMode=cv2.BORDER_REPLICATE)[cell]
		alpha[cell] = cv2.warpAffine(a, A, (T, T), flags=cv2.INTER_LINEAR, borderMode=cv2.BORDER_REPLICATE)[cell]
		print("%s: %d px a metre" % (v, z * N / s.views[v][3]))
	def to_uv(px, v, piece=None):
		z, tx, ty = place.get((v, piece), place[v])
		return np.stack([(px[..., 0] * z + tx) / T, (px[..., 1] * z + ty) / T], -1)
	atlas[1024:, 1024:], alpha[1024:, 1024:] = 0, 0
	alpha[2030:, 1540:] = 1
	lay_sheets(s, hero, sheets, ratio, atlas, alpha, place)
	tex = np.clip(np.exp(atlas) * .5, 0, 1)
	out_tex = os.path.join(ROOT, "assets", "textures", "own_%s.webp" % hero)
	cv2.imwrite(out_tex, (np.dstack([tex[..., ::-1], alpha]) * 255 + .5).astype(np.uint8), [cv2.IMWRITE_WEBP_QUALITY, 94])
	if not os.path.exists(out_tex + ".import"):
		with open(out_tex + ".import", "w", newline="\n") as f:
			f.write("[remap]\n\nimporter=\"texture\"\ntype=\"CompressedTexture2D\"\n\n[params]\n\ncompress/mode=2\ncompress/high_quality=true\nmipmaps/generate=true\ndetect_3d/compress_to=0\n")
	# ---- Where every corner lies on the texture.
	calm = np.array([any(inside(row[3], b) for b in set_up.get("calm", ())) for row in s.table()])
	uv0 = np.where((plain | calm)[pa][:, None, None], CALM, NONE).repeat(3, 1)
	for k, v in enumerate(views):
		px = project(s.P, s.views[v], N)[..., :2]
		m = (best == k) & ~np.isin(pa, [i for w, i in sheets if w == v])
		uv0[m] = to_uv(px[I[m]], v)
		for i in [i for w, i in sheets if w == v]:
			m = (best == k) & (pa == i)
			uv0[m] = to_uv(px[I[m]], v, i)
	if hero in GROUPS:
		return share(s, hero, best, score, uv0)
	glb = os.path.join(ROOT, "assets", "models", "champ_%s.glb" % hero)
	new = Shape(glb)
	uv, how = carry(s, new, hero, views, best, uv0, to_uv)
	if "twins" in set_up:
		borrow(s, new, set_up["twins"], views, vis, uv, how, to_uv)
	ar = np.linalg.norm(np.cross(new.P[new.I[:, 1]] - new.P[new.I[:, 0]], new.P[new.I[:, 2]] - new.P[new.I[:, 0]]), axis=1)
	print("surface: %.0f%% painted, %.0f%% borrowed, %.0f%% plain" % tuple(ar[how == h].sum() / ar.sum() * 100 for h in (1, 2, 0)))
	write(glb, new.I, uv)
	print("->", os.path.normpath(out_tex), os.path.getsize(out_tex) // 1024, "KB")


def share(s, name, best, score, uv0):
	"""Copies of one part (four legs) are one mesh: each triangle takes the picture in which one of them is seen best."""
	path = os.path.join(ROOT, "assets", "models", GROUPS[name][0])
	lead = s.B[s.I[:, 0]].astype(int)
	parts = {}
	for k, bone in enumerate(s.bones):
		mesh, q, flip = bone.split("/")
		if flip == "1":
			parts.setdefault((mesh, int(q)), []).append(np.nonzero(lead == k)[0])
	done = total = 0
	for (mesh, q), copies in parts.items():
		# One copy for each picture and connected piece: paint of two legs never meets on one surface.
		piece = s.piece[copies[0]] - s.piece[copies[0][0]]
		how_well = np.stack([np.where(best[c] >= 0, score[c].max(1), 0) for c in copies])
		side = np.stack([best[c] for c in copies])
		sure = np.zeros_like(how_well)
		for k in range(score.shape[1]):
			w = np.where(side == k, how_well, 0)
			top = np.stack([np.bincount(piece, x, piece.max() + 1) for x in w]).argmax(0)[piece]
			sure = np.maximum(sure, np.where(np.arange(len(copies))[:, None] == top, w, 0))
		pick = np.stack(copies)[sure.argmax(0), np.arange(len(copies[0]))]
		pick = np.where(sure.max(0) > 0, pick, copies[0])
		if len(copies) > 1:
			lost = pick[sure.max(0) == 0]
			best[lost], uv0[lost] = -1, NONE
		j, b = read(path)
		m = next(i for i, x in enumerate(j["meshes"]) if x["name"] == mesh)
		I = accessor(j, b, j["meshes"][m]["primitives"][q]["indices"]).reshape(-1, 3).astype(int)
		assert len(I) == len(pick)
		write(path, I, uv0[pick], m, q)
		done, total = done + (best[pick] >= 0).sum(), total + len(pick)
	print("%s: %.0f%% of the triangles painted" % (name, 100 * done / total))


def covered(s, v, k, P, ids, bar, facing, skip, vis):
	"""Parts that something else hides from a distance (trousers behind an apron): each gets a sheet of its own, where the hidden stretch is filled in."""
	view, ids, bar, out = s.views[v], ids[::2, ::2], bar[::2, ::2], {}
	area = np.linalg.norm(np.cross(P[s.I[:, 1]] - P[s.I[:, 0]], P[s.I[:, 2]] - P[s.I[:, 0]]), axis=1) / 2
	m = ids >= 0
	z, pc = np.full((N, N), -1e9), np.full((N, N), -1)
	deep = project(P, view, N)[:, 2]
	z[m], pc[m] = (deep[s.I[ids[m]]] * bar[m]).sum(1), s.piece[ids[m]]
	count = np.bincount(pc[m], minlength=len(s.sizes))
	for i in np.nonzero((count > 60) & ~skip)[0]:
		part = slice(s.first[i], s.first[i + 1])
		if count[i] > .97 * (area[part] * facing[part]).sum() * (N / view[3]) ** 2:
			continue
		one, w = draw(P, s.I[part], view, N)
		r = one >= 0
		own = np.full((N, N), -1e9)
		own[r] = (deep[s.I[part][one[r]]] * w[r]).sum(1)
		lead, over = np.zeros((N, N), int), np.zeros((N, N), int)
		lead[r], over[m] = s.B[s.I[part][one[r], 0]], s.B[s.I[ids[m], 0]]
		far = r & (pc != i) & (z - own > np.where(lead == over, .025, .012))     # Far above it, or moving on its own.
		if far.sum() < max(40, .03 * r.sum()):
			continue
		good = r & (pc == i) & (cv2.dilate(far.astype(np.uint8), np.ones((13, 13), np.uint8)) == 0)
		if good.sum() < max(40, .12 * r.sum()):
			continue
		ys, xs = np.nonzero(r)
		cut = np.s_[max(ys.min() - 2, 0):ys.max() + 3, max(xs.min() - 2, 0):xs.max() + 3]
		out[v, int(i)] = (cut, one[cut], w[cut], good[cut])
		vis[part, k] = np.maximum(vis[part, k], .6)
	return out


def lay_sheets(s, hero, sheets, ratio, atlas, alpha, place):
	"""Packs the sheets into the free corner of the texture."""
	keys = sorted(sheets, key=lambda q: -sheets[q][1].shape[0])
	limit = {v: min(1, 620 / (N / s.views[v][3])) for v in CELLS if v in s.views}      # No sheet is finer than this many pixels a metre.
	def pack(f):
		x = y = row = 0
		at = {}
		for q in keys:
			h, w = (int(np.ceil(n * f * limit[q[0]])) + 12 for n in sheets[q][1].shape)
			if x + w > 1016:
				x, y, row = 0, y + row, 0
			if w > 1016 or y + h > 998:
				return None
			at[q] = (x, y, w, h)
			x, row = x + w, max(row, h)
		return at
	f = 1.0
	while pack(f) is None:
		f *= .96
	at = pack(f)
	for v, i in keys:
		cut, one, w, good = sheets[v, i]
		r, px = ratio[v][cut], N / s.views[v][3]
		d = distance_transform_edt(~good)
		near, wide = spread(r, good), smooth(r, good, .045 * px)
		t = np.clip(d / (.05 * px), 0, 1)[..., None]
		fill = near * (1 - t) + np.where(cv2.GaussianBlur(good.astype(np.float32), (0, 0), .045 * px)[..., None] > .01, wide, near) * t
		m = one >= 0
		nn = (s.N[s.I[s.first[i] + one[m]]] * w[m][..., None]).sum(1)
		nn /= np.linalg.norm(nn, axis=1)[:, None] + 1e-9
		x = np.clip((nn @ axes(*s.views[v][:2])[2] - .14) / .30, 0, 1)
		a = np.zeros(one.shape, np.float32)
		a[m] = x * x * (3 - 2 * x) * np.clip(2 - d[m] / (.12 * px), 0, 1)
		a = spread(a, m)
		x0, y0, ww, hh = at[v, i]
		z = f * limit[v]
		A = np.float32([[z, 0, 6], [0, z, 6]])
		put = lambda q: cv2.warpAffine(q.astype(np.float32), A, (ww, hh), flags=cv2.INTER_AREA if z < .7 else cv2.INTER_LINEAR, borderMode=cv2.BORDER_REPLICATE)
		cell = np.s_[1028 + y0:1028 + y0 + hh, 1028 + x0:1028 + x0 + ww]
		atlas[cell], alpha[cell] = put(fill), put(a)
		place[v, i] = (z, 1028 + x0 + 6 - cut[1].start * z, 1028 + y0 + 6 - cut[0].start * z)
	print("%d sheets for parts that are partly covered, at %.0f%% size" % (len(keys), f * 100))


def carry(s, new, hero, views, best, uv0, to_uv):
	"""From the model that was painted to today's model, piece by piece."""
	uv, how = np.tile(NONE, (len(new.I), 3, 1)), np.zeros(len(new.I), int)
	if len(new.I) == len(s.I) and np.abs(new.P[new.I] - s.P[s.I]).max() < 1e-5:
		return uv0.copy(), (best >= 0).astype(int)
	assert len(s.sizes) == len(new.sizes), "The model has other pieces than the one that was painted: %d, %d" % (len(new.sizes), len(s.sizes))
	for i in range(len(new.sizes)):
		if new.kind[new.first[i]] == GLOW:
			continue
		a, b = slice(s.first[i], s.first[i + 1]), slice(new.first[i], new.first[i + 1])
		A, B = s.P[s.I[a]], new.P[new.I[b]]
		dist, near = cKDTree(A.mean(1)).query(B.mean(1))
		if np.percentile(dist, 80) < .004:            # It stands where it stood: each corner looks up its own place.
			w = np.where(dist < .03, best[a][near], -1)
			for k, v in enumerate(views):
				m = w == k
				uv[b][m] = to_uv(project(B[m].reshape(-1, 3), s.views[v], N).reshape(-1, 3, 3), v, i)
			how[b] = w >= 0
		elif len(A) == len(B):                        # It has moved: corner by corner, if the two are the same shape.
			X, Y = A.reshape(-1, 3), np.c_[B.reshape(-1, 3), np.ones(len(B) * 3)]
			off = np.abs(Y @ np.linalg.lstsq(Y, X, rcond=None)[0] - X).max()
			if off < .012:
				uv[b], how[b] = uv0[a], best[a] >= 0
	return uv, how


def borrow(s, new, twins, views, vis, uv, how, to_uv):
	"""Quills nobody sees in the pictures wear the paint of one of the same make."""
	def frame(X, tri):
		e = max(4, len(tri) // 6)
		o, q = X[tri[:e]].reshape(-1, 3).mean(0), X[tri[-e:]].reshape(-1, 3).mean(0)
		d, pts = q - o, X[np.unique(tri)]
		t = (pts - o) @ d / (d @ d)
		o, d = o + d * t.min(), d * (t.max() - t.min())
		q = pts - o - np.outer((pts - o) @ d / (d @ d), d)
		w = np.linalg.svd(q - q.mean(0), full_matrices=False)[2][0]
		w -= d * (w @ d) / (d @ d)
		w /= np.linalg.norm(w)
		mid = q @ w
		c, h = (mid.max() + mid.min()) / 2, (mid.max() - mid.min()) / 2 + 1e-6
		return lambda p: (np.clip((p - o) @ d / (d @ d), 0, 1), np.clip(((p - o - ((p - o) @ d / (d @ d))[..., None] * d) @ w - c) / h, -1, 1)), np.linalg.norm(d)
	curve = lambda t, u: np.stack([np.ones_like(t), t, t * t, u, u * t], -1)
	fn = np.cross(s.P[s.I[:, 1]] - s.P[s.I[:, 0]], s.P[s.I[:, 2]] - s.P[s.I[:, 0]])
	area = np.linalg.norm(fn, axis=1)
	fn /= area[:, None] + 1e-12
	donors = {}
	for i, n in enumerate(s.sizes):
		part = slice(s.first[i], s.first[i + 1])
		if s.kind[part.start] != HAIR or n not in twins:
			continue
		tri = s.I[part]
		for k, v in enumerate(views):
			f = fn[part] @ axes(*s.views[v][:2])[2]
			if (f > .15).sum() < 4:
				continue
			w = area[part] * np.clip(f, 0, 1)
			good = (vis[part, k] * w).sum() / w.sum()
			if good < (.72 if n != 96 else .55):
				continue
			fr, l = frame(s.P, tri)
			idx = np.unique(tri)
			px = project(s.P[idx], s.views[v], N)[:, :2]
			t, u = fr(s.P[idx])
			sol = np.linalg.lstsq(curve(t, u), px, rcond=None)[0]
			ln = np.linalg.norm(px[t.argmax()] - px[t.argmin()])
			if ln >= 18 and np.linalg.norm(curve(t, u) @ sol - px, axis=1).max() <= .30 * ln:
				donors.setdefault(int(n), []).append((good * ln * (.7 if v == "face" else 1), v, sol, l, i))
	for n, d in donors.items():
		d.sort(key=lambda x: -x[0])
		print("quills with %d sides: %d painted ones to borrow from" % (n, len(d)))
	rnd = np.random.default_rng(5)
	for i, n in enumerate(new.sizes):
		part = slice(new.first[i], new.first[i + 1])
		miss = how[part] == 0
		if new.kind[part.start] != HAIR or int(n) not in donors or not miss.any():
			continue
		pool = donors[int(n)]
		fr, l = frame(new.P, new.I[part])
		mine = [d for d in pool if d[4] == i]
		near = sorted(pool[:max(12, len(pool) * 2 // 3)], key=lambda d: abs(np.log(d[3] / l)))[:12]
		d = mine[0] if mine else near[rnd.integers(len(near))]
		t, u = fr(new.P[new.I[part]])
		q = to_uv(curve(t * .94 + .02, u * .80) @ d[2], d[1])
		whole = miss if (~miss).mean() > .35 or mine else np.ones(len(miss), bool)
		uv[part][whole] = q[whole]
		how[part][whole] = 2


def write(path, I, uv, mesh=0, part=0):
	"""Adds the places on the texture to the model. Corners that belong to two places are doubled."""
	j, b = read(path)
	p = j["meshes"][mesh]["primitives"][part]
	names = [k for k in p["attributes"] if k != "TEXCOORD_2"]
	A = {k: accessor(j, b, p["attributes"][k]) for k in names}
	_, same = np.unique(np.concatenate([A[k].view(np.uint8).reshape(len(A[k]), -1) for k in names], 1), axis=0, return_inverse=True)     # Undoes the doubling of an earlier run.
	key = np.concatenate([same.reshape(-1)[I].reshape(-1, 1).astype(np.int64), np.round(uv.reshape(-1, 2) * T * 8).astype(np.int64)], 1)
	uniq, first, inv = np.unique(key, axis=0, return_index=True, return_inverse=True)
	src = I.reshape(-1)[first]
	# New numbers in the order in which the triangles use them.
	inv = inv.reshape(-1)
	_, at = np.unique(inv, return_index=True)
	order = np.argsort(at)
	rank = np.empty(len(order), int)
	rank[order] = np.arange(len(order))
	src, places, I3 = src[order], (uniq[order, 1:] / (T * 8)).astype("<f4"), rank[inv]
	new = {}
	def put(a, x):
		assert a["bufferView"] not in new
		new[a["bufferView"]] = x.tobytes()
		a["count"], a["byteOffset"] = len(x), 0
	for k in names:
		a = j["accessors"][p["attributes"][k]]
		put(a, A[k][src])
		if "min" in a:
			a["min"], a["max"] = A[k][src].min(0).tolist(), A[k][src].max(0).tolist()
	a = j["accessors"][p["indices"]]
	big = len(src) > 65535
	a["componentType"] = 5125 if big else 5123
	put(a, I3.astype("<u4" if big else "<u2"))
	if "TEXCOORD_2" not in p["attributes"]:
		j["bufferViews"].append({"buffer": 0, "byteOffset": 0, "byteLength": 0, "target": 34962})
		j["accessors"].append({"bufferView": len(j["bufferViews"]) - 1, "componentType": 5126, "count": 0, "type": "VEC2"})
		p["attributes"]["TEXCOORD_2"] = len(j["accessors"]) - 1
	put(j["accessors"][p["attributes"]["TEXCOORD_2"]], places)
	blob = bytearray()
	for i, v in enumerate(j["bufferViews"]):
		x = new.get(i, b[v.get("byteOffset", 0):v.get("byteOffset", 0) + v["byteLength"]])
		blob += b"\0" * (-len(blob) % 4)
		v["byteOffset"], v["byteLength"] = len(blob), len(x)
		blob += x
	blob += b"\0" * (-len(blob) % 4)
	j["buffers"][0]["byteLength"] = len(blob)
	t = json.dumps(j, separators=(",", ":"), ensure_ascii=False).encode()
	t += b" " * (-len(t) % 4)
	with open(path, "wb") as f:
		f.write(struct.pack("<4sII", b"glTF", 2, 28 + len(t) + len(blob)) + struct.pack("<I4s", len(t), b"JSON") + t + struct.pack("<I4s", len(blob), b"BIN\0") + blob)
	if not mesh + part:
		print("corners", len(src))


if __name__ == "__main__":
	if len(sys.argv) != 3 or sys.argv[1] not in ("base", "bake"):
		sys.exit(__doc__)
	{"base": base, "bake": bake}[sys.argv[1]](sys.argv[2])
