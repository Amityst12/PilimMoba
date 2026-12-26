"""Compares what a host and a guest wrote down in tests/MirrorProbe.gd.

    python tools/mirror.py <folder> [<folder> ...]

Two questions for every step: do both computers think the same of every unit at the same moment, and does a guest who
does something see, hear and read what a host would who does the same?"""
import collections
import json
import re
import sys

LOOSE = {"place": 0.6, "health": 12, "mana": 14, "gold": 14, "xp": 3, "back in": 1, "badges": 1.01, "walks": 0.4, "sleepy": 1, "clock": 1}


def near(a, b, much):
    if isinstance(a, list) and isinstance(b, list):
        return len(a) == len(b) and all(near(x, y, much) for x, y in zip(a, b))
    if isinstance(a, (int, float)) and isinstance(b, (int, float)) and not isinstance(a, bool):
        return abs(a - b) <= much
    return a == b


def words(texts):
    """Names, clocks and gold are never the same on two computers."""
    out = collections.Counter()
    for text in texts:
        text = re.sub(r"\[/?(?:color|b|i|img|font)[^\]]*\]", "", text)
        text = re.sub(r"\b(?:Host|Guest)\b", "ME", text)
        text = re.sub(r"\d+:\d\d", "CLOCK", text)
        text = re.sub(r"^\d+ FPS.*", "FPS", text)
        text = re.sub(r"^\d{3,4}$", "GOLD", text)  # The numbers themselves are compared with the units.
        out[text] += 1
    return out


def main():
    found = collections.defaultdict(list)
    steps = 0
    late = []
    for folder in sys.argv[1:]:
        name = re.split(r"[\\/]", folder.rstrip("\\/"))[-1]
        host, guest = (json.load(open(f"{folder}/{who}.json", encoding="utf-8")) for who in ("host", "guest"))
        names = sorted({key.split("|")[0] for key in host} | {key.split("|")[0] for key in guest})
        for step in names:
            steps += 1
            where = f"{name}/{step}"
            for mine, other in (("own", "other"), ("other", "own")):  # The same moment.
                a, b = host.get(f"{step}|{mine}"), guest.get(f"{step}|{other}")
                if step == "end" and mine == "other":
                    continue
                if not a or not b:
                    found["MISSING STEP"].append(where)
                    continue
                left = list(b.get("changes", []))
                for unit, flags, when in a.get("changes", []):
                    there = next((one for one in left if one[:2] == [unit, flags]), None)
                    if there:
                        left.remove(there)
                        late.append((there[2] - when, f"{where} {unit} {flags}"))
                turn = "the host's turn" if mine == "own" else "the guest's turn"
                for key in sorted(set(a["counts"]) | set(b["counts"])) if step != "curtain" else ():  # There the rehearsal is on.
                    left, right = a["counts"].get(key, 0), b["counts"].get(key, 0)
                    if (left == 0) != (right == 0) and not re.search("^(refused|recap)|aim_marker|over a head|sound (click|hover)$", key):  # For the player alone.
                        found[f"MOMENT only {'host' if right == 0 else 'guest'}: {key}"].append(f"{where} ({turn}) {left}/{right}")
                    elif left != right and left and right and not re.search("CPUParticles3D|Sprite3D|over a head|sound (step|pilon)", key):
                        found[f"NUMBER {key}"].append(f"{where} ({turn}) {left}/{right}")
                for unit, one in list(a["units"].items()) + list(b["units"].items()):
                    if "IS GONE" in str(one.get("looks")) + str(one.get("auras")):
                        found["A LOOK IS GONE"].append(f"{where} ({turn}): {one['looks']} {one['auras']}")
                for unit in sorted(set(a["units"]) | set(b["units"])):
                    left, right = a["units"].get(unit, {}), b["units"].get(unit, {})
                    for field in sorted(set(left) | set(right)):
                        if not near(left.get(field), right.get(field), LOOSE.get(field, 0.011)):
                            found[f"UNIT {field}"].append(f"{where} ({turn}, {left.get('hero', unit)}): host {str(left.get(field))[:150]} | guest {str(right.get(field))[:150]}")
            for view in ("own", "other"):  # The same deed. The end comes only once.
                a, b = host.get(f"{step}|{view}"), guest.get(f"{step}|{view}" if step != "end" else "end|other")
                if not a or not b or step == "curtain":
                    continue
                for key in sorted(set(a["counts"]) | set(b["counts"])):
                    left, right = a["counts"].get(key, 0), b["counts"].get(key, 0)
                    if (left == 0) != (right == 0) or max(left, right) > 2.5 * max(1, min(left, right)) and abs(left - right) > 4:
                        found[f"DEED {'only host' if right == 0 else 'only guest' if left == 0 else 'count'} {view}: {re.sub('(Host|Guest)', 'ME', key)}"].append(f"{where} {left}/{right}")
                for key in sorted(set(a["notes"]) | set(b["notes"])):
                    if a["notes"].get(key) != b["notes"].get(key) and key not in ("shop", "cards", "table"):
                        found[f"NOTE {key}"].append(f"{where}: host {a['notes'].get(key)} | guest {b['notes'].get(key)}")
                texts = [("screen", a["screen"], b["screen"])] + [(key, a["notes"].get(key, []), b["notes"].get(key, [])) for key in ("shop", "cards", "table") if key in a["notes"] or key in b["notes"]]
                for part, left, right in texts:
                    left, right = words(left), words(right)
                    for text in (left - right):
                        found[f"TEXT {part} {view}, only host"].append(f"{where}: {text[:170]!r}")
                    for text in (right - left):
                        found[f"TEXT {part} {view}, only guest"].append(f"{where}: {text[:170]!r}")
    print(f"{steps} steps in {len(sys.argv) - 1} folders, {len(found)} kinds of differences")
    if late:
        late.sort()
        print(f"{len(late)} changes of a status reached the guest after {late[len(late) // 2][0]} ms (middle), {late[len(late) * 9 // 10][0]} ms (slowest tenth), {late[-1][0]} ms (the slowest: {late[-1][1]})")
    for kind, places in sorted(found.items(), key=lambda item: (item[0].split()[0], -len(item[1]))):
        print(f"\n{kind}: {len(places)}")
        for place in places[:3]:
            print("    " + place)


if __name__ == "__main__":
    sys.stdout.reconfigure(encoding="utf-8")
    main()
