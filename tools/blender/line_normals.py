"""Gives every hero the directions in which its outline grows (assets/shaders/hero_line.gdshaderinc).

A hard edge has two normals, and a line that follows them tears open there. So the normals of all corners at one spot are
averaged and stored as TANGENT, which nothing else in the hero shader needs: Godot bends it with the bones.

  python tools/blender/line_normals.py [file.glb ...]      (default: all heroes; common.export does it for new ones)
"""
import glob
import json
import os
import struct
import sys

import numpy as np

HERE = os.path.dirname(os.path.abspath(__file__))
MODELS = os.path.join(HERE, "..", "..", "assets", "models")
KIND = {5121: np.uint8, 5123: np.uint16, 5125: np.uint32, 5126: np.float32}
WIDE = {"SCALAR": 1, "VEC2": 2, "VEC3": 3, "VEC4": 4}


def values(gltf, blob, index):
    accessor = gltf["accessors"][index]
    view = gltf["bufferViews"][accessor["bufferView"]]
    kind, wide, count = KIND[accessor["componentType"]], WIDE[accessor["type"]], accessor["count"]
    start = view.get("byteOffset", 0) + accessor.get("byteOffset", 0)
    step = view.get("byteStride", 0) or kind().itemsize * wide
    raw = np.frombuffer(blob, np.uint8, step * (count - 1) + kind().itemsize * wide, start)
    rows = np.lib.stride_tricks.as_strided(raw, (count, kind().itemsize * wide), (step, 1))
    return np.frombuffer(rows.tobytes(), kind).reshape(count, wide)


def outward(points, normals, corners):
    """One direction per corner point: the mean of the faces around the spot, each weighed by its angle there."""
    _, spot = np.unique(np.round(points / 0.0002).astype(np.int64), axis=0, return_inverse=True)
    spot = spot.reshape(-1)
    total = np.zeros((spot.max() + 1, 3))
    a, b, c = (points[corners[:, i]].astype(np.float64) for i in range(3))
    face = np.cross(b - a, c - a)
    size = np.linalg.norm(face, axis=1)
    good = size > 1e-12
    face[good] /= size[good, None]
    for i, (p, q, r) in enumerate(((a, b, c), (b, c, a), (c, a, b))):
        u, v = q - p, r - p
        cosine = np.einsum("ij,ij->i", u, v) / np.maximum(np.linalg.norm(u, axis=1) * np.linalg.norm(v, axis=1), 1e-12)
        np.add.at(total, spot[corners[good, i]], face[good] * np.arccos(np.clip(cosine[good], -1.0, 1.0))[:, None])
    mean = total[spot]
    size = np.linalg.norm(mean, axis=1)
    lost = size < 0.05  # Two sides of one sheet cancel each other out.
    mean[lost] = normals[lost]
    return (mean / np.maximum(np.linalg.norm(mean, axis=1), 1e-9)[:, None]).astype(np.float32)


def add(path):
    with open(path, "rb") as f:
        data = f.read()
    head = struct.unpack("<I", data[12:16])[0]
    gltf = json.loads(data[20:20 + head])
    blob = bytearray(data[20 + head + 8:])
    count = 0
    for mesh in gltf["meshes"]:
        for part in mesh["primitives"]:
            slots = part["attributes"]
            points, normals = values(gltf, blob, slots["POSITION"]), values(gltf, blob, slots["NORMAL"])
            corners = values(gltf, blob, part["indices"]).reshape(-1, 3).astype(np.int64)
            lines = np.ones((len(points), 4), np.float32)
            lines[:, :3] = outward(points, normals, corners)
            if "TANGENT" in slots:  # A second run writes to the same place.
                view = gltf["bufferViews"][gltf["accessors"][slots["TANGENT"]]["bufferView"]]
                start = view.get("byteOffset", 0)
            else:
                blob.extend(b"\0" * (-len(blob) % 4))
                start = len(blob)
                blob.extend(b"\0" * lines.nbytes)
                gltf["bufferViews"].append({"buffer": 0, "byteOffset": start, "byteLength": lines.nbytes, "target": 34962})
                gltf["accessors"].append({"bufferView": len(gltf["bufferViews"]) - 1, "componentType": 5126, "count": len(lines), "type": "VEC4"})
                slots["TANGENT"] = len(gltf["accessors"]) - 1
            blob[start:start + lines.nbytes] = lines.tobytes()
            count += len(lines)
    gltf["buffers"][0]["byteLength"] = len(blob)
    text = json.dumps(gltf, separators=(",", ":"), ensure_ascii=False).encode("utf-8")
    text += b" " * (-len(text) % 4)
    blob.extend(b"\0" * (-len(blob) % 4))
    with open(path, "wb") as f:
        f.write(struct.pack("<4sII", b"glTF", 2, 12 + 8 + len(text) + 8 + len(blob)))
        f.write(struct.pack("<I4s", len(text), b"JSON") + text)
        f.write(struct.pack("<I4s", len(blob), b"BIN\0") + blob)
    return count


if __name__ == "__main__":
    for name in sys.argv[1:] or sorted(glob.glob(os.path.join(MODELS, "champ_*.glb"))):
        print(os.path.basename(name), add(name), "corners")
