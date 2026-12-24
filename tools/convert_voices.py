"""Turns voice messages into lines for the heroes. Needs ffmpeg.

    python tools/convert_voices.py <hero> <moment> <file>     one message
    python tools/convert_voices.py <folder>                   every file with a name like "amit kill.ogg"

Any sound or video file will do, also the .ogg, .opus and .m4a messages of WhatsApp. The lines land in voices/<hero>/ and
reach the others in the next lobby. Friends at a computer do not need this: the game records too (menu > VOICES).
"""
import re
import subprocess
import sys
import time
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
HEROES = re.search(r"const IDS.*?\[(.*?)\]\n", (ROOT / "core/champions/ChampionDB.gd").read_text("utf-8")).group(1)
HEROES = re.findall(r'&"(\w+)"', HEROES)
MOMENTS = re.findall(r'^\t"(\w+)": \[', (ROOT / "autoload/Voices.gd").read_text("utf-8"), re.M)
# Quiet edges are cut at both ends (the second time backwards), then everybody gets the same loudness.
TRIM = "silenceremove=start_periods=1:start_silence=0.05:start_threshold=-40dB,areverse"
CLEAN = f"highpass=f=80,{TRIM},{TRIM},atrim=duration=6,loudnorm=I=-16:TP=-1.5"


def convert(hero, moment, source):
    if hero not in HEROES or moment not in MOMENTS:
        sys.exit(f"Unknown hero or moment: {hero} {moment}\nHeroes: {' '.join(HEROES)}\nMoments: {' '.join(MOMENTS)}")
    target = ROOT / "voices" / hero / f"{moment}.{int(time.time())}.wav"
    target.parent.mkdir(parents=True, exist_ok=True)
    subprocess.run(["ffmpeg", "-y", "-v", "error", "-i", str(source), "-vn", "-ac", "1", "-af", CLEAN, "-ar", "24000", str(target)], check=True)
    print(f"{hero} {moment}: {target.stat().st_size / 48000:.1f} s")


if len(sys.argv) == 4:
    convert(sys.argv[1].lower(), sys.argv[2].lower(), Path(sys.argv[3]))
elif len(sys.argv) == 2 and Path(sys.argv[1]).is_dir():
    for path in sorted(Path(sys.argv[1]).iterdir()):
        words = re.split(r"[\s_-]+", path.stem.lower())
        if len(words) >= 2 and words[0] in HEROES and words[1] in MOMENTS:
            convert(words[0], words[1], path)
else:
    sys.exit(__doc__)
