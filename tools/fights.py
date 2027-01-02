"""Adds up the FIGHT lines of tests/PerkTest.gd (--only=fights): python tools/fights.py <log> [<log> ...] [--of=amit]"""
import collections
import sys

rows = []
for path in [a for a in sys.argv[1:] if not a.startswith("--")]:
    for line in open(path, encoding="utf-8", errors="replace"):
        if line.startswith("FIGHT "):
            a, b, level, score, _seconds = line.split()[1:]
            rows += [(a, b, int(level), float(score)), (b, a, int(level), -float(score))]
levels = sorted({r[2] for r in rows})
mean = lambda values: sum(values) / max(1, len(values))
heroes = collections.defaultdict(list)
for r in rows:
    heroes[r[0]].append(r)
for name, own in sorted(heroes.items(), key=lambda kv: -mean([r[3] for r in kv[1]])):
    print(f"{name:9} wins {sum(r[3] > 0 for r in own):2} of {len(own):2}  average {mean([r[3] for r in own]):5.0f} |",
          "  ".join(f"{level}: {mean([r[3] for r in own if r[2] == level]):5.0f}" for level in levels))
for name in [a[5:] for a in sys.argv if a.startswith("--of=")]:
    for foe in sorted({r[1] for r in heroes[name]}):
        print(f"   {name} against {foe:9}", "  ".join(f"{r[2]}: {r[3]:5.0f}" for r in sorted(heroes[name]) if r[1] == foe))
