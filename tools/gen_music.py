"""Composes and renders the music of the game. Every sound is synthesised here, so there is nothing to license.

usage: python tools/gen_music.py [menu battle_calm battle_fight battle_peril victory defeat triumph]

One theme (a rising fifth, then three steps down) runs through all pieces. The three battle pieces have the same length and
harmony: the game plays them together and fades the last two in when the fight gets hot. Needs numpy, scipy and ffmpeg.
"""
import subprocess
import sys
from pathlib import Path

import numpy as np
from scipy.ndimage import minimum_filter1d, uniform_filter1d
from scipy.signal import fftconvolve

SR = 44100
OUT = Path(__file__).resolve().parent.parent / "assets" / "audio"
TAU = 2 * np.pi
rng = np.random.default_rng(11)


# --- Building blocks ---------------------------------------------------------------------------------------------------

def hz(m):
    return 440.0 * 2 ** ((m - 69) / 12)


def ramp(t, a, b):
    x = np.clip((t - a) / (b - a), 0, 1)
    return x * x * (3 - 2 * x)


def wobble(n, rate):
    """Slow random movement around zero."""
    k = max(4, int(n / SR * rate) + 3)
    return np.interp(np.arange(n), np.linspace(0, n, k), rng.normal(0, 1, k))


def shaped_noise(n, gain):
    """Noise whose spectrum follows gain(frequency); it repeats without a seam after n samples."""
    s = np.fft.rfft(rng.normal(size=n)) * gain(np.fft.rfftfreq(n, 1 / SR))
    y = np.fft.irfft(s, n)
    return y / (np.std(y) + 1e-9)


def band(lo, hi):
    return lambda f: 1 / (1 + (lo / np.maximum(f, 1)) ** 4) / (1 + (f / hi) ** 4)


def low(f, cut, order=2):
    return 1 / np.sqrt(1 + (f / cut) ** (2 * order))


def peaks(f, spec):
    return sum(a / (1 + ((f - c) / w) ** 2) for c, w, a in spec)


# Instruments: the amplitude of harmonic k at frequency f in soft and in loud playing, the colour and amount of the noise of bow
# or breath, how far below the note it starts (cents), and how much brighter the first moment is.
BODY = [(290, 120, .7), (480, 160, .5), (1150, 400, .45), (2700, 900, .5)]
STRINGS = (lambda f, k: low(f, 900) / k * (.6 + peaks(f, BODY)), lambda f, k: low(f, 3600) / k * (.6 + peaks(f, BODY)), band(1700, 7500), .06, 0, .1)
OOH = [(330, 90, 1), (780, 120, .34), (2500, 300, .05)]
AAH = [(700, 130, 1), (1170, 160, .62), (2750, 260, .24), (3450, 320, .14)]
CHOIR = (lambda f, k: (peaks(f, OOH) + .02) / k ** .7 * low(f, 5000), lambda f, k: (peaks(f, AAH) + .03) / k ** .6 * low(f, 7000),
         lambda f: peaks(f, [(1100, 500, .6), (3200, 1200, 1)]) * low(f, 8000), .055, 22, .05)
HORN = (lambda f, k: low(f, 520) / k ** 1.1 * (.5 + peaks(f, [(420, 200, 1)])), lambda f, k: low(f, 2100) / k ** .75 * (.5 + peaks(f, [(450, 260, 1)])),
        band(400, 2600), .035, 34, .22)
BRASS = (lambda f, k: low(f, 420) / k, lambda f, k: low(f, 2200, 1.5) / k ** .68 * (.6 + peaks(f, [(600, 300, .6), (1400, 500, .4)])),
         band(500, 3200), .035, 32, .16)
BOWED = (lambda f, k: low(f, 500) / k ** .7 * (.4 + peaks(f, BODY)), lambda f, k: low(f, 1900) / k ** .5 * (.3 + peaks(f, [(420, 90, 1), (900, 160, .9), (1750, 300, .6)])),
         band(900, 5000), .10, 0, .1)


def table(f, shape, size=2048):
    k = np.arange(1, max(2, min(size // 2 - 1, int(15000 / f)) + 1))
    s = np.zeros(size // 2 + 1, complex)
    s[k] = shape(k * f, k) * np.exp(1j * rng.uniform(0, TAU, len(k)))
    w = np.fft.irfft(s)
    return np.append(w, w[0]) / np.sqrt(np.mean(w ** 2))


def players(m, dur, shapes, vel=.7, voices=6, detune=8.0, vib=(5.2, 10.0), attack=.4, release=1.0, swell=0.0, spread=.02, width=.8, short=0.0):
    """A group playing one note, in stereo. `swell` leans the loudness to the end, `short` makes a struck note of that length."""
    f, n = hz(m), int((dur + release) * SR)
    t = np.arange(n) / SR
    env = ramp(t, 0, attack) * (1 - ramp(t, dur, dur + release))
    if short:
        env = np.minimum(t / attack, 1) * np.exp(-np.maximum(t - attack, 0) / short) * (1 - ramp(t, dur, dur + release))
    if swell:
        env *= (1 - swell) + swell * np.clip(t / dur, 0, 1) ** 1.6
    soft, loud, hiss, air, scoop, punch = shapes
    bright = np.clip(vel * env * 1.15 + punch * vel * np.exp(-t / .07), 0, 1)
    dark, clear = table(f, soft), table(f, loud)
    breath = env * air * (1 + 2.5 * np.exp(-t / .04)) * np.sqrt(voices)
    out = np.stack([shaped_noise(n, hiss) * breath, shaped_noise(n, hiss) * breath])
    for v in range(voices):
        cents = rng.normal(0, detune) + 3.5 * wobble(n, 2.0) - scoop * rng.uniform(.5, 1.3) * np.exp(-t / .04)
        cents = cents + vib[1] * np.sin(TAU * vib[0] * rng.uniform(.88, 1.12) * t + rng.uniform(0, TAU)) * np.clip((t - .2) / .7, 0, 1)
        phase = (rng.uniform() + np.cumsum(f * 2 ** (cents / 1200)) / SR) % 1 * 2048
        i = phase.astype(np.int64)
        r = phase - i
        wave = (dark[i] * (1 - r) + dark[i + 1] * r) * (1 - bright) + (clear[i] * (1 - r) + clear[i + 1] * r) * bright
        wave *= env * (1 + .06 * wobble(n, 3.0))
        late = int(rng.uniform(0, spread) * SR)
        wave = np.concatenate([np.zeros(late), wave[:n - late]])
        a = ((v / max(voices - 1, 1) - .5) * width + .5) * np.pi / 2
        out[0] += wave * np.cos(a)
        out[1] += wave * np.sin(a)
    return out * vel / np.sqrt(voices)


def pluck(m, vel=.7, dur=3.6):
    """A string of a kantele."""
    f, t = hz(m), np.arange(int(dur * SR)) / SR
    y = np.zeros(len(t))
    for k in range(1, max(2, min(26, int(11000 / f)))):
        a = np.sin(k * np.pi * .21) / k ** (1.55 - .5 * vel)
        y += a * np.sin(TAU * f * k * np.sqrt(1 + .00025 * k * k) * t + rng.uniform(0, .4)) * np.exp(-t * (1.0 + .42 * k) * (f / 330) ** .4)
    return y * np.minimum(t / .0015, 1) * vel


def bell(m, vel=.7, dur=5.0):
    f, t = hz(m), np.arange(int(dur * SR)) / SR
    y = np.zeros(len(t))
    for r, a, d in ((1, 1, 1.9), (2.003, .5, 1.3), (2.98, .32, .9), (4.21, .2, .55), (5.43, .11, .35), (6.79, .07, .2)):
        y += a * (np.sin(TAU * f * r * 1.0008 * t) + np.sin(TAU * f * r * .9992 * t + 1)) * np.exp(-t / d)
    return y * np.minimum(t / .003, 1) * vel * (1 - ramp(t, dur - .5, dur))


def drum(f0, vel=.8, size=1.0, stick=.3):
    """A big skin: the pitch falls as it is struck, harder strokes are brighter."""
    f0 *= 2 ** (rng.normal(0, .25) / 12)
    t = np.arange(int(2.6 * size * SR)) / SR
    phase = TAU * np.cumsum(f0 * (1 + .85 * vel * np.exp(-t / .017) + .10 * np.exp(-t / .11))) / SR
    y = np.zeros(len(t))
    for r, a, d in ((1, 1, .60), (1.59, .46, .30), (2.14, .32, .22), (2.65, .2, .16), (3.16, .14, .11), (4.15, .09, .07)):
        y += a * (vel ** (.6 * (r - 1))) * np.sin(phase * r + rng.uniform(0, .6)) * np.exp(-t / (d * size))
    y = np.tanh(1.5 * y)
    skin = shaped_noise(len(t), band(160, 1000)) * np.exp(-t / (.045 * size)) * .30
    click = shaped_noise(len(t), band(1700, 6500)) * np.exp(-t / .006) * stick * vel
    return (y + skin + click) * vel * np.minimum(t / .0008, 1)


def metal(vel=.6, f0=430.0):
    t = np.arange(int(2.0 * SR)) / SR
    y = sum(a * np.sin(TAU * f0 * r * t + rng.uniform(0, 6)) * np.exp(-t / d)
            for r, a, d in ((1, .7, .5), (1.47, .6, .42), (2.09, .8, .36), (2.56, .5, .25), (3.39, .45, .18), (4.3, .3, .12), (5.7, .25, .08)))
    return y * vel * np.minimum(t / .0006, 1)


def cymbal(rise, fall, vel=.6):
    """Swells for `rise` seconds (0 is a crash) and dies away."""
    n = int((rise + fall * 3) * SR)
    t = np.arange(n) / SR
    env = (np.clip(t / rise, 0, 1) ** 3.2 if rise else np.minimum(t / .002, 1)) * np.exp(-np.maximum(t - rise, 0) / fall)
    hiss = np.stack([shaped_noise(n, band(3200, 11000)), shaped_noise(n, band(3200, 11000))])
    ring = sum(np.sin(TAU * f * t + rng.uniform(0, 6)) for f in rng.uniform(2400, 8200, 26)) / 9
    return (hiss * .7 + ring) * env * vel


# --- Mixing ------------------------------------------------------------------------------------------------------------

class Piece:
    def __init__(self, seconds, loop, tail=9.0):
        self.n, self.loop = int(round(seconds * SR)), loop
        self.size = self.n + int(tail * SR)
        self.buses = {}

    def add(self, bus, at, y, gain=1.0, pan=0.0, loose=.006):
        x = self.buses.setdefault(bus, np.zeros((2, self.size)))
        if y.ndim == 1:
            a = (pan + 1) * np.pi / 4
            y = np.stack([y * np.cos(a), y * np.sin(a)])
        i = max(0, int((at + rng.normal(0, loose)) * SR))
        m = min(y.shape[1], self.size - i)
        if m > 0:
            x[:, i:i + m] += y[:, :m] * gain

    def render(self, name, levels, lufs, hall_seconds=3.0):
        """levels: bus -> (loudness in dB, reverb send 0..1)."""
        dry, wet = np.zeros((2, self.size)), np.zeros((2, self.size))
        for bus, (db, send) in levels.items():
            x = self.buses[bus] * 10 ** ((db - loudest(self.buses[bus])) / 20)
            dry += x * (1 - .45 * send)
            wet += x * send
        room = hall(hall_seconds)
        wet = np.stack([fftconvolve(wet[c], room[c]) for c in (0, 1)])
        mix = wet
        mix[:, :self.size] += dry
        if self.loop:  # Whatever rings on after the end belongs to the beginning.
            pad = -mix.shape[1] % self.n
            mix = np.pad(mix, ((0, 0), (0, pad))).reshape(2, -1, self.n).sum(1)
        else:
            mix = mix[:, :self.size]
            mix *= 1 - ramp(np.arange(self.size) / SR, self.size / SR - 2.5, self.size / SR)
        # Clean bottom, bass in the middle.
        s = np.fft.rfft(mix)
        f = np.fft.rfftfreq(mix.shape[1], 1 / SR)
        s *= f ** 4 / (f ** 4 + 30.0 ** 4)
        side = (s[0] - s[1]) / 2 * (f ** 4 / (f ** 4 + 130.0 ** 4))
        mid = (s[0] + s[1]) / 2
        mix = np.fft.irfft(np.stack([mid + side, mid - side]), mix.shape[1])
        for _ in range(2):
            mix = limit(mix * 10 ** ((lufs - integrated(mix)) / 20), self.loop)
        path = OUT / ("" if name == "triumph" else "music") / (name + ".ogg")  # The fanfare is a sound effect.
        path.parent.mkdir(exist_ok=True)
        subprocess.run(["ffmpeg", "-y", "-v", "error", "-f", "f32le", "-ar", str(SR), "-ac", "2", "-i", "-", "-c:a", "libvorbis", "-q:a", "4",
                        "-map_metadata", "-1", str(path)], input=mix.T.astype("<f4").tobytes(), check=True)
        print("%-13s %6.1f s  %5.1f LUFS  peak %.2f  %4d KB" % (name, mix.shape[1] / SR, integrated(mix), np.abs(mix).max(), path.stat().st_size // 1024))


def power(x):
    """Mean square in windows of 0.4 s, weighted like the ear hears it."""
    s = np.fft.rfft(x)
    f = np.fft.rfftfreq(x.shape[1], 1 / SR)
    s *= f ** 2 / (f ** 2 + 38.0 ** 2) * (1 + .585 / (1 + (1500 / np.maximum(f, 1)) ** 4))
    c = np.cumsum((np.fft.irfft(s, x.shape[1]) ** 2).sum(0))[::SR // 10]
    return np.maximum((c[4:] - c[:-4]) / (.4 * SR), 1e-12)


def loudest(x):
    return 10 * np.log10(np.percentile(power(x), 93)) - .69


def integrated(x):
    p = power(x)
    p = p[p > 1e-7]
    return 10 * np.log10(p[p > p.mean() * .1].mean()) - .69


def hall(seconds):
    n = int(seconds * 1.25 * SR)
    t = np.arange(n) / SR
    f = np.fft.rfftfreq(n, 1 / SR)
    out = np.zeros((2, n))
    for c in (0, 1):
        s = np.fft.rfft(rng.normal(size=n))
        for lo, hi, rt in ((90, 300, 1.0), (300, 1100, 1.0), (1100, 3200, .74), (3200, 7500, .42), (7500, 13000, .22)):
            out[c] += np.fft.irfft(s * band(lo, hi)(f), n) * 10 ** (-3 * t / (seconds * rt))
        out[c] *= ramp(t, 0, .035)
        for _ in range(9):
            i = int(rng.uniform(.011, .085) * SR)
            out[c, i] += rng.choice((-1, 1)) * rng.uniform(3, 8)
    out = np.pad(out, ((0, 0), (int(.022 * SR), 0)))
    return out / np.sqrt((out ** 2).sum(1).mean())


def limit(x, loop, ceiling=.82):
    y = np.concatenate([x, x, x], 1) if loop else x
    gain = np.minimum(1, ceiling / np.maximum(np.abs(y).max(0), 1e-9))
    w = int(.09 * SR)
    gain = uniform_filter1d(uniform_filter1d(minimum_filter1d(gain, w), w // 2), w // 2)
    y = y * gain
    return y[:, x.shape[1]:2 * x.shape[1]] if loop else y


# --- Pieces ------------------------------------------------------------------------------------------------------------

def melody(piece, bus, notes, at, beat, make, up=0, gain=1.0):
    for m, start, length in notes:
        piece.add(bus, at + start * beat, make(m + up, length * beat), gain)


def menu():
    """A frozen hall at night: kantele and bells, then a lone horn with the theme, then the choir takes it up."""
    beat = 60 / 72
    p = Piece(128 * beat, True)
    chords = [  # bass, voices, melody over eight beats
        (38, [50, 57, 62, 65], [(62, 0, 2), (69, 2, 2), (67, 4, 1), (65, 5, 1), (64, 6, 2)]),
        (34, [50, 58, 62, 65], [(62, 0, 3), (60, 3, 1), (62, 4, 4)]),
        (41, [48, 57, 60, 65], [(65, 0, 2), (72, 2, 2), (70, 4, 1), (69, 5, 1), (67, 6, 2)]),
        (36, [48, 55, 60, 64], [(64, 0, 3), (62, 3, 1), (64, 4, 4)]),
        (38, [50, 57, 62, 65], [(62, 0, 2), (69, 2, 2), (67, 4, 1), (65, 5, 1), (64, 6, 2)]),
        (34, [50, 58, 62, 65], [(62, 0, 3), (60, 3, 1), (58, 4, 4)]),
        (31, [50, 55, 58, 62], [(58, 0, 2), (62, 2, 2), (67, 4, 3), (65, 7, 1)]),
        (33, [52, 57, 61, 64], [(64, 0, 4), (62, 4, 2), (61, 6, 2)]),
        (29, [53, 57, 60, 65], [(69, 0, 3), (70, 3, 1), (72, 4, 4)]),
        (36, [52, 55, 60, 67], [(67, 0, 3), (69, 3, 1), (70, 4, 2), (67, 6, 2)]),
        (38, [53, 57, 62, 69], [(69, 0, 3), (67, 3, 1), (65, 4, 4)]),
        (34, [53, 58, 62, 70], [(62, 0, 2), (65, 2, 2), (70, 4, 2), (69, 6, 2)]),
        (31, [55, 58, 62, 70], [(67, 0, 3), (69, 3, 1), (70, 4, 2), (74, 6, 2)]),
        (29, [53, 57, 62, 69], [(69, 0, 4), (65, 4, 2), (67, 6, 2)]),
        (34, [53, 58, 62, 65], [(65, 0, 3), (64, 3, 1), (62, 4, 4)]),
        (36, [52, 55, 60, 64], [(60, 0, 2), (62, 2, 2), (64, 4, 4)]),
    ]
    for c, (bass, voices, tune) in enumerate(chords):
        at, part = c * 8 * beat, c // 4
        force = (.34, .42, .66, .72 if c < 15 else .5)[part]
        for m in voices:
            p.add("pad", at, players(m, 8 * beat, STRINGS, force, attack=1.5, release=1.9), loose=.02)
        p.add("bass", at, players(bass, 8 * beat, STRINGS, .45 + .2 * (part > 1), voices=4, detune=5, attack=.9, release=1.6, width=.3))
        p.add("bass", at, players(bass + 12, 8 * beat, BOWED, .3 + .2 * (part > 1), voices=3, detune=6, attack=1.2, release=1.6, width=.4), .5)
        # Kantele: broken chords in quavers that breathe.
        tones = [voices[0], voices[1], voices[2], voices[3], voices[1] + 12, voices[3], voices[2], voices[1]]
        for q in range(16):
            if part < 2 or q % 2 == 0:
                hit = (.62 if q % 8 == 0 else .42 + .1 * (q % 4 == 2)) * (.85 if part == 1 else 1) * rng.uniform(.85, 1.1)
                p.add("kantele", at + q * beat / 2, pluck(tones[q % 8] + 12 * (q >= 8 and q % 8 == 4), hit), pan=.45 * np.sin(q * .8 + c), loose=.009)
        # Bells: the theme in fragments at first, single stars later.
        stars = tune[:2] if part == 0 else [tune[-1]]
        for m, start, _ in stars:
            p.add("bells", at + start * beat, bell(m + 24 if m < 66 else m + 12, .6), pan=rng.uniform(-.6, .6))
        if part == 1:
            melody(p, "horn", tune, at, beat, lambda m, d: players(m - 12, d * .96, HORN, .62, voices=3, detune=3.5, vib=(4.9, 6), attack=.11, release=.5, width=.25))
        if part >= 1:
            low_voice = [m for m in voices[:3]]
            for m in low_voice:
                p.add("choir", at, players(m, 8 * beat, CHOIR, .22 if part == 1 else .5, voices=8, detune=10, vib=(5.3, 24), attack=.9, release=1.5, spread=.07), .8)
        if part >= 2:
            melody(p, "choir", tune, at, beat, lambda m, d: players(m, d, CHOIR, .82, voices=10, detune=10, vib=(5.4, 27), attack=.22, release=.8, spread=.06), 0, 1.35)
            melody(p, "pad", tune, at, beat, lambda m, d: players(m, d, STRINGS, .7, attack=.25, release=.8), 12, .8)
            melody(p, "horn", tune, at, beat, lambda m, d: players(m - 12, d, HORN, .8, voices=4, detune=4, vib=(4.9, 6), attack=.12, release=.5, width=.4))
        # A heart under the ice, then real drums.
        p.add("drums", at, drum(52, (.35, .42, .8, .85)[part]))
        if part >= 2:
            for s, v in ((3, .42), (4, .66), (7, .4), (7.5, .5)):
                p.add("drums", at + s * beat, drum(58, v))
        if c in (7, 11, 15):
            for i in range(10 if c != 15 else 0):
                p.add("drums", at + (5.5 + i * .25) * beat, drum(62, .25 + .05 * i))
            p.add("air", at + 8 * beat - 3.0, cymbal(3.0, 1.1, .5 if c != 15 else .25))
    t = np.arange(p.n) / SR
    loops = np.sin(TAU * t * 5 / t[-1]) * .5 + np.sin(TAU * t * 13 / t[-1] + 1) * .3
    p.add("wind", 0, np.stack([shaped_noise(p.n, band(260, 900)) * (1.1 + loops), shaped_noise(p.n, band(260, 900)) * (1.1 - loops)]), loose=0)
    p.render("menu", {"pad": (-23, .5), "bass": (-25, .2), "kantele": (-25, .55), "bells": (-31, .8), "horn": (-23.5, .6), "choir": (-22.5, .65),
                      "drums": (-24, .5), "air": (-36, .5), "wind": (-46, .2)}, -17.5, 3.6)


BATTLE_BEAT = .6
BATTLE = [(38, 3), (38, 3), (34, 4), (36, 4), (38, 3), (41, 4), (43, 3), (45, 4), (38, 3), (38, 3), (34, 4), (43, 3), (41, 4), (36, 4), (34, 4), (45, 4)]
STEP = BATTLE_BEAT / 4


def battle_piece():
    return Piece(len(BATTLE) * 8 * BATTLE_BEAT, True)


def hits(p, bus, at, pattern, make, scale=1.0):
    """pattern: one character for each semiquaver, 1 (soft) to 9 (hard)."""
    for i, ch in enumerate(pattern):
        if ch != ".":
            p.add(bus, at + i * STEP, make(int(ch) / 9 * scale), pan=rng.uniform(-.25, .25), loose=.004)


def battle_calm():
    """Always there: low strings that walk, a drone, and drums far away."""
    p = battle_piece()
    for c, (root, third) in enumerate(BATTLE):
        at = c * 8 * BATTLE_BEAT
        steps = [0, 0, 7, 0, 12, 7, 12 + third, 7, 0, 0, 7, 12, 0, 7, 12 + third, 12]
        for q, s in enumerate(steps):
            v = (.72 if q % 8 in (0, 3, 6) else .45) * rng.uniform(.9, 1.08)
            p.add("walk", at + q * BATTLE_BEAT / 2, players(root + s, .3, STRINGS, v, voices=4, detune=6, vib=(5, 0), attack=.011, release=.16, short=.15, width=.6), loose=.007)
        p.add("drone", at, players(root, 8 * BATTLE_BEAT, BOWED, .5, voices=4, detune=7, attack=.8, release=1.3, width=.5))
        p.add("drone", at, players(root + 7, 8 * BATTLE_BEAT, BOWED, .35, voices=3, detune=7, attack=1.1, release=1.3, width=.7), .6)
        for m in (root + 12 + third, root + 19, root + 24):
            p.add("pad", at, players(m, 8 * BATTLE_BEAT, STRINGS, .34 + .1 * (c >= 8), attack=1.3, release=1.6))
        hits(p, "drums", at, "7.....4...5.....6.....4...5.3.4." if c % 2 else "7.....4...5.....6.....4...3.....", lambda v: drum(56, v, stick=.12))
        hits(p, "shake", at, "3.2.4.2.3.2.4.2." * 2, lambda v: shaped_noise(int(.12 * SR), band(4200, 9500)) * np.exp(-np.arange(int(.12 * SR)) / SR / .022) * v)
        if c % 4 == 0:
            p.add("bells", at, bell(root + 36, .5), pan=-.4)
            p.add("bells", at + 2 * BATTLE_BEAT, bell(root + 43, .4), pan=.4)
    p.render("battle_calm", {"walk": (-23, .34), "drone": (-27, .3), "pad": (-26, .5), "drums": (-25, .5), "shake": (-41, .25), "bells": (-35, .8)}, -20.5, 2.6)


def battle_fight():
    """Comes in when champions meet: war drums, low brass and iron."""
    p = battle_piece()
    first = "9..5..7.8.5.6.5." + "9..5..7.8.6.7777"
    second = "9..5..7.8.5.6.5." + "9.7.9.7.98989999"
    for c, (root, third) in enumerate(BATTLE):
        at = c * 8 * BATTLE_BEAT
        hits(p, "big", at, second if c % 4 == 3 else first, lambda v: drum(50, v, 1.15))
        hits(p, "mid", at, ("..3.5.3...3.5.33" * 2) if c % 4 != 3 else "..3.5.3...3.5.33" + "5566556677778899", lambda v: drum(104, v, .5, .4), .8)
        hits(p, "iron", at, "....5.......6..." * 2, lambda v: metal(v))
        crest = .62 + .16 * (c % 4 == 3) + .1 * (c >= 8)
        for m, g in ((root, 1), (root + 7, .7), (root + 12, .8)):
            p.add("brass", at, players(m, 7.6 * BATTLE_BEAT, BRASS, crest, voices=4, detune=5, vib=(5, 3), attack=.25, release=.35, swell=.7, width=.7), g)
        if c >= 8:
            for s in (0, 3, 6, 8, 11, 14):
                for m in (root + 12, root + 12 + third, root + 19):
                    p.add("stab", at + (16 + s) * STEP, players(m, .2, BRASS, .8 if s in (0, 8) else .6, voices=4, detune=5, vib=(5, 0), attack=.014, release=.14, short=.17, width=.8), loose=.006)
        if c % 8 == 7:
            p.add("air", at + 8 * BATTLE_BEAT - 2.4, cymbal(2.4, .9, .5))
    p.render("battle_fight", {"big": (-20, .42), "mid": (-26, .4), "iron": (-36, .5), "brass": (-24, .45), "stab": (-26, .45), "air": (-34, .5)}, -18.5, 2.4)


def battle_peril():
    """Comes in when a base is about to fall: the choir sings the theme over trembling strings."""
    p = battle_piece()
    line = [[(69, 0, 8)], [(69, 0, 4), (67, 4, 1), (65, 5, 1), (64, 6, 2)], [(65, 0, 8)], [(67, 0, 4), (64, 4, 4)],
            [(62, 0, 2), (69, 2, 2), (67, 4, 1), (65, 5, 1), (64, 6, 2)], [(69, 0, 4), (72, 4, 4)], [(70, 0, 6), (69, 6, 2)], [(69, 0, 4), (73, 4, 4)],
            [(74, 0, 8)], [(74, 0, 4), (72, 4, 4)], [(70, 0, 8)], [(70, 0, 4), (67, 4, 4)],
            [(65, 0, 2), (72, 2, 2), (70, 4, 1), (69, 5, 1), (67, 6, 2)], [(67, 0, 4), (64, 4, 4)], [(65, 0, 4), (70, 4, 4)], [(69, 0, 4), (73, 4, 4)]]
    n = int(9.4 * BATTLE_BEAT * SR)
    shiver = .55 + .45 * np.abs(np.sin(np.pi * np.arange(n) / SR / STEP * 1.0))
    for c, (root, third) in enumerate(BATTLE):
        at = c * 8 * BATTLE_BEAT
        for m in (root + 24, root + 24 + third, root + 31):
            y = players(m, 8 * BATTLE_BEAT, STRINGS, .66, attack=.3, release=.6)
            p.add("tremble", at, y * shiver[:y.shape[1]])
        for m in (root + 12, root + 12 + third, root + 19):
            p.add("choir", at, players(m, 8 * BATTLE_BEAT, CHOIR, .55, voices=8, detune=10, vib=(5.3, 24), attack=.4, release=.8, spread=.06), .6)
        melody(p, "choir", line[c], at, BATTLE_BEAT, lambda m, d: players(m, d, CHOIR, .9, voices=10, detune=10, vib=(5.5, 28), attack=.12, release=.5, spread=.05), 0, 1.3)
        melody(p, "horn", line[c], at, BATTLE_BEAT, lambda m, d: players(m - 12, d, HORN, .85, voices=4, detune=4, vib=(5, 5), attack=.08, release=.35, width=.5))
        hits(p, "pulse", at, "6.6.6.6.6.6.6.6." * 2, lambda v: drum(76, v, .55, .2))
        if c % 4 == 0:
            p.add("air", at, cymbal(0, 1.5, .5))
    p.render("battle_peril", {"tremble": (-27, .45), "choir": (-22, .6), "horn": (-25, .5), "pulse": (-28, .35), "air": (-34, .5)}, -19.5, 3.0)


def victory():
    """The theme in major, and home through the back door: B flat, C, D."""
    beat = 60 / 88
    p = Piece(8 * 4 * beat, False, 5.5)
    bars = [(38, [50, 57, 62, 66], [(62, 0, 2), (69, 2, 2)]), (43, [50, 55, 59, 67], [(67, 0, 1), (66, 1, 1), (64, 2, 2)]),
            (35, [54, 59, 62, 66], [(66, 0, 2), (74, 2, 2)]), (33, [52, 57, 61, 69], [(73, 0, 1), (71, 1, 1), (69, 2, 2)]),
            (34, [53, 58, 62, 70], [(70, 0, 2), (74, 2, 2)]), (36, [55, 60, 64, 72], [(72, 0, 2), (76, 2, 2)]),
            (38, [57, 62, 66, 74], [(78, 0, 8)]), (38, [57, 62, 66, 74], [])]
    for b, (bass, voices, tune) in enumerate(bars):
        at = b * 4 * beat
        last = b == 6
        hold = 8.6 * beat if last else 4 * beat
        if b < 7:
            for m in voices:
                p.add("pad", at, players(m, hold, STRINGS, .8, attack=.12, release=.8 if not last else 2.6))
                p.add("choir", at, players(m, hold, CHOIR, .78, voices=8, detune=10, vib=(5.4, 26), attack=.16, release=.7 if not last else 2.4, spread=.05))
                p.add("brass", at, players(m - 12, hold, BRASS, .74, voices=4, detune=5, vib=(5, 4), attack=.05, release=.4 if not last else 1.6, width=.8))
            p.add("bass", at, players(bass, hold, BRASS, .7, voices=4, detune=5, attack=.05, release=.5, width=.3))
            p.add("bass", at, players(bass, hold, STRINGS, .8, voices=4, detune=5, attack=.05, release=.5, width=.3))
        melody(p, "tune", tune, at, beat, lambda m, d: players(m - 12, d, HORN, .95, voices=5, detune=4, vib=(5, 7), attack=.045, release=.4, width=.6))
        melody(p, "tune", tune, at, beat, lambda m, d: players(m, d, BRASS, .72, voices=4, detune=4, vib=(5.2, 7), attack=.04, release=.35, width=.5), 0, .6)
        melody(p, "bells", tune, at, beat, lambda m, d: bell(m + 12, .7))
        for s, v in (((0, .95), (1.5, .5), (2, .8), (3, .5), (3.5, .6)) if b < 6 else ((0, 1.0),)):
            p.add("drums", at + s * beat, drum(50, v, 1.2), loose=.004)
        if b == 6:
            for i in range(30):
                p.add("drums", at + (1 + i * .22) * beat, drum(58, .22 + .022 * i, .8), loose=.004)
            p.add("drums", at + 8 * beat, drum(46, 1.0, 1.5), 1.3, loose=0)
            p.add("air", at + 8 * beat, cymbal(0, 2.0, .8))
        if b in (0, 4, 6):
            p.add("air", at, cymbal(0, 1.6, .7))
        if b in (3, 5):
            p.add("air", at + 4 * beat - 2.0, cymbal(2.0, .4, .5))
    p.render("victory", {"pad": (-24, .5), "choir": (-22, .6), "brass": (-23.5, .45), "bass": (-23, .2), "tune": (-18.5, .5), "bells": (-31, .7),
                         "drums": (-19, .45), "air": (-29, .5)}, -15.0, 3.2)


def defeat():
    """The same theme upside down, alone in the snow."""
    beat = 1.0
    p = Piece(20 * beat, False, 6.0)
    bars = [(38, [50, 53, 57], [(62, 0, 2), (57, 2, 2)]), (34, [50, 53, 58], [(58, 0, 1), (57, 1, 1), (55, 2, 2)]), (31, [50, 55, 58], [(58, 0, 2), (55, 2, 2)]),
            (33, [49, 52, 57], [(57, 0, 3), (61, 3, 1)]), (38, [50, 53, 57], [(62, 0, 4.5)])]
    for b, (bass, voices, tune) in enumerate(bars):
        at = b * 4 * beat
        hold = 5.0 if b == 4 else 4.0
        for m in voices:
            p.add("pad", at, players(m, hold, STRINGS, .42, attack=.8, release=1.6))
            p.add("choir", at, players(m, hold, CHOIR, .2, voices=8, detune=10, vib=(5.0, 22), attack=.8, release=1.6, spread=.07))
        p.add("bass", at, players(bass, hold, BOWED, .5, voices=4, detune=6, attack=.5, release=1.6, width=.4))
        melody(p, "horn", tune, at, beat, lambda m, d: players(m, d * .97, HORN, .66, voices=1, detune=2, vib=(4.8, 11), attack=.13, release=.6, width=0))
        p.add("drums", at, drum(46, .62 if b % 2 == 0 else .4, 1.4), loose=0)
        if b % 2 == 0:
            p.add("bells", at, bell(50, .7, 6.0), loose=0)
    p.render("defeat", {"pad": (-24, .5), "choir": (-25, .6), "bass": (-26, .3), "horn": (-20, .55), "drums": (-23, .5), "bells": (-28, .6)}, -17.5, 4.0)


def triumph():
    """Three chords for the big moments of a fight. Fits over the battle music."""
    p = Piece(2.5, False, 2.2)
    for at, dur, bass, voices in ((0, .2, 34, [53, 58, 62, 70]), (.24, .2, 36, [55, 60, 64, 72]), (.48, 1.7, 38, [57, 62, 66, 74])):
        end = 1.2 if dur > 1 else .12
        for m in voices:
            p.add("brass", at, players(m - 12, dur, BRASS, .92, voices=4, detune=5, vib=(5, 4), attack=.018, release=end, width=.8), loose=.003)
            p.add("horn", at, players(m, dur, HORN, .95, voices=3, detune=4, vib=(5, 5), attack=.02, release=end, width=.7), loose=.003)
            p.add("choir", at, players(m, dur, CHOIR, .95, voices=8, detune=10, vib=(5.4, 24), attack=.03, release=end, spread=.02), loose=.003)
        p.add("bass", at, players(bass, dur, BRASS, .85, voices=4, detune=5, attack=.02, release=end, width=.3), loose=0)
        p.add("drums", at, drum(48, 1.0 if dur > 1 else .75, 1.2), loose=0)
    p.add("air", .48, cymbal(0, 1.0, .7), loose=0)
    p.render("triumph", {"brass": (-23, .45), "horn": (-20, .5), "choir": (-20, .6), "bass": (-22, .2), "drums": (-17, .45), "air": (-27, .5)}, -14.5, 2.8)


PIECES = {f.__name__: f for f in (menu, battle_calm, battle_fight, battle_peril, victory, defeat, triumph)}

if __name__ == "__main__":
    for piece in sys.argv[1:] or PIECES:
        PIECES[piece]()
