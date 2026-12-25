"""Bakes how hidden and how thin every vertex is into the finished .glb files.

  blender --background --factory-startup --python tools/blender/bake_shade.py -- [kit ...]      (default: all of assets/models)

UV2.x = occlusion (0 = open, 1 = hidden in a fold), UV2.y = thinness (1 = light shines through: ears, noses, fingers, cloth).
common.export() runs it after every build. Meshes without UV2 read 0 = nothing hidden.
Nothing else in the file changes. Running it twice replaces the old values.
"""
import glob, json, math, os, struct, sys, time
import numpy as np
from mathutils import Vector
from mathutils.bvhtree import BVHTree

ROOT = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "..", "assets", "models")
RAYS = 72
# How far a neighbour still throws shade, in metres.
REACH = {"env": 1.6, "units": 0.55, "fx": 0.5}
THIN = 0.16  # Walls thinner than this let light through.


def read(path):
    data = open(path, "rb").read()
    size = struct.unpack("<I", data[12:16])[0]
    doc = json.loads(data[20:20 + size])
    start = 20 + size + 8
    return doc, bytearray(data[start:start + struct.unpack("<I", data[20 + size:24 + size])[0]])


def write(path, doc, blob):
    while len(blob) % 4:
        blob.append(0)
    doc["buffers"][0]["byteLength"] = len(blob)
    text = json.dumps(doc, separators=(",", ":")).encode()
    text += b" " * (-len(text) % 4)
    with open(path, "wb") as f:
        f.write(struct.pack("<4sII", b"glTF", 2, 12 + 8 + len(text) + 8 + len(blob)))
        f.write(struct.pack("<I4s", len(text), b"JSON") + text + struct.pack("<I4s", len(blob), b"BIN\0") + blob)


KIND = {5121: np.uint8, 5123: np.uint16, 5125: np.uint32, 5126: np.float32}
WIDTH = {"SCALAR": 1, "VEC2": 2, "VEC3": 3, "VEC4": 4}


def fetch(doc, blob, index):
    acc = doc["accessors"][index]
    view = doc["bufferViews"][acc["bufferView"]]
    kind, width = np.dtype(KIND[acc["componentType"]]), WIDTH[acc["type"]]
    offset, step = view.get("byteOffset", 0) + acc.get("byteOffset", 0), view.get("byteStride", kind.itemsize * width)
    raw = np.frombuffer(bytes(blob[offset:offset + step * (acc["count"] - 1) + kind.itemsize * width]), np.uint8)
    rows = np.lib.stride_tricks.as_strided(raw, (acc["count"], kind.itemsize * width), (step, 1))
    return rows.copy().view(kind).reshape(acc["count"], width)


def sphere_part():
    """Directions around +Z, denser where they count more."""
    out = []
    for i in range(RAYS):
        z = math.sqrt(1.0 - (i + 0.5) / RAYS)
        a = i * 2.399963
        r = math.sqrt(1.0 - z * z)
        out.append(Vector((r * math.cos(a), r * math.sin(a), z)))
    return out


def bake(kit):
    path = os.path.join(ROOT, kit + ".glb")
    doc, blob = read(path)
    reach, rays = REACH.get(kit, 0.42), sphere_part()
    begin = time.time()
    count = 0
    for mesh in doc["meshes"]:
        parts = [(p, fetch(doc, blob, p["attributes"]["POSITION"]), fetch(doc, blob, p["attributes"]["NORMAL"]),
                  fetch(doc, blob, p["indices"]).reshape(-1, 3)) for p in mesh["primitives"]]
        points, faces = [], []
        for _, pos, _, tri in parts:
            faces += (tri.astype(np.int64) + len(points)).tolist()
            points += pos.tolist()
        tree = BVHTree.FromPolygons(points, faces, epsilon=0.0)
        known = {}
        for prim, pos, nor, _ in parts:
            out = np.zeros((len(pos), 2), np.float32)
            for i in range(len(pos)):
                key = tuple(np.round(np.concatenate([pos[i] * 2000.0, nor[i] * 20.0])).astype(int))
                if key not in known:
                    n = Vector(nor[i].tolist())
                    n = n.normalized() if n.length > 0.01 else Vector((0, 1, 0))
                    turn = n.to_track_quat("Z", "Y")
                    origin = Vector(pos[i].tolist()) + n * 0.006
                    shade = 0.0
                    for ray in rays:
                        hit = tree.ray_cast(origin, turn @ ray, reach)
                        if hit[0] is not None:
                            shade += (1.0 - hit[3] / reach) ** 0.7
                    # Straight and slanted through the body to the other side.
                    wall = []
                    inside = Vector(pos[i].tolist()) - n * 0.004
                    for ray in rays[:9]:
                        hit = tree.ray_cast(inside, turn @ -ray, THIN * 2.0)
                        wall.append(hit[3] if hit[0] is not None else THIN * 2.0)
                    known[key] = (min(1.0, shade / RAYS * 1.25), max(0.0, 1.0 - sorted(wall)[len(wall) // 2] / THIN))
                out[i] = known[key]
            count += len(pos)
            old = prim["attributes"].get("TEXCOORD_1")
            if old is not None and doc["accessors"][old]["type"] == "VEC2":
                view = doc["bufferViews"][doc["accessors"][old]["bufferView"]]
                offset = view["byteOffset"]
                blob[offset:offset + out.nbytes] = out.tobytes()
                continue
            while len(blob) % 4:
                blob.append(0)
            doc["bufferViews"].append({"buffer": 0, "byteOffset": len(blob), "byteLength": out.nbytes, "target": 34962})
            doc["accessors"].append({"bufferView": len(doc["bufferViews"]) - 1, "componentType": 5126, "count": len(pos), "type": "VEC2"})
            prim["attributes"]["TEXCOORD_1"] = len(doc["accessors"]) - 1
            blob += out.tobytes()
    write(path, doc, blob)
    print("BAKED %s: %d vertices in %.0f s" % (kit, count, time.time() - begin), flush=True)


if __name__ == "__main__":
    names = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
    for kit in names or [os.path.basename(f)[:-4] for f in sorted(glob.glob(os.path.join(ROOT, "*.glb")))]:
        bake(kit)
