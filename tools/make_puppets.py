"""Cuts a painting into a puppet of flat parts, the way an animator does it, for ui/common/LivingPainting.gd.

Usage: python tools/make_puppets.py <folder with the edits> [names...]          cuts, packs and writes everything
       python tools/make_puppets.py <folder with the edits> --moves [names...]  only the numbers of tools/puppets.py changed

A part only ever turns and slides as a whole in the game, so nothing can stretch. For every painting the folder holds
  <name>_parts.jpg   the same picture as flat colours, one colour for every part (more maps: <name>_parts2.jpg ...)
  <name>_plate.jpg   the same place without the characters
  <name>_blink.jpg   the same picture with closed eyes (may be missing)
and tools/puppets.py says which colour is which part, what it hangs on and how it moves. Written into assets/SplashArts:
  <name>_back.webp   what is behind the puppet
  <name>_parts.webp  all parts, premultiplied, each one continued a little under whatever lies in front of it
  <name>_lids.webp   the closed eyes
  <name>_glow.webp   red: aurora, green: magic that flows behind the puppet, blue: fire, alpha: magic on the puppet
  <name>_rig.json    where every part belongs and how it moves
"""
import json
import os
import sys

import cv2
import numpy as np
from PIL import Image

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, HERE)
from puppets import COLOURS, PUPPETS  # noqa: E402

ART = os.path.join(HERE, "..", "assets", "SplashArts")
RIM = 40        # How far every painting is continued beyond its edge.
UNDER = 26      # How far a part goes on under the parts in front of it, in pixels of a 1344 wide painting.
GAP = 10        # Between two parts in the packed picture.
MOVES = ("sway", "shift", "seconds", "phase", "near", "rare", "cheer", "waves", "blinks", "burns")


def read(path):
    return cv2.imdecode(np.fromfile(path, np.uint8), cv2.IMREAD_COLOR)


def disc(r):
    return cv2.getStructuringElement(cv2.MORPH_ELLIPSE, (2 * r + 1, 2 * r + 1))


def guided(guide, mask, r=5, eps=2e-4):
    """Lets the edge of a mask follow the edges of the painting (He et al., colour guided filter)."""
    box = lambda x: cv2.blur(x, (2 * r + 1, 2 * r + 1))
    mean_i, mean_p = box(guide), box(mask)
    cov = box(guide * mask[..., None]) - mean_i * mean_p[..., None]
    var = np.empty(guide.shape[:2] + (3, 3), np.float32)
    for i in range(3):
        for j in range(3):
            var[..., i, j] = box(guide[..., i] * guide[..., j]) - mean_i[..., i] * mean_i[..., j]
    a = np.linalg.solve(var + eps * np.eye(3, dtype=np.float32), cov[..., None])[..., 0]
    b = mean_p - (a * mean_i).sum(-1)
    return np.clip((box(a) * guide).sum(-1) + box(b), 0, 1)


def spread(colour, sure):
    """Continues the sure colours over everything else, smoothly, from near to far."""
    out, weight = colour * sure[..., None], sure.astype(np.float32)
    levels = [(out, weight)]
    while min(levels[-1][1].shape) > 2:
        levels.append(tuple(cv2.pyrDown(x) for x in levels[-1]))
    far = levels[-1][0] / np.maximum(levels[-1][1], 1e-6)[..., None]
    for c, w in reversed(levels[:-1]):
        far = cv2.pyrUp(far, dstsize=(w.shape[1], w.shape[0]))
        near = np.clip(w * 4, 0, 1)[..., None]
        far = c / np.maximum(w, 1e-6)[..., None] * near + far * (1 - near)
    return far


class Puppet:
    def __init__(self, name, source):
        self.name, self.rig = name, PUPPETS[name]
        self.art = read(os.path.join(ART, name + "_splash.jpg"))
        self.size = self.art.shape[1], self.art.shape[0]
        self.unit = self.size[0] / 1344.0
        # The painting goes on a little beyond its edge, for the parts that reach it and turn.
        self.rim = round(RIM * self.unit)
        self.art = cv2.copyMakeBorder(self.art, *[self.rim] * 4, cv2.BORDER_REPLICATE)
        self.h, self.w = self.art.shape[:2]
        self.guide = self.art.astype(np.float32) / 255
        self.labels = []
        for i in range(1, 9):
            path = os.path.join(source, "%s_parts%s.jpg" % (name, "" if i == 1 else i))
            if os.path.exists(path):
                self.labels.append(self.classes(read(path)))
        self.parts = {p["name"]: p for p in self.rig["parts"]}
        self.order = [p["name"] for p in self.rig["parts"] if not p.get("on")]
        self.order = [n for root in self.order for n in self.family(root)]

    def family(self, name):
        """Everything that hangs on a part, in the order in which the game draws it."""
        kids = [p["name"] for p in self.rig["parts"] if p.get("on") == name]
        behind = [n for k in kids if self.parts[k].get("behind") for n in self.family(k)]
        return behind + [name] + [n for k in kids if not self.parts[k].get("behind") for n in self.family(k)]

    def classes(self, plan):
        plan = cv2.resize(plan, ((self.w - 2 * self.rim) * 2, (self.h - 2 * self.rim) * 2), interpolation=cv2.INTER_CUBIC)
        plan = cv2.copyMakeBorder(plan, *[self.rim * 2] * 4, cv2.BORDER_REPLICATE).astype(np.int32)
        names = list(COLOURS)
        far = np.stack([((plan - np.array(COLOURS[n][::-1])) ** 2).sum(-1) for n in names])
        best = far.argmin(0)
        # Between two colours lies a line of mixed ones, which may look like a third: it goes to the nearest clean colour.
        clean = np.zeros(best.shape, np.uint8)
        for i in range(len(names)):
            spots = cv2.morphologyEx(((best == i) & (far[i] < 9000)).astype(np.uint8), cv2.MORPH_OPEN, np.ones((3, 3), np.uint8))
            count, which, facts, _ = cv2.connectedComponentsWithStats(spots, connectivity=8)
            clean |= (np.r_[0, facts[1:, cv2.CC_STAT_AREA] > 60].astype(np.uint8))[which]
        _, nearest = cv2.distanceTransformWithLabels(1 - clean, cv2.DIST_L2, 5, labelType=cv2.DIST_LABEL_PIXEL)
        table = np.zeros(nearest.max() + 1, np.int32)
        table[nearest[clean > 0]] = best[clean > 0]
        best = table[nearest]
        # Maps come with small stairs along their edges.
        most, smooth = np.zeros(best.shape, np.float32), np.zeros(best.shape, np.int32)
        for i in np.unique(best):
            here = cv2.GaussianBlur((best == i).astype(np.float32), (0, 0), 2.4 * self.unit)
            smooth[here > most] = i
            most = np.maximum(most, here)
        return {n: cv2.resize((smooth == i).astype(np.float32), (self.w, self.h), interpolation=cv2.INTER_AREA) for i, n in enumerate(names)}

    def polygon(self, points):
        out = np.zeros((self.h, self.w), np.uint8)
        cv2.fillPoly(out, [np.round((np.array(points, np.float32) * self.unit + self.rim) * 8).astype(np.int32)], 255, cv2.LINE_AA, 3)
        return out.astype(np.float32) / 255

    def cut(self):
        """The visible piece of every part."""
        self.masks = {}
        for part in self.rig["parts"]:
            mask = np.zeros((self.h, self.w), np.float32)
            for colour in part.get("colours", []):
                plan, _, colour = colour.rpartition(":")
                mask = np.maximum(mask, self.labels[int(plan or 1) - 1][colour])
            if "inside" in part:
                mask = np.minimum(mask, self.polygon(part["inside"])) if part.get("colours") else self.polygon(part["inside"])
            for hole in part.get("fill", []):  # Where the map says that nobody is there, but he is.
                mask = np.maximum(mask, np.minimum(self.polygon(hole), self.labels[0]["black"]))
            for more in part.get("add", []):
                mask = np.maximum(mask, self.polygon(more))
            for less in part.get("cut", []):
                mask = np.minimum(mask, 1 - self.polygon(less))
            self.masks[part["name"]] = mask
        for part in self.rig["parts"]:  # What was cut out of another part is no longer in it.
            if part.get("from"):
                mine, rest = self.masks[part["name"]], np.minimum(self.masks[part["from"]], 1 - self.masks[part["name"]])
                # Two maps never agree to the pixel: the thin seam that is left around the part belongs to it as well.
                thick = cv2.dilate(cv2.morphologyEx(rest, cv2.MORPH_OPEN, disc(round(4 * self.unit))), disc(1))
                seam = np.where(cv2.dilate(mine, disc(round(8 * self.unit))) > .5, np.clip(rest - thick, 0, 1), 0)
                self.masks[part["name"]] = np.maximum(mine, seam)
                self.masks[part["from"]] = rest - seam
        self.shave()
        self.outlines()

    def shave(self):
        """Where a map is a little too wide, the sky around a figure would move with it: that is taken off, from outside."""
        body = (np.max([self.masks[n] for n in self.order], axis=0) > .5).astype(np.uint8)
        far_out = (cv2.dilate(body, disc(round(3 * self.unit))) == 0).astype(np.float32)
        deep = (cv2.erode(body, disc(round(9 * self.unit))) > 0).astype(np.float32)
        sky, flesh = spread(self.guide, far_out), spread(self.guide, deep)
        soft = cv2.GaussianBlur(self.guide, (0, 0), .8 * self.unit)
        near, far = np.linalg.norm(soft - sky, axis=-1), np.linalg.norm(soft - flesh, axis=-1)
        alike = ((near < .12) & (far > near + .10)).astype(np.uint8)
        off = 1 - body
        for _ in range(round(8 * self.unit)):
            off |= cv2.dilate(off, disc(1)) & alike
        off = cv2.morphologyEx(off, cv2.MORPH_OPEN, disc(1)) & body
        self.shaved = off.mean()
        for name in self.order:
            self.masks[name] = np.where(off > 0, 0, self.masks[name])

    def outlines(self):
        """The dark line around a figure goes with it, not with whatever lies behind it."""
        grey = cv2.GaussianBlur(self.guide @ np.array([.114, .587, .299], np.float32), (0, 0), .5 * self.unit)
        line = cv2.morphologyEx(grey, cv2.MORPH_CLOSE, disc(round(3 * self.unit))) - grey > .07
        # Thin gaps between two parts, which no map gives to anybody, go to the nearest one.
        owner = np.zeros((self.h, self.w), np.int32)
        for i, name in enumerate(self.order):
            owner[self.masks[name] > .5] = i + 1
        body = (owner > 0).astype(np.uint8)
        gaps = (cv2.morphologyEx(body, cv2.MORPH_CLOSE, disc(round(1.6 * self.unit))) > 0) & (body == 0)
        _, nearest = cv2.distanceTransformWithLabels(1 - body, cv2.DIST_L2, 5, labelType=cv2.DIST_LABEL_PIXEL)
        table = np.zeros(nearest.max() + 1, np.int32)
        table[nearest[body > 0]] = owner[body > 0]
        for i, name in enumerate(self.order):
            self.masks[name] = np.where(gaps & (table[nearest] == i + 1), 1, self.masks[name])
        taken = np.zeros((self.h, self.w), bool)
        for name in reversed(self.order):
            solid = self.masks[name] > .5
            free = line & ~solid & ~taken
            grown = solid
            for _ in range(round(2.6 * self.unit)):
                grown = grown | ((cv2.dilate(grown.astype(np.uint8), disc(1)) > 0) & free)
            grown = cv2.morphologyEx(grown.astype(np.uint8), cv2.MORPH_CLOSE, disc(1)) > 0
            mine = np.maximum(self.masks[name], (grown & ~taken).astype(np.float32))
            taken |= mine > .5
            for other in self.order[:self.order.index(name)]:
                self.masks[other] = np.where(mine > .5, 0, self.masks[other])
            self.masks[name] = mine

    def layer(self, name):
        """Premultiplied picture of one part, with its hidden rim. Works only around the part."""
        ys, xs = np.where(self.masks[name] > .5)
        if not len(ys):
            raise SystemExit("%s: nothing is cut out for %s" % (self.name, name))
        wide = round(70 * self.unit)
        window = np.s_[max(0, ys.min() - wide):ys.max() + wide, max(0, xs.min() - wide):xs.max() + wide]
        out = np.zeros((self.h, self.w, 4), np.float32)
        out[window] = self.piece(name, window)
        return out

    def piece(self, name, window):
        part, mask, guide = self.parts[name], self.masks[name][window], self.guide[window]
        front = np.zeros_like(mask)
        for other in self.order[self.order.index(name) + 1:]:
            front = np.maximum(front, self.masks[other][window])
        solid = mask > .5
        covered = (front > .02) & ~solid
        reach = max(2, round(part.get("under", UNDER) * self.unit))
        away = cv2.distanceTransform((~solid).astype(np.uint8), cv2.DIST_L2, 5)
        # Not close to the outline of what covers it, or it would peep out there as soon as that moves.
        inside = cv2.distanceTransform((solid | (front > .5)).astype(np.uint8), cv2.DIST_L2, 5)
        rim = covered & (away < reach) & (inside > np.minimum(away * .9, 12 * self.unit) - 1)
        whole = (solid | rim).astype(np.float32)
        alpha = guided(guide, whole, max(2, round(part.get("soft", 4) * self.unit)))
        alpha = np.clip((alpha - .12) / .76, 0, 1)
        limit = cv2.dilate(whole, disc(max(1, round(1.4 * self.unit))))
        core = cv2.erode(whole, disc(max(1, round(3 * self.unit))))
        alpha = np.maximum(np.minimum(alpha, limit), core)
        alpha = cv2.GaussianBlur(alpha, (0, 0), .55 * self.unit)  # No stairs.
        alpha = np.where(cv2.dilate(covered.astype(np.uint8), disc(1)) > 0, np.where(rim | solid, np.clip((reach - away) / (reach * .3), 0, 1), 0), alpha)
        # The painting's own colours up to the edge, except where the place behind it shines through there already: that
        # is what looks more like the outside than like the inside, and is not a dark line.
        shape = solid.astype(np.uint8)
        inner = (cv2.erode(shape, disc(max(1, round(2.2 * self.unit)))) > 0).astype(np.float32)
        outer = (cv2.dilate(shape, disc(max(1, round(2.2 * self.unit)))) == 0).astype(np.float32)
        inner = np.where((inner < .5) & solid & (cv2.distanceTransform((inner < .5).astype(np.uint8), cv2.DIST_L2, 5) > 3.2 * self.unit), 1, inner)  # Thin things.
        within, beyond = spread(guide, inner), spread(guide, outer)
        grey = np.array([.114, .587, .299], np.float32)
        dark = np.minimum(within @ grey, beyond @ grey) - guide @ grey
        near, far = np.linalg.norm(guide - beyond, axis=-1), np.linalg.norm(guide - within, axis=-1)
        foreign = np.clip((far - near - .06) / .16, 0, 1) * np.clip(1 - dark / .05, 0, 1) * (cv2.dilate(front, disc(3)) < .5)
        foreign *= cv2.distanceTransform(shape, cv2.DIST_L2, 5) < 1.5 * self.unit
        foreign = cv2.GaussianBlur(foreign.astype(np.float32), (0, 0), .8 * self.unit)[..., None]
        colour = guide * (1 - foreign) + within * foreign
        # Just outside, where it fades, the edge goes on; further away and under other parts everything flows on softly.
        gone, nearest = cv2.distanceTransformWithLabels(1 - shape, cv2.DIST_L2, 5, labelType=cv2.DIST_LABEL_PIXEL)
        edge = np.zeros((nearest.max() + 1, 3), np.float32)
        edge[nearest[solid]] = colour[solid]
        flow = np.clip((gone - 2 * self.unit) / (3 * self.unit), 0, 1)[..., None]
        colour = np.where(solid[..., None], colour, cv2.GaussianBlur(edge[nearest], (0, 0), .6 * self.unit) * (1 - flow) + within * flow)
        out = np.dstack([colour * alpha[..., None], alpha])
        if "aura" in part:  # Light around it: only added, never covering.
            *tint, size, strength = part["aura"]
            light = cv2.GaussianBlur(cv2.dilate(alpha, disc(round(size * .3 * self.unit))), (0, 0), size * .5 * self.unit) * strength * (1 - alpha) * (1 - cv2.dilate(front, disc(3)))
            out[..., :3] += np.array(tint[::-1], np.float32) / 255 * light[..., None]
        return np.clip(out, 0, 1)

    def backdrop(self, plate):
        """The empty place in the light of the painting: its soft tones are those of the painting around the figures."""
        plate = cv2.resize(plate, self.size, interpolation=cv2.INTER_AREA if plate.shape[1] > self.size[0] else cv2.INTER_CUBIC).astype(np.float32) / 255
        rim = self.rim
        body = np.max([self.masks[n] for n in self.order], axis=0)[rim:-rim, rim:-rim]
        free = (cv2.dilate(body, disc(round(9 * self.unit))) < .02).astype(np.float32)
        small = (self.size[0] // 8, self.size[1] // 8)
        art, own, free = (cv2.resize(x, small, interpolation=cv2.INTER_AREA) for x in (self.guide[rim:-rim, rim:-rim], plate, free))
        soft = lambda x: cv2.GaussianBlur(x, (0, 0), 7) + .02 * cv2.GaussianBlur(x, (0, 0), 30)
        shift = soft((art - own) * free[..., None]) / (soft(free)[..., None] + 1e-4)
        return np.clip(plate + cv2.resize(shift, self.size, interpolation=cv2.INTER_CUBIC), 0, 1)

    def pack(self, layers):
        """Puts all parts side by side."""
        boxes = {}
        for name, picture in layers.items():
            ys, xs = np.where(picture.max(-1) > .004)
            boxes[name] = (max(0, xs.min() - 1), max(0, ys.min() - 1), min(self.w, xs.max() + 2), min(self.h, ys.max() + 2))
        best = None
        for wide in range(1024, 4097, 128):
            x = y = row = 0
            spots, right = {}, 0
            for name in sorted(boxes, key=lambda n: boxes[n][1] - boxes[n][3]):
                w, h = boxes[name][2] - boxes[name][0], boxes[name][3] - boxes[name][1]
                if x + w > wide:
                    x, y, row = 0, y + row + GAP, 0
                if w > wide:
                    break
                spots[name] = (x, y)
                x, row, right = x + w + GAP, max(row, h), max(right, x + w)
            else:
                size = (right, y + row)
                if max(size) <= 4096 and (best is None or size[0] * size[1] < best[0][0] * best[0][1]):
                    best = (size, spots)
        (w, h), spots = best
        sheet = np.zeros((h, w, 4), np.float32)
        for name, (x, y) in spots.items():
            x0, y0, x1, y1 = boxes[name]
            sheet[y:y + y1 - y0, x:x + x1 - x0] = layers[name][y0:y1, x0:x1]
        return sheet, boxes, spots

    def write_rig(self, boxes=None, spots=None):
        path = os.path.join(ART, self.name + "_rig.json")
        old = {} if boxes else {p["name"]: p for p in json.load(open(path, encoding="utf-8"))["parts"]}
        parts = []
        for part in self.rig["parts"]:
            name = part["name"]
            out = {"name": name, "who": part.get("who", ""), "on": part.get("on", ""), "behind": bool(part.get("behind")), "pivot": part["pivot"]}
            if boxes:
                x0, y0, x1, y1 = boxes[name]
                out["from"] = [int(v) for v in (*spots[name], x1 - x0, y1 - y0)]
                out["at"] = [round((x0 - self.rim) / self.unit, 2), round((y0 - self.rim) / self.unit, 2)]
            else:
                out["from"], out["at"] = old[name]["from"], old[name]["at"]
            out.update({k: part[k] for k in MOVES if k in part})
            parts.append(out)
        rig = {"size": [1344, round(self.size[1] / self.unit, 2)], "unit": self.unit, "back": self.rig.get("back", -0.4), "parts": parts,
               "people": self.rig.get("people", []), "sparks": self.rig.get("sparks", [])}
        with open(path, "w", encoding="utf-8", newline="\n") as f:
            f.write(json.dumps(rig, indent=1).replace("\n   ", " ").replace("\n  }", " }"))


def ellipse(shape, spot, soft=.25):
    h, w = shape
    y, x = np.mgrid[0:h, 0:w].astype(np.float32)
    d = np.sqrt(((x / w - spot[0]) / spot[2]) ** 2 + ((y / h - spot[1]) / spot[3]) ** 2)
    return np.clip((1.0 - d) / soft, 0, 1)


def coloured(picture, rules):
    """Where a small picture has one of the colours: (hue from, to, least saturation, least brightness, ellipses x y rx ry or None)."""
    hsv = cv2.cvtColor(picture.astype(np.float32) / 255, cv2.COLOR_BGR2HSV)
    out = np.zeros(hsv.shape[:2], np.float32)
    for low, high, colour, light, spots in rules:
        hit = (hsv[..., 0] >= low) & (hsv[..., 0] <= high) & (hsv[..., 1] >= colour) & (hsv[..., 2] >= light)
        out = np.maximum(out, hit * (np.max([ellipse(out.shape, s) for s in spots], axis=0) if spots else 1.0))
    return np.clip(cv2.GaussianBlur(out, (0, 0), 2.2) * 1.35, 0, 1)


def make_glow(name, art, plate):
    rig, size = PUPPETS[name], (640, 360)
    art, plate = (cv2.resize(x, size, interpolation=cv2.INTER_AREA) for x in (art, plate))
    b, g, r = (plate.astype(np.float32) / 255).transpose(2, 0, 1)
    low = rig.get("sky", .42)
    height = np.clip((low + .08 - np.linspace(0, 1, size[1])) / .16, 0, 1)[:, None]
    aurora = cv2.GaussianBlur(np.clip((np.maximum(g, b * .62) - r - .02) / .20, 0, 1) * height, (0, 0), 3)
    fire = np.maximum(coloured(art, rig.get("fire", [])), coloured(plate, rig.get("fire", [])))
    out = np.dstack([fire, coloured(plate, rig.get("magic", [])), aurora, coloured(art, rig.get("magic", []))])
    save(os.path.join(ART, name + "_glow.webp"), out, 90)


def align(edit, art):
    """The edit moves by a hair at most: finds that and takes it back."""
    grey = [cv2.cvtColor(x, cv2.COLOR_BGR2GRAY).astype(np.float32) for x in (art, edit)]
    try:
        way = cv2.findTransformECC(grey[0], grey[1], np.eye(2, 3, dtype=np.float32), cv2.MOTION_AFFINE, (3, 60, 1e-5), None, 5)[1]
    except cv2.error:
        return edit
    return cv2.warpAffine(edit, way, (art.shape[1], art.shape[0]), flags=cv2.INTER_LANCZOS4 | cv2.WARP_INVERSE_MAP, borderMode=cv2.BORDER_REPLICATE)


def make_lids(name, art, source):
    """Only the closed eyes, everything else is clear. eyes: middle and reach of every pair, as parts of the painting."""
    path = os.path.join(source, name + "_blink.jpg")
    h, w = art.shape[:2]
    out = np.zeros((h, w, 4), np.float32)
    if os.path.exists(path):
        edit = read(path)
        x, y, wide, tall = (round(v * w) for v in PUPPETS[name].get("faces", (0, 0, 1, h / w)))  # The piece that was edited.
        shut = art.copy()
        shut[y:y + tall, x:x + wide] = align(cv2.resize(edit, (wide, tall), interpolation=cv2.INTER_LANCZOS4), art[y:y + tall, x:x + wide])
        shut = shut.astype(np.float32)
        cover = np.zeros((h, w), np.float32)
        for spot in PUPPETS[name]["eyes"]:
            x0, x1 = int((spot[0] - spot[2] * 1.3) * w), int((spot[0] + spot[2] * 1.3) * w)
            y0, y1 = int((spot[1] - spot[3] * 1.3) * h), int((spot[1] + spot[3] * 1.3) * h)
            area = ellipse((h, w), spot, .35)
            rim = ((area > .02) & (area < .5))[y0:y1, x0:x1]  # The skin around the eyes keeps the colour of the painting.
            shut[y0:y1, x0:x1] += np.median((art[y0:y1, x0:x1].astype(np.float32) - shut[y0:y1, x0:x1])[rim], axis=0)
            cover = np.maximum(cover, area)
        out = np.dstack([np.clip(shut / 255, 0, 1) * cover[..., None], cover])
    else:
        print(name, "has no closed eyes yet")
    save(os.path.join(ART, name + "_lids.webp"), out, 95)


def save(path, rgba, quality):
    rgba = np.clip(rgba * 255 + .5, 0, 255).astype(np.uint8)
    picture = Image.fromarray(cv2.cvtColor(rgba, cv2.COLOR_BGRA2RGBA if rgba.shape[2] == 4 else cv2.COLOR_BGR2RGB))
    picture.save(path, quality=quality, method=6, exact=True)


def make(name, source, only_moves):
    puppet = Puppet(name, source)
    if only_moves:
        puppet.write_rig()
        return
    art = read(os.path.join(ART, name + "_splash.jpg"))
    puppet.cut()
    layers = {n: puppet.layer(n) for n in puppet.order}
    sheet, boxes, spots = puppet.pack(layers)
    save(os.path.join(ART, name + "_parts.webp"), sheet, 95)
    plate = read(os.path.join(source, name + "_plate.jpg"))
    back = puppet.backdrop(plate)
    save(os.path.join(ART, name + "_back.webp"), back, 97)
    make_glow(name, art, (back * 255).astype(np.uint8))
    make_lids(name, art, source)
    puppet.write_rig(boxes, spots)
    print(name, "%d parts, sheet %dx%d, %.2f%% shaved" % (len(layers), sheet.shape[1], sheet.shape[0], puppet.shaved * 100))


def main():
    names = [a for a in sys.argv[2:] if not a.startswith("--")] or list(PUPPETS)
    for name in names:
        make(name, sys.argv[1], "--moves" in sys.argv)


if __name__ == "__main__":
    main()
