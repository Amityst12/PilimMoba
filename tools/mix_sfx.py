"""Mixes the combat sounds from layers of the code-made earshot bank (MIT, github.com/Leonxlnx/earshot)
plus a synthesized tusk war horn. Run with earshot's python:
    <earshot>/.venv/Scripts/python.exe tools/mix_sfx.py [name ...]
Interface sounds and jingles still come from gen_sfx.py."""
import os, subprocess, sys, tempfile, wave
from concurrent.futures import ThreadPoolExecutor
import numpy as np

SR = 44100
OUT = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "assets", "audio")
# name: (peak, length, [(bank id, gain, start, trim)])
MIX = {
    "hit": (.80, .34, [("cut_hit/punch", 1.0, 0, .28), ("swish/zing", .30, 0, .25), ("knock/snap", .35, 0, .13)]),
    "slash": (.80, .42, [("swish/blade", 1.0, 0, .36), ("cut_hit/kick", .75, .045, .3), ("knock/wood", .25, .05, .15)]),
    "impact": (.88, 1.1, [("impact/punch", 1.0, 0, 1.1), ("whoosh_fast/heavy", .35, 0, .7), ("cut_hit/rumble", .4, .02, 1.0)]),
    "dash": (.70, .55, [("whoosh_fast/tight", 1.0, 0, .53), ("swipe/cloth", .45, .03, .5)]),
    "shoot": (.60, .30, [("swish/flick", 1.0, 0, .3), ("pro_zip/down", .45, 0, .28)]),
    "cast": (.72, .60, [("whoosh_fast/whip", .9, 0, .6), ("pro_zip/arc", .55, .02, .45)]),
    "spell": (.80, 1.2, [("whoosh_big/thump", 1.0, 0, 1.0), ("pro_shimmer/m3", .5, .05, 1.1)]),
    "heal": (.66, 1.1, [("pro_shimmer/m3", 1.0, 0, 1.1), ("mallet/up4", .55, 0, .7)]),
    "buff": (.66, .95, [("pro_shimmer/m1", .9, 0, .95), ("pro_zip/up", .45, 0, .35)]),
    "powerup": (.70, 1.0, [("mallet/flourish", 1.0, 0, .5), ("pro_shimmer/m3", .5, .06, .94)]),
    "blink": (.70, .60, [("pro_zip/up", .8, 0, .35), ("whoosh_fast/reverse", .8, 0, .6)]),
    "explosion": (.95, 2.6, [("impact/blast", 1.0, 0, 2.6), ("cut_hit/rumble", .8, .02, 1.4), ("whoosh_big/jet", .35, 0, 1.6)]),
    "death": (.85, 1.3, [("pro_sub_drop/quick", 1.0, 0, 1.0), ("cut_hit/air", .6, 0, .5), ("HORN_LOW", .45, .04, 1.2)]),
    "minion_death": (.62, .32, [("ui_pop/fall", 1.0, .02, .2), ("cut_hit/sub", .7, 0, .28), ("swish/soft", .25, 0, .3)]),
    "horn": (.70, 3.4, [("HORN", 1.0, 0, 3.4), ("whoosh_big/gust", .22, 0, 1.8)]),
}


def horn(dur, f0, seed=1, drop=0.0):
    """Mammoth-tusk war horn: three detuned reeds that open up as the breath builds."""
    rng = np.random.default_rng(seed)
    n = int(SR * dur)
    t = np.arange(n) / SR
    u = t / dur
    breath = np.interp(u, [0, .07, .25, .72, 1], [0, .55, 1, .85, 0])
    x = np.zeros(n)
    for voice, (det, amp) in enumerate([(1.0, 1.0), (1.0035, .7), (.9962, .7), (.5, .55), (1.4983, .38)]):
        wander = np.interp(t, np.arange(0, dur + .2, .2), rng.normal(0, .0016, len(np.arange(0, dur + .2, .2))))
        f = f0 * det * (1 + wander - .05 * np.exp(-t * 16) - drop * u ** 2 + .004 * np.sin(2 * np.pi * 4.6 * t) * np.clip(u * 3 - 1, 0, 1))
        ph = 2 * np.pi * np.cumsum(f) / SR + rng.random() * 6.28
        for k in range(1, 30):
            cut = 260 + 1500 * breath ** 1.6
            env = np.exp(-np.maximum(f0 * det * k - cut, 0) / (240 + 520 * breath)) / k ** .55
            env *= 1 + .8 * np.exp(-((f0 * det * k - 620) / 170) ** 2)
            x += amp * env * np.sin(ph * k + .4 * k)
    air = np.convolve(rng.normal(0, 1, n), np.hanning(24) / 12, "same")
    x = x / np.abs(x).max() + air * .05
    return np.tanh(x * breath * 1.6)


def reverb(x, wet=.18, decay=.45):
    rng = np.random.default_rng(9)
    n = int(SR * decay)
    ir = rng.normal(0, 1, n) * np.exp(-np.linspace(0, 6.5, n)); ir /= np.sqrt((ir ** 2).sum())
    size = len(x) + n
    y = np.fft.irfft(np.fft.rfft(x, size) * np.fft.rfft(ir, size), size)
    return np.concatenate([x, np.zeros(n)]) + y * wet


def read(path):
    with wave.open(path, "rb") as w:
        sr, ch, width, raw = w.getframerate(), w.getnchannels(), w.getsampwidth(), w.readframes(w.getnframes())
    b = np.frombuffer(raw, np.uint8).reshape(-1, width).astype(np.int32)
    v = sum(b[:, i] << (8 * i) for i in range(width)); v = np.where(v >= 1 << (8 * width - 1), v - (1 << (8 * width)), v)
    x = (v / float(1 << (8 * width - 1))).reshape(-1, ch).mean(1)
    if sr != SR:
        x = np.interp(np.arange(0, len(x), sr / SR), np.arange(len(x)), x)
    return x


tmp = tempfile.mkdtemp()
SYNTH = {"HORN": lambda: reverb(horn(2.5, 110, 3), .55, 1.6), "HORN_LOW": lambda: reverb(horn(.95, 92, 5, .22), .4, .9)}


def layer(name):
    if name in SYNTH:
        return SYNTH[name]()
    path = os.path.join(tmp, name.replace("/", "_") + ".wav")
    subprocess.run([sys.executable, "-m", "earshot", "sfx", "render", name, "-o", path], check=True, capture_output=True)
    return read(path)


names = [a for a in sys.argv[1:]] or list(MIX)
need = sorted({l[0] for n in names for l in MIX[n][2]})
with ThreadPoolExecutor(6) as pool:
    bank = dict(zip(need, pool.map(layer, need)))
for name in names:
    peak, length, layers = MIX[name]
    mix = np.zeros(int(SR * length))
    for src, gain, start, trim in layers:
        x = bank[src][:int(SR * trim)].copy()
        x /= np.abs(x).max() + 1e-9
        fade = min(len(x), int(SR * .03)); x[-fade:] *= np.linspace(1, 0, fade)
        a = int(SR * start); x = x[:len(mix) - a]
        mix[a:a + len(x)] += x * gain
    fade = int(SR * min(.12, length * .25)); mix[-fade:] *= np.linspace(1, 0, fade) ** 1.5
    mix = np.tanh(mix / np.abs(mix).max() * 1.35); mix *= peak / np.abs(mix).max()
    with wave.open(os.path.join(OUT, name + ".wav"), "wb") as w:
        w.setnchannels(1); w.setsampwidth(2); w.setframerate(SR)
        w.writeframes((mix * 32767).astype("<i2").tobytes())
    print("%-13s %.2fs rms %.1f dB" % (name, length, 20 * np.log10(np.sqrt((mix ** 2).mean()))))
