"""Mixes the heroes' own sounds from real recordings (CC0, kept in tools/sfx_src, see assets/audio/CREDITS.md) and small
synthesized parts: an electric guitar, a darbuka, a whistle, fizz, glass and thumps.
Needs numpy and soundfile:  <earshot>/.venv/Scripts/python.exe tools/pack_sfx.py [name ...]
<name>_1, <name>_2 ... are variations of one sound; Sfx.gd picks another one every time."""
import os, sys, wave
import numpy as np, soundfile as sf

SR = 44100
HERE = os.path.dirname(os.path.abspath(__file__))
SRC, OUT = os.path.join(HERE, "sfx_src"), os.path.join(HERE, "..", "assets", "audio")
rng = np.random.default_rng(7)


def tail(x, seconds=.02):
    n = min(len(x), int(SR * seconds)); x = x.copy(); x[len(x) - n:] *= np.linspace(1, 0, n) ** 1.5
    return x


def rec(name, pitch=1.0, dur=None, start=0.0, own=False):
    """A recording: silence cut off the front, played faster or slower, peak 1."""
    x, sr = sf.read(os.path.join(OUT, name + ".wav") if own else os.path.join(SRC, name + (".wav" if os.path.exists(os.path.join(SRC, name + ".wav")) else ".ogg")))
    x = x.mean(1) if x.ndim > 1 else x
    x = x[max(0, int(np.argmax(np.abs(x) > .05 * np.abs(x).max())) - 50):]
    x = np.interp(np.arange(0, len(x) - 1, sr / SR * pitch), np.arange(len(x)), x)[int(start * SR):]
    x = x[:int(dur * SR)] if dur else x
    return tail(x / (np.abs(x).max() + 1e-9), .04)


def band(x, lo, hi):
    f = np.fft.rfftfreq(len(x), 1 / SR); X = np.fft.rfft(x)
    return np.fft.irfft(X / (1 + (lo / np.maximum(f, 1)) ** 4) ** .5 / (1 + (f / hi) ** 4) ** .5, len(x))


def norm(x): return x / (np.abs(x).max() + 1e-9)
def t_of(dur): return np.arange(int(SR * dur)) / SR


def thump(f0=130, f1=42, dur=.25):
    t = t_of(dur); f = f1 + (f0 - f1) * np.exp(-t * 26)
    return tail(np.sin(2 * np.pi * np.cumsum(f) / SR) * np.exp(-t * 4.6 / dur))


def air(dur=.35, lo=300, hi=2600, top=.4):
    t = t_of(dur) / dur; env = np.where(t < top, (t / top) ** 2, ((1 - t) / (1 - top)) ** 1.7)
    return norm(band(rng.normal(0, 1, len(t)), lo, hi) * env)


def fizz(dur=.6, lo=4500, open_can=True):
    t = t_of(dur); x = band(rng.normal(0, 1, len(t)), lo, 14000)
    knots = np.arange(int(dur / .004) + 2) * .004; grains = np.interp(t, knots, rng.random(len(knots)) ** 5)
    return norm(x * (np.exp(-t * 26) * (1.2 if open_can else 0) + grains * np.exp(-t * 2.6 / dur)))


def whistle(dur=.5, f=3050):
    """A referee's whistle: two chambers slightly out of tune, a rolling ball and a lot of breath."""
    t = t_of(dur); ball = np.interp(t, np.arange(0, dur + .02, .012), rng.random(len(np.arange(0, dur + .02, .012))))
    env = np.minimum(1, np.minimum(t / .015, (dur - t) / .04)); x = 0
    for detune, g in ((1.0, 1.0), (1.028, .8), (1.061, .35)):
        x = x + g * np.sin(2 * np.pi * np.cumsum(f * detune * (1 + .012 * ball)) / SR)
    return norm((x * (.7 + .3 * ball) + .28 * band(rng.normal(0, 1, len(t)), 2200, 6500)) * env)


def pluck(freq, dur, bright=.5, keep=.996):
    """A plucked string (Karplus-Strong), one period at a time."""
    n = int(SR / freq); line = band(rng.uniform(-1, 1, n * 4), 40, 900 + 7000 * bright)[:n + 1]; out = []
    for _ in range(int(dur * SR / n) + 1):
        out.append(line[:n].copy()); nxt = keep * .5 * (line[:n] + np.roll(line[:n], 1)); line = np.append(nxt, nxt[0])
    return norm(np.concatenate(out)[:int(dur * SR)])


def guitar(notes, dur, drive=9.0, keep=.997, slide=0.0):
    """Strings -> overdriven amplifier -> speaker cabinet. slide: bends the notes up by this many semitones."""
    x = sum(pluck(f * d, dur * 1.7, .8, keep) for f in notes for d in (1.0, 1.004))
    if slide:
        u = np.linspace(0, 1, int(SR * dur)); x = np.interp(np.cumsum(2 ** (slide * np.minimum(1, u * 1.8) / 12)), np.arange(len(x)), x)
    x = np.tanh(drive * norm(x[:int(SR * dur)])); x = np.tanh(2.2 * norm(band(x, 95, 3900) + .5 * band(x, 700, 2300)))
    return tail(x * np.exp(-t_of(dur)[:len(x)] * 1.1 / dur), .08)


def dum(g=1.0): t = t_of(.34); return g * norm(np.sin(2 * np.pi * (78 * t + 1.1 * (1 - np.exp(-t * 40)))) * np.exp(-t * 11) + .3 * np.sin(2 * np.pi * 171 * t) * np.exp(-t * 24))
def tek(g=1.0): t = t_of(.12); return g * norm(sum(np.sin(2 * np.pi * f * t) for f in (870, 1390, 2260)) * np.exp(-t * 55) + 1.4 * band(rng.normal(0, 1, len(t)), 1800, 9000) * np.exp(-t * 70))


def bells(notes, dur=.9, gap=.05, wood=False):
    """Glass bells, or the wooden bars of a marimba."""
    t = t_of(dur); x = np.zeros(len(t))
    for i, f in enumerate(notes):
        a = int(i * gap * SR); u = t[:len(t) - a]
        for k, g, d in (((1, 1, 9), (3.93, .35, 26), (9.2, .08, 60)) if wood else ((1, 1, 5), (2.76, .45, 8), (5.4, .22, 14), (8.9, .08, 22))):
            if f * k < 16000: x[a:] += g * np.sin(2 * np.pi * f * k * u + i) * np.exp(-u * d)
    return tail(norm(x), .1)


def stretch(x, marks, win=.045):
    """Longer or shorter at the same pitch. marks: (second in the old sound, second in the new one). Overlapping pieces, each
    moved to where it continues the last one best."""
    n, s = int(SR * win), int(SR * .012); hop = n // 2; w = .5 - .5 * np.cos(2 * np.pi * np.arange(n) / n)
    ins, outs = np.array(marks).T; m = int(outs[-1] * SR); out, at = np.zeros(m + n), s; x = np.concatenate([np.zeros(s), x, np.zeros(3 * n + s)])
    for i in range(0, m, hop):
        goal, want = x[at + hop:at + hop + n], s + int(np.interp(i / SR, outs, ins) * SR)
        at = want - s + int(np.correlate(x[want - s:want + s + n], goal, "valid").argmax()) if i else want
        out[i:i + n] += w * x[at:at + n]
    return tail(out[:m], .03)


def shout(name, slow=1.5, low=.2):
    """A battle cry of two syllables: the vowels are drawn out, the lips stay quick, and a deeper voice shouts along."""
    parts = []
    for pitch, g in ((.97, 1.0), (.72, low)):
        x = rec(name, pitch); q = pitch / .97; n = int(.02 * SR); e = np.convolve(x ** 2, np.ones(n) / n, "same"); a, b = int(len(x) * .22), int(len(x) * .7)
        lips, end = (a + int(e[a:b].argmin())) / SR, len(x) / SR; ins = [0, lips - .03 / q, lips + .07 / q, end - .09 / q, end]
        parts.append(g * stretch(x, list(zip(ins, np.concatenate([[0], np.cumsum(np.diff(ins) * q * [1 + (slow - 1) * .6, 1, slow, 1])])))))
    n = min(map(len, parts)); x = norm(sum(y[:n] for y in parts)); x = norm(x + .5 * norm(band(x, 1500, 6000)))
    return norm(np.tanh(1.5 * x))


def loud(x):
    y = band(x, 110, 9000); n = int(SR * .06); y = np.pad(y, (0, max(0, n - len(y))))
    return 10 * np.log10(np.convolve(y ** 2, np.ones(n) / n, "valid").max() + 1e-12)


def mix(like, layers, dur, verb=0.0, decay=.5, db=0.0):
    """layers: (sound, gain, start). The result is as loud as the older sound `like`, plus db."""
    x = np.zeros(int(SR * dur))
    for y, gain, at in layers:
        a = int(SR * at); y = y[:max(0, len(x) - a)]; x[a:a + len(y)] += gain * y
    if verb:
        n = int(SR * decay); ir = rng.normal(0, 1, n) * np.exp(-np.linspace(0, 6.5, n)); ir = band(ir, 200, 6000); ir /= np.sqrt((ir ** 2).sum()); size = len(x) + n
        x = x + verb * np.fft.irfft(np.fft.rfft(x, size) * np.fft.rfft(ir, size), size)[:len(x)]
    x = tail(x, min(.15, dur * .3)); goal = loud(norm(sf.read(os.path.join(OUT, like + ".wav"))[0]) * np.abs(sf.read(os.path.join(OUT, like + ".wav"))[0]).max()) + db
    for _ in range(4): x = .93 * np.tanh(x * 10 ** ((goal - loud(x)) / 20) / .93)
    return x


E2, G2, A2, B2, E3 = 82.4, 98.0, 110.0, 123.5, 164.8
power = lambda f: [f, f * 1.5, f * 2]
M = {}
for i, p in enumerate((.94, 1.03, 1.12)):
    k = i + 1; kick = thump(150 + 12 * i, 48, .2)
    M[f"erez_hit_{k}"] = lambda p=p, k=k, d=kick: mix("slash", [(rec(f"blade_0{k}", .92 * p), 1.0, 0), (rec("knifeSlice", p, .4), .6, 0), (rec("hammer_01", 1.25 * p, .3), .2, .03), (d, .4, .04)], .42)
    M[f"edgy_hit_{k}"] = lambda p=p, k=k, d=kick: mix("slash", [(rec(f"blade_0{1 + k % 3}", 1.12 * p), 1.0, 0), (rec("knifeSlice2", 1.1 * p, .4), .6, 0), (rec(f"glass_hit_0{1 + k % 2}", p, .3), .3, .05), (d, .28, .04)], .42)
    M[f"rogo_hit_{k}"] = lambda p=p, k=k: mix("slash", [(rec("metal_hit_03", .82 * p, .4), .7, 0), (rec("rock_hit_01", p, .3), .55, .01), (thump(115 * p, 36, .32), 1.0, 0)], .46, db=1.5)
    M[f"amit_hit_{k}"] = lambda p=p: mix("hit", [(tek(), .6, 0), (thump(170 * p, 60, .16), .8, 0), (air(.16, 2500, 9000, .1), .3, 0)], .24)
    M[f"yakir_hit_{k}"] = lambda p=p, k=k: mix("hit", [(rec(f"metalPot{k}", 1.35 * p, .2), .55, 0), (thump(150 * p, 55, .18), .8, 0), (fizz(.25), .3, .03)], .32)
    M[f"stephen_hit_{k}"] = lambda p=p: mix("hit", [(bells([659 * p], .3), .3, 0), (thump(150 * p, 55, .2), .8, 0), (air(.2, 700, 5000, .12), .5, 0)], .3)
    M[f"nissim_hit_{k}"] = lambda p=p, k=k: mix("hit", [(rec(f"bookPlace{k}", 1.1, .25), .9, 0), (thump(140 * p, 55, .18), .8, 0)], .28)
    for h, extra in (("erez", None), ("edgy", None), ("rogo", None)):
        M[f"{h}_swing_{k}"] = lambda k=k, h=h: mix("shoot", [(rec("swing" + ("" if k == 1 else str(k)), .62 if h == "rogo" else .9, .3), .8, 0), (air(.26, 250 if h == "rogo" else 600, 1800 if h == "rogo" else 3800), .7, 0)], .3)
    M[f"yakir_swing_{k}"] = lambda k=k: mix("shoot", [(rec("swing3", 1.0, .2), .7, 0), (rec("bubble" + ("" if k == 1 else str(k)), 1.3, .25), .5, .02)], .3)
    M[f"nissim_swing_{k}"] = lambda k=k: mix("shoot", [(rec(f"bookFlip{k}", 1.25, .25), .8, 0), (air(.2, 700, 4200), .5, 0)], .28)
    M[f"stephen_swing_{k}"] = lambda k=k: mix("shoot", [(bells([[659.3], [830.6], [987.8]][k - 1], .3, wood=True), .5, 0), (air(.24, 700, 4500), .8, 0)], .32)
    M[f"impact_{k}"] = lambda p=p, k=k: mix("impact", [(rec("impact", p, own=True), 1.0, 0), (rec(f"rock_breaking_0{k}", p, .9), .45, .02)], 1.1)
    M[f"gold_{k}"] = lambda p=p: mix("gold", [(rec("handleCoins", 1.25 * p, .3), .9, 0), (bells([1975 * p], .25), .22, .02)], .32)
for i, f in enumerate((329.6, 392.0, 440.0, 493.9, 587.3)):  # Every shot is another note of a scale that always fits.
    M[f"amit_swing_{i + 1}"] = lambda f=f: mix("shoot", [(guitar([f / 2, f * .75], .26, 9.0, .985), 1.0, 0), (tek(), .15, 0)], .28)
    M[f"minion_hit_{i + 1}"] = lambda i=i: mix("hit", [(band(rec(f"hit_{i + 1:02d}", .9, .22), 90, 2600), .9, 0), (thump(150, 60, .14), .6, 0)], .24, db=-2)
for i, n in enumerate((0, 2, 4, 5, 6, 8)):
    M[f"step_{i + 1}"] = lambda n=n: mix("hit", [(band(rec(f"footstep0{n}", 1.0, .28), 130, 7000), 1.0, 0)], .28)
M |= {
    "amit_q": lambda: mix("spell", [(guitar(power(E2), 1.15), 1.0, 0), (thump(120, 45, .3), .5, 0), (air(.5, 1500, 8000, .1), .22, 0)], 1.2, .25, .7),
    "amit_w": lambda: mix("cast", [(guitar([A2 * 2, A2 * 3], .5, 7, slide=7), .9, 0), (rec("cloth2", 1.2, .3), .5, 0), (tek(), .4, 0), (tek(), .4, .16)], .62, .2),
    "amit_e": lambda: mix("spell", [(dum(), 1.0, 0), (tek(), .7, .13), (tek(.8), .7, .39), (dum(), 1.0, .52), (tek(), .7, .78), (pluck(E3, .5), .5, 0), (pluck(174.6, .4), .45, .26), (pluck(207.7, .5), .5, .52)], 1.1, .2),
    "amit_r": lambda: mix("spell", [(guitar(power(E2), .34), 1, 0), (guitar(power(G2), .34), 1, .3), (guitar(power(A2), 1.6), 1, .6), (dum(), .9, 0), (dum(), .9, .3), (dum(), 1.1, .6), (air(1.4, 3500, 14000, .03), .4, .6)], 2.4, .35, 1.1, 2),
    "edgy_q": lambda: mix("cast", [(rec("swing2", .8, .3), .7, 0), (rec("glass_hit_01", .9, .4), .5, .1), (bells([1318, 1760, 2093], .5, .04), .5, .05)], .7, .2),
    "edgy_w": lambda: mix("spell", [(bells([1046, 1318, 1568, 1976, 2637], .95, .06), .9, 0), (air(.6, 2500, 9000), .25, 0)], 1.0, .3, .8),
    "edgy_e": lambda: mix("spell", [(rec("glass_breaking_01", 1.0), .9, .05), (rec("glass_falling_04", 1.1), .5, .25), (rec("cloth1", 1.2, .5), .5, 0), (thump(140, 50, .25), .6, .05)], .95, .2),
    "edgy_r": lambda: mix("spell", [(rec("glass_breaking_03", .7), .8, 0), (bells([523, 784, 1046, 1568, 2093, 3136], 1.7, .07), .8, .05), (thump(90, 34, .6), 1.0, 0)], 1.9, .4, 1.2, 1.5),
    "erez_q": lambda: mix("cast", [(rec("creature_monster_03", 1.25, .5), .9, 0), (air(.45, 300, 2600), .6, 0), (rec("creature_misc_05", 1.2, .3), .5, .22)], .7, .15),
    "erez_w": lambda: mix("spell", [(rec("creature_roar_02", .9), 1.0, 0), (rec("creature_roar_01", .8), .6, .06), (rec("horn", 1.35, .9, own=True), .18, .1)], 1.1, .3, .8),
    "erez_e": lambda: mix("spell", [(thump(85, 30, .6), 1.0, 0), (rec("rock_breaking_01"), .8, 0), (rec("stones_03", .9), .5, .12)], 1.15, .2),
    "erez_r": lambda: mix("spell", [(rec("creature_roar_03", .8), 1.0, 0), (rec("creature_monster_03", .9), .45, .25), (air(1.1, 200, 1800, .6), .6, 0), (thump(80, 30, .6), .8, 0)], 1.7, .3, .9, 2),
    "nissim_q": lambda: mix("cast", [(rec("bookClose", .75), .8, 0), (thump(130, 48, .25), .8, 0), (air(.4, 500, 4500, .2), .7, .04)], .62, .15),
    "nissim_w": lambda: mix("cast", [(whistle(.13), .8, 0), (whistle(.42), .9, .19)], .72, .22, .6),
    "nissim_e": lambda: mix("spell", [(rec("splash_01", 1.1, .8), 1.0, .03), (rec("dishes_02", 1.1, .4), .45, 0), (fizz(.9, 3000, False), .5, .1)], 1.05, .12),
    "nissim_r": lambda: mix("spell", [(whistle(.3), .45, 0), (rec("spell", .85, own=True), 1.0, .15), (thump(85, 30, .7), .9, .2), (air(1.3, 300, 5000, .2), .5, .15)], 1.8, .3, 1.0, 2),
    "rogo_q": lambda: mix("spell", [(rec("rock_breaking_02", .85), .9, .02), (rec("metal_hit_03", .7), .6, 0), (thump(95, 32, .5), 1.0, 0)], .95, .15),
    "rogo_w": lambda: mix("spell", [(rec("metal_slam_01", .7), .9, 0), (rec("gong_02", .8), .5, .02), (thump(110, 40, .35), .7, 0)], 1.15, .25, .8),
    "rogo_e": lambda: mix("spell", [(air(.34, 200, 1500, .75), .7, 0), (rec("hit_06", .7), .9, .3), (thump(105, 34, .45), 1.0, .3)], .85, .15),
    "rogo_r": lambda: mix("spell", [(thump(72, 25, 1.0), 1.0, 0), (rec("rock_breaking_01", .75), .9, 0), (rec("explosion", .9, own=True), .55, 0), (rec("rock_falling_05", .8), .5, .5), (rec("rock_falling_01", .8), .45, .9)], 2.2, .3, 1.1, 2.5),
    "stephen_q": lambda: mix("cast", [(bells([329.6, 493.9, 659.3], .6, .05, True), .9, 0), (air(.5, 500, 4000, .3), .6, 0), (rec("spell_fire_05", 1.2, .5), .4, .05)], .75, .2),
    "stephen_w": lambda: mix("cast", [(bells([659.3, 830.6, 987.8, 1318.5], .5, .045, True), .9, 0), (air(.4, 900, 7000, .7), .6, 0)], .6, .25),
    "stephen_e": lambda: mix("spell", [(bells([329.6, 415.3, 493.9, 659.3, 493.9, 659.3], 1.1, .11, True), 1.0, 0), (bells([1318, 1661], 1.0, .3), .25, .1)], 1.25, .3, .8),
    "stephen_r": lambda: mix("spell", [(bells([164.8, 329.6, 415.3, 493.9, 659.3, 830.6], 1.4, .06, True), 1.0, 0), (rec("spell", 1.05, own=True), .7, .2), (rec("spell_fire_04"), .5, .2), (thump(90, 34, .6), .7, .2)], 1.9, .35, 1.0, 2),
    "yakir_q": lambda: mix("cast", [(rec("metalClick", 1.2), .7, 0), (fizz(.45), .8, .05), (rec("swing", .9, .3), .7, .2)], .66, .1),
    "yakir_w": lambda: mix("cast", [(rec("dishes_01", 1.0, .6), .8, 0), (fizz(.7, 3500, False), .6, .08)], .85, .12),
    "yakir_e": lambda: mix("spell", [(rec("bubble", 1.0), .8, 0), (rec("bubble2", 1.1), .8, .22), (rec("bubble3", .95), .7, .45), (rec("splash_02", 1.1, .7), .7, 0), (fizz(1.0), .5, .05)], 1.1, .12),
    "yakir_r": lambda: mix("spell", [(rec("dishes_03", .95), 1.0, .05), (rec("dishes_04", .95), 1.0, .35), (rec("dishes_01", 1.0), .8, .7), (rec("glass_01", 1.0), .5, .6), (thump(100, 36, .5), .8, 0), (fizz(1.3), .22, .2), (bells([523, 659, 784, 1046], 1.2, .09, True), .4, .1)], 1.9, .25, .9, 1.5),
    "elephant_call_1": lambda: mix("horn", [(rec("elephant_trumpeting", .8), 1.0, 0), (rec("elephant_trumpeting", .62), .5, .06)], 2.6, .45, 1.6, 1),
    "elephant_call_2": lambda: mix("horn", [(rec("elephant_trumpeting", .72), 1.0, 0), (rec("elephant_trumpeting", .9), .5, .35)], 2.6, .45, 1.6, 1),
    "elephant_hit_1": lambda: mix("impact", [(thump(88, 30, .5), 1.0, 0), (rec("rock_breaking_02", .9), .6, .02), (rec("metal_slam_01", .8), .4, 0)], .85),
    "elephant_hit_2": lambda: mix("impact", [(thump(82, 30, .5), 1.0, 0), (rec("rock_breaking_03", .85), .6, .02), (rec("metal_slam_01", .7), .4, 0)], .85),
    "elephant_death": lambda: mix("death", [(rec("elephant_trumpeting", .5, 1.5), 1.0, 0), (thump(70, 26, .7), .9, .8), (rec("rock_falling_03", .8), .4, .85)], 2.0, .35, 1.0, 1),
    "minion_death_1": lambda: mix("minion_death", [(rec("minion_death", 1.0, own=True), 1.0, 0), (rec("cloth3", 1.2, .25), .4, 0)], .36),
    "minion_death_2": lambda: mix("minion_death", [(rec("minion_death", 1.12, own=True), 1.0, 0), (rec("dropLeather", 1.2, .25), .5, .02)], .36),
    "minion_death_3": lambda: mix("minion_death", [(rec("elephant_trumpeting", 2.3, .3, .1), .8, 0), (rec("minion_death", .95, own=True), .7, .03)], .4, .1, .3),
    "minion_death_4": lambda: mix("minion_death", [(rec("elephant_trumpeting", 2.8, .26, .05), .8, 0), (rec("minion_death", 1.05, own=True), .7, .03)], .4, .1, .3),
    "collapse": lambda: mix("explosion", [(rec("explosion", own=True), .9, 0), (rec("rock_breaking_01", .8), .8, .03), (rec("rock_falling_01", .9), .6, .45), (rec("rock_falling_03", .85), .55, .8), (rec("rock_falling_05", .9), .5, 1.25), (rec("rock_falling_09", 1.0), .4, 1.7), (thump(60, 24, 1.1), 1.0, 0)], 3.0, .3, 1.2),
    "buy": lambda: mix("gold", [(rec("handleCoins", 1.1, .3), 1.0, 0), (rec("handleCoins2", 1.15, .4), .9, .14), (bells([2349, 3136], .4, .09), .16, .02)], .6, db=1),
}
for i, p in enumerate((.92, 1.0, 1.09)):
    k = i + 1
    M[f"duckduck_swing_{k}"] = lambda p=p, k=k: mix("shoot", [(rec(f"cloth{k}", 1.15 * p, .28), .9, 0), (rec("swing2", .75 * p, .3), .5, .02), (air(.26, 250, 2400), .5, 0)], .32)
    M[f"duckduck_hit_{k}"] = lambda p=p, k=k: mix("slash", [(rec(f"hit_0{3 + k}", .82 * p, .35), .8, 0), (thump(125 * p, 38, .3), 1.0, 0), (rec("knifeSlice2", .8 * p, .3), .35, 0)], .44, db=1)
M |= {
    "duckduck_q": lambda: mix("spell", [(air(.3, 250, 2200, .7), .7, 0), (rec("dropLeather", .55), 1.0, .22), (thump(105, 36, .4), .9, .24), (band(rec("stones_03", .5, .95), 60, 1500), .8, .28), (rec("cloth2", .6), .4, .3), (fizz(.9, 3200, False), .3, .28)], 1.35, .15),
    "duckduck_w": lambda: mix("cast", [(rec("rock_breaking_03", 2.6, .07), .8, 0), (rec("rock_breaking_02", 2.9, .06), .8, .11), (rec("cloth1", .9, .3), .4, .08), (air(.24, 300, 2600), .4, .14), (rec("cloth3", 1.0, .3), .4, .40), (air(.24, 350, 3000), .4, .44), (rec("duck_quack_1", .86), 1.0, .19)], .9, .12),
    "duckduck_e": lambda: mix("spell", [(rec(f"cloth{1 + j % 3}", .95 + .05 * j, .2), .9, .085 * j) for j in range(5)] + [(thump(74, 28, .7), .9, .3), (rec("cloth2", .7, .6), .8, .34), (rec("duck_laugh", .78), .8, .36)] + [(rec(f"knifeSlice{'2' if j % 2 else ''}", 1.3 + .09 * j, .2), .12, .33 + .035 * j) for j in range(6)], 2.1, .3, 1.0),
    "duckduck_r": lambda: mix("spell", [(air(.44, 700, 5200, .93), .45, 0), (thump(64, 23, 1.2), 1.0, .47), (band(rec("explosion", .85, own=True), 20, 260), .5, .47), (air(1.1, 250, 5200, .03), .22, .47)], 2.3, .2, 1.2, -4),
    "duckduck_shout": lambda: mix("spell", [(x, g, at) for y in [shout("report")] for x, g, at in ((y, 1.0, .45), (band(y, 200, 3000), .25, .85), (band(y, 250, 1800), .12, 1.25))] + [(thump(64, 23, 1.1), .55, .47), (band(rec("explosion", .85, own=True), 20, 220), .25, .47)], 2.9, .16, 1.4, 6),
    "duckduck_ram": lambda: mix("impact", [(rec("creature_monster_03", .6, .9), .9, 0), (thump(100, 40, .16), .7, 0), (thump(95, 38, .16), .7, .07), (thump(92, 30, .5), 1.0, .13), (rec("rock_breaking_02", .85), .5, .13), (rec("stones_03", .9), .3, .2)], 1.15, .12, .5, 1),
}
def engine(dur, f0, f1, blades=3, rough=.4):
    """A propeller engine: a stack of overtones that throbs with its blades, and the wind they make."""
    t = t_of(dur); ph = 2 * np.pi * np.cumsum(f0 * (f1 / f0) ** (t / dur)) / SR
    x = sum(np.sin(ph * n + .7 * n * n) / n ** .9 for n in range(1, 14)) * (1 - rough + rough * np.abs(np.sin(ph / blades)) ** 1.5)
    x = norm(x) + .45 * band(rng.normal(0, 1, len(t)), 200, 2600) * (.5 + .5 * np.sin(ph / 2))
    return norm(np.tanh(1.5 * x) * np.minimum(1, t / (.12 * dur)) * np.minimum(1, (dur - t) / (.3 * dur)))


def whirl(dur=.7, rate=8.5):
    """Something long and heavy that turns over and over through the air."""
    t = t_of(dur)
    return norm(band(rng.normal(0, 1, len(t)), 260, 2400) * np.abs(np.sin(np.pi * rate * t)) ** 2.2 * np.exp(-t * 1.6 / dur))


for i, p in enumerate((.92, 1.0, 1.09)):
    k = i + 1
    M[f"oran_swing_{k}"] = lambda p=p, k=k: mix("shoot", [(rec("metalClick", 1.3 * p, .2), .8, 0), (air(.24, 600, 4200), .7, 0), (rec("swing3", 1.1 * p, .25), .5, 0)], .3)
    M[f"oran_hit_{k}"] = lambda p=p, k=k: mix("slash", [(rec("metal_hit_03", 1.3 * p, .3), .7, 0), (rec(f"metalPot{k}", 1.15 * p, .3), .7, 0), (thump(150 * p, 55, .16), .6, 0)], .4)
M |= {
    "oran_q": lambda: mix("cast", [(rec("metal_hit_03", 1.0, .5), .5, 0), (whirl(.75), 1.0, .03), (rec("swing2", .75, .4), .6, .02)], .85, .15),
    "oran_w": lambda: mix("cast", [(bells([783.99, 659.26, 523.25], .75, .16), .8, 0), (engine(.6, 62, 118), .45, .34), (rec("elephant_trumpeting", 1.45, .6), .4, .38)], 1.15, .25, .8),
    "oran_e": lambda: mix("spell", [(engine(1.0, 58, 132), 1.0, 0), (rec("elephant_trumpeting", 1.15, .9), .7, .06), (air(.8, 250, 3200, .5), .45, .1)], 1.2, .15),
    "oran_r": lambda: mix("spell", [(engine(1.35, 118, 236, 4, .3), .8, 0), (bells([1760], .4), .20, .1), (bells([1760], .4), .20, .5), (bells([1760], .4), .20, .8), (bells([1760], .4), .20, 1.0), (air(1.2, 400, 5000, .8), .5, .1)], 1.5, .2, .8, 1),
    "oran_land": lambda: mix("impact", [(thump(96, 32, .5), 1.0, 0), (rec("metal_slam_01", .8), .7, 0), (rec("rock_breaking_02", .9), .5, .02), (rec("metalPot2", .8, .5), .4, .08)], .95, .2),
    "oran_blast": lambda: mix("explosion", [(rec("explosion", .95, own=True), .9, 0), (rec("metal_slam_01", .65), .7, .02), (rec("rock_breaking_01", .85), .5, .04), (rec("glass_breaking_01", .9), .3, .1), (arc(.4, 120), .3, .12)], 1.6, .25, 1.0, -2),
}


def fingers(dur=.5, notes=((0, 1500), (.35, 2350), (.5, 2300), (.62, 1750), (1, 2700)), breath=.12):
    """Somebody whistles for an animal through the fingers: one clean voice that slides, and a little breath."""
    t = t_of(dur); u, f = np.array(notes).T; line = np.interp(t / dur, u, f)
    ph = 2 * np.pi * np.cumsum(line * (1 + .006 * np.sin(2 * np.pi * 7 * t))) / SR
    env = np.minimum(1, np.minimum(t / .02, (dur - t) / .06)) * (1 - .85 * np.exp(-((t / dur - .55) / .035) ** 2))
    return norm((np.sin(ph) + .10 * np.sin(2 * ph) + breath * band(rng.normal(0, 1, len(t)), 1800, 7000)) * env)


def rattle(dur=.45, count=26):
    """Dry quills that knock against each other, close together at first."""
    x = np.zeros(int(SR * dur) + SR // 10); t = t_of(.03)
    for i in range(count):
        a = int(SR * dur * (i / count) ** 1.5); f = rng.uniform(1500, 4200)
        x[a:a + len(t)] += rng.uniform(.4, 1) * (1 - .6 * i / count) * np.sin(2 * np.pi * f * t) * np.exp(-t * 260)
    return norm(x + .15 * band(np.abs(x) * rng.normal(0, 1, len(x)), 2000, 9000))


for i, p in enumerate((.93, 1.0, 1.08)):
    k = i + 1
    M[f"rotem_swing_{k}"] = lambda p=p, k=k: mix("shoot", [(rec("swing3", 1.55 * p, .18), .7, 0), (air(.17, 1400, 7500, .25), .8, 0), (rattle(.07, 5), .30, 0)], .24)
    M[f"rotem_hit_{k}"] = lambda p=p, k=k: mix("slash", [(rec("knifeSlice2", 1.35 * p, .2), .7, 0), (rec(f"hit_0{k}", 1.3 * p, .2), .7, 0), (thump(165 * p, 60, .14), .6, 0)], .34)
M |= {
    "rotem_q": lambda: mix("cast", [(rec("swing2", 1.15, .3), .8, 0), (air(.34, 900, 6500, .3), .7, 0), (rec("splash_02", 1.6, .4), .55, .05), (fizz(.4, 5000, False), .25, .08)], .62, .12),
    "rotem_w": lambda: mix("cast", [(fingers(.52), .55, 0), (thump(150, 60, .12), .7, .50), (rec("cloth1", 1.2, .2), .5, .50), (thump(160, 64, .12), .7, .68), (rec("cloth3", 1.25, .2), .5, .68)], .95, .28, .7, -3),
    "rotem_e": lambda: mix("spell", [(rattle(.5, 34), .8, 0), (rec("cloth2", .9, .4), .7, 0), (air(.45, 350, 3000, .3), .7, .02), (rec("stones_03", 1.2, .4), .5, .10), (thump(120, 45, .22), .7, 0)], .7, .12),
    "rotem_r": lambda: mix("spell", [(fingers(.42, ((0, 1300), (.4, 2100), (.55, 2050), (1, 2900))), .13, 0)] + [(air(.42, 90, 1300, .45), 1.3, .30 + .36 * j) for j in range(3)]
        + [(thump(62, 26, .5), .5, .42 + .36 * j) for j in range(3)] + [(bells([523.25, 783.99, 1046.5], 1.2, .12), .28, .3), (air(1.3, 300, 4200, .7), .35, .2)], 1.6, .35, 1.0, 1),
    "rotem_bite": lambda: mix("hit", [(rec("rock_breaking_03", 2.7, .07), .8, 0), (rec("rock_breaking_02", 2.4, .07), .8, .055), (rec("cloth3", 1.3, .15), .4, 0), (thump(170, 70, .1), .5, 0)], .2),
    "rotem_puff": lambda: mix("hit", [(air(.32, 150, 2200, .06), 1.0, 0), (rec("cloth1", .8, .3), .8, 0), (thump(120, 45, .2), .7, 0)], .4, .1, .3),
}


def plastic(p=1.0, dur=.34, hollow=1.0):
    """A garden chair of plastic that knocks on stone: dull, hollow, many short tones that do not belong together."""
    t = t_of(dur)
    x = sum(g * np.sin(2 * np.pi * f * p * t + i) * np.exp(-t * d) for i, (f, g, d) in enumerate(((168, 1.0 * hollow, 17), (291, .9, 24), (437, .75, 31), (683, .55, 44), (1040, .42, 60), (1610, .28, 85), (2480, .18, 120))))
    click = band(rng.normal(0, 1, len(t)), 900, 7000) * np.exp(-t * 210)
    return norm(norm(x) + .55 * norm(click))


def shofar(dur=1.1, f=311.1):
    """One long call on a ram's horn: it slides up into the tone, is rough and nasal, and jumps to the fifth at the very end."""
    t = t_of(dur); u = t / dur
    line = f * (1 - .16 * np.exp(-u * 26)) * (1 + .004 * np.sin(2 * np.pi * 5.4 * t)) * np.where(u > .86, 1 + .5 * np.minimum(1, (u - .86) / .03), 1)
    wob = np.interp(t, np.arange(0, dur + .1, .011), rng.normal(0, 1, len(np.arange(0, dur + .1, .011))))
    ph = 2 * np.pi * np.cumsum(line * (1 + .004 * wob)) / SR
    x = sum(np.sin(n * ph + .6 * n) * n ** -.55 * np.exp(-((n * f - 1150) / 1250) ** 2) for n in range(1, 15))
    env = np.minimum(1, t / .05) * np.minimum(1, (dur - t) / .10) * (.72 + .28 * u) * (1 + .07 * wob)
    return norm(np.tanh(1.3 * norm(x)) * env + .07 * band(rng.normal(0, 1, len(t)), 900, 6000) * env)


for i, p in enumerate((.93, 1.0, 1.08)):
    k = i + 1
    M[f"luria_swing_{k}"] = lambda p=p, k=k: mix("shoot", [(rec("swing2", .95 * p, .3), .9, 0), (air(.26, 300, 3000), .7, 0), (rec(f"cloth{k}", 1.2 * p, .2), .4, 0)], .3)
    M[f"luria_hit_{k}"] = lambda p=p, k=k: mix("slash", [(plastic(1.05 * p, .3), 1.0, 0), (plastic(1.5 * p, .16, .3), .35, .055), (rec(f"hit_0{k}", .95 * p, .25), .6, 0), (thump(140 * p, 50, .18), .7, 0)], .4)
    M[f"luria_stab_{k}"] = lambda p=p, k=k: mix("slash", [(rec("knifeSlice2", 1.05 * p, .3), 1.0, 0), (rec(f"blade_0{k}", 1.25 * p, .3), .5, .01), (rec(f"hit_0{3 + k}", 1.05 * p, .25), .6, .02), (rec("splash_02", 1.5 * p, .16), .25, .04), (thump(150 * p, 52, .16), .6, .02)], .46, .06, .3)
M |= {
    "luria_q": lambda: mix("spell", [(rec("cloth2", .9, .3), .6, 0), (air(.45, 180, 2600, .85), .9, .02), (rec("swing2", .6, .4), .6, .18), (plastic(.52, .6), 1.0, .45), (plastic(.74, .4), .6, .47), (rec("dropLeather", .6), .5, .45), (thump(88, 30, .5), 1.0, .45), (rec("rock_breaking_02", .95), .4, .46), (plastic(.9, .25, .4), .32, .66), (plastic(1.1, .2, .3), .2, .78)], 1.35, .15, .6, 1),
    "luria_w": lambda: mix("cast", [(rec("metalClick", 1.5, .15), .9, 0), (rec("blade_02", 1.7, .2), .35, .03), (rec("cloth1", 1.1, .3), .7, .05), (air(.3, 500, 5000, .5), .7, .05)], .5, .1),
    "luria_e": lambda: mix("spell", [(rec("cloth3", .85, .4), .6, 0), (rec("dropLeather", 1.2, .3), .5, .02), (shofar(1.0), .8, .10), (shofar(1.0, 155.6), .16, .10), (bells([392.0, 587.33, 783.99], 1.3, .09), .20, .2), (air(1.0, 900, 7000, .3), .20, .2)], 1.7, .45, 1.4, -1),
    "luria_r": lambda: mix("spell", [(rec("metalClick", 1.2, .2), .7, 0), (air(.5, 200, 4200, .35), 1.0, .02), (rec("blade_03", .9, .6), .6, .05), (thump(80, 30, .6), 1.0, .05), (rec("horn", 1.6, .5, own=True), .12, .05), (air(.9, 900, 9000, .05), .3, .1)], 1.3, .25, .9, 1),
    "luria_last": lambda: mix("slash", [(plastic(.6, .55), 1.0, 0), (plastic(.85, .3), .5, .03), (rec("knifeSlice2", .9, .3), .7, 0), (rec("blade_01", .8, .5), .6, 0), (thump(92, 30, .5), 1.0, 0), (rec("rock_breaking_03", .9), .45, .03), (plastic(1.2, .2, .3), .25, .22)], .95, .15, .6, 3),
}


def arc(dur=.22, f=170):
    """An electric spark: a rough buzz that stutters, and a hiss above it."""
    t = t_of(dur); knots = np.arange(int(dur / .006) + 2) * .006; gate = np.interp(t, knots, rng.random(len(knots)) ** 2)
    buzz = band(np.sign(np.sin(2 * np.pi * np.cumsum(f * (1 + 1.6 * np.exp(-t * 30)) * (1 + .25 * gate)) / SR)), 300, 9000)
    return norm((buzz + 1.3 * band(rng.normal(0, 1, len(t)), 2500, 12000)) * gate * np.exp(-t * 3.2 / dur))


def back(x): return norm(x[::-1])


# Hero spells (spell_*), and what items and augments do (perk_*).
M |= {
    "spell_flash": lambda: mix("blink", [(back(air(.16, 900, 9000, .15)), .7, 0), (arc(.14, 320), .35, .10), (thump(210, 52, .26), 1.0, .14), (air(.34, 700, 7000, .06), .6, .15), (bells([1976, 2637, 3951], .7, .03), .28, .15)], .85, .22, .8, 1),
    "spell_snowball": lambda: mix("shoot", [(rec("swing", .8, .3), 1.0, 0), (air(.34, 250, 2400, .25), .7, .02), (rec("footstep05", 1.1, .2), .5, 0)], .45),
    "spell_ghost": lambda: mix("buff", [(air(.9, 350, 3600, .35), 1.0, 0), (back(bells([587, 880, 1175], .7, .08)), .20, 0), (bells([1175, 1760], .7, .1), .14, .5)], 1.25, .35, 1.2),
    "spell_heal": lambda: mix("heal", [(bells([523, 659, 784, 1047], 1.1, .07), .8, 0), (bells([1568, 2093], .8, .12), .2, .3), (air(.7, 500, 4000, .3), .3, 0)], 1.4, .3, 1.2, 1),
    "spell_barrier": lambda: mix("buff", [(thump(140, 60, .3), .7, 0), (rec("glass_hit_01", .8, .4), .5, .01), (bells([392, 587, 784], 1.1, .015), .6, .02), (back(air(.22, 1200, 9000, .2)), .3, 0)], 1.2, .3, 1.0, 1),
    "spell_ignite": lambda: mix("spell", [(rec("spell_fire_05", 1.0, 1.4), 1.0, 0), (rec("spell_fire_04", .8, 1.2), .7, .05), (band(rec("spell_fire_05", .6, 1.4), 60, 900), .5, .1)], 1.4, .08, .5),
    "spell_exhaust": lambda: mix("spell", [(norm(np.sin(2 * np.pi * np.cumsum(420 * np.exp(-t_of(.8) * 1.9)) / SR) * np.exp(-t_of(.8) * 3)), .35, 0), (back(air(.7, 200, 1800, .3)), .9, 0), (thump(95, 34, .5), .8, .05), (bells([392, 311, 233], .8, .11), .3, 0)], 1.1, .25),
    "spell_cleanse": lambda: mix("buff", [(rec("splash_02", 1.05, .8), 1.0, 0), (rec("splash_01", 1.2, .6), .6, .08), (rec("bubble2", 1.3, .4), .4, .2), (bells([1319, 1760, 2349], .8, .07), .16, .14)], 1.2, .2),
    "perk_bell": lambda: mix("impact", [(rec("gong_02", .62, 2.0), 1.0, 0), (bells([110, 220, 277], 1.9, 0), .8, 0), (thump(80, 30, .6), .8, 0)], 2.2, .35, 1.6, 1),
    "perk_phoenix": lambda: mix("impact", [(back(air(.5, 300, 5000, .2)), .4, 0), (rec("spell_fire_05", .8, 1.4), 1.0, .35), (rec("spell_fire_04", 1.0, 1.0), .6, .4), (bells([523, 784, 1047, 1568, 2093], 1.3, .06), .35, .4), (thump(90, 32, .5), .7, .42)], 2.0, .3, 1.4, 1),
    "perk_black_hole": lambda: mix("impact", [(back(air(1.3, 120, 1500, .12)), 1.0, 0), (norm(np.sin(2 * np.pi * np.cumsum(38 + 60 * (t_of(1.4) / 1.4) ** 2) / SR) * (t_of(1.4) / 1.4)), .7, 0), (thump(70, 24, .8), 1.0, 1.32)], 2.2, .35, 1.6, 1),
    "perk_raise": lambda: mix("buff", [(rec("elephant_trumpeting", 1.75, .8), .6, .1), (back(air(.6, 300, 3000, .2)), .5, 0), (bells([440, 659, 880], 1.0, .09), .22, .12)], 1.4, .5, 1.5),
    "perk_heart": lambda: mix("impact", [(thump(72, 40, .22), .8, 0), (thump(64, 34, .34), 1.0, .2), (thump(120, 26, .9), 1.0, .46), (rec("rock_hit_01", .7, .4), .35, .46)], 1.4, .2, .9, 1),
    "perk_frost_wave": lambda: mix("impact", [(rec("glass_breaking_01", .8, 1.1), 1.0, 0), (rec("glass_breaking_03", .7, 1.0), .7, .05), (rec("glass_falling_04", 1.0, 1.0), .7, .15), (band(air(.7, 900, 6000, .3), 800, 6000), .3, 0), (thump(95, 34, .5), .5, 0)], 1.5, .25, 1.1),
    "perk_used": lambda: mix("buff", [(rec("metalClick", .9, .25), 1.0, 0), (rec("metalClick", 1.2, .2), .6, .07), (bells([784, 1175], .6, .05), .26, .06)], .75, .2),
    "perk_drum": lambda: mix("buff", [(dum(), 1.0, 0), (dum(.8), .8, .19), (tek(.6), .5, .29), (dum(), 1.0, .38), (rec("elephant_trumpeting", 1.05, 1.1), .28, .42)], 1.7, .35, 1.2, 2),
    "perk_lantern": lambda: mix("buff", [(bells([659, 988, 1319], 1.2, .12), .6, 0), (back(air(.7, 400, 3000, .25)), .5, 0), (rec("spell_fire_04", 1.5, .4), .2, 0)], 1.5, .4, 1.3),
    "perk_tea": lambda: mix("buff", [(rec("dishes_01", 1.05, .5), 1.0, 0), (rec("dishes_03", 1.2, .4), .6, .12), (rec("bubble", 1.0, .4), .5, .2), (bells([1047, 1319], .6, .08), .10, .2)], .95, .12),
    "perk_mirror": lambda: mix("buff", [(rec("glass_hit_02", 1.1, .4), .9, 0), (bells([2093, 3136], .6, .03), .4, .01), (rec("metalClick", 1.4, .15), .3, 0)], .7, .2),
    "perk_aid": lambda: mix("heal", [(bells([784, 988, 1319], .9, .06), .8, 0), (air(.45, 700, 5000, .3), .3, 0)], 1.0, .3, 1.0),
    "perk_coins": lambda: mix("gold", [(rec("handleCoins2", 1.0, .5), 1.0, 0), (rec("handleCoins", 1.15, .4), .8, .16), (bells([2093, 2637, 3136], .7, .06), .22, .1), (rec("handleCoins", 1.3, .3), .6, .34)], .95, .12, .5, 2),
}
for i, p in enumerate((.94, 1.07)):
    k = i + 1
    M |= {
        f"perk_zap_{k}": lambda p=p: mix("impact", [(arc(.24, 160 * p), 1.0, 0), (thump(180 * p, 55, .14), .6, 0), (fizz(.35, 5000), .3, .02)], .42, .12, .4),
        f"perk_quack_{k}": lambda p=p, k=k: mix("impact", [(rec(f"duck_quack_{k}", 1.35 * p, .3), 1.0, 0), (thump(140 * p, 60, .12), .5, 0)], .36),
        f"perk_snow_hit_{k}": lambda p=p, k=k: mix("impact", [(rec("footstep02" if k == 1 else "footstep04", .9 * p, .25), 1.0, 0), (rec("cloth1", .8 * p, .3), .6, .01), (thump(120 * p, 45, .2), .7, 0), (air(.25, 800, 6000, .05), .4, .01)], .5),
        f"perk_tusk_{k}": lambda p=p, k=k: mix("slash", [(rec(f"blade_0{k + 1}", 1.15 * p, .4), 1.0, 0), (rec("knifeSlice2", 1.1 * p, .3), .6, .05), (thump(150 * p, 60, .14), .4, .02)], .45),
        f"perk_cleave_{k}": lambda p=p, k=k: mix("slash", [(rec(f"blade_0{k}", .72 * p, .5), 1.0, 0), (air(.36, 250, 2600, .3), .8, 0), (rec("metal_hit_03", .8 * p, .4), .35, .05), (thump(110 * p, 40, .22), .6, .04)], .6),
        f"perk_crit_{k}": lambda p=p, k=k: mix("slash", [(rec(f"blade_0{k + 1}", .92 * p, .4), .9, 0), (rec("metal_slam_01", 1.3 * p, .35), .6, 0), (thump(170 * p, 40, .3), 1.0, 0), (rec("glass_hit_01", 1.5 * p, .2), .2, .01)], .55, .1, .4, 2),
    }
# Stickers over the head: short and funny.
M |= {
    "sticker_laugh": lambda: mix("buff", [(rec("duck_laugh", 1.12, 1.1), 1.0, 0), (bells([1047, 1319, 1568], .5, .08), .12, 0)], 1.2, .1),
    "sticker_well_played": lambda: mix("buff", [(bells([523, 659, 784, 1047], .8, .09), .8, 0), (rec("elephant_trumpeting", 1.7, .5), .45, .3)], 1.1, .2, .8),
    "sticker_cry": lambda: mix("buff", [(rec("elephant_trumpeting", 1.25, .6, .1) * np.linspace(1, .4, len(rec("elephant_trumpeting", 1.25, .6, .1))), .8, 0), (rec("elephant_trumpeting", 1.05, .8, .1), .8, .5), (rec("splash_02", 1.6, .3), .3, .3)], 1.4, .2, .8),
    "sticker_angry": lambda: mix("buff", [(rec("creature_monster_03", 1.05, .8), .9, 0), (rec("elephant_trumpeting", .9, .7), .6, .1), (thump(110, 50, .18), .7, 0), (thump(110, 50, .18), .7, .16)], 1.0, .1),
    "sticker_love": lambda: mix("buff", [(bells([659, 880, 1109, 1319], 1.0, .10), .8, 0), (thump(80, 50, .16), .7, .05), (thump(74, 46, .2), .8, .25)], 1.2, .3, 1.0),
    "sticker_huh": lambda: mix("buff", [(rec("duck_quack_1", 1.0, .3), .8, 0), (rec("duck_quack_2", 1.45, .3), 1.0, .26)], .7, .1),
    "sticker_sleepy": lambda: mix("buff", [(band(rec("creature_misc_05", .62, 1.2), 60, 1800), 1.0, 0), (band(air(.7, 200, 1400, .5), 200, 1400), .4, .5)], 1.4, .1),
    "sticker_cool": lambda: mix("buff", [(guitar(power(A2), .5, 7.0, slide=0.4), .8, 0), (tek(.6), .4, 0), (dum(), .6, .02), (bells([1760, 2637], .7, .1), .14, .2)], .9, .2, .8),
}
# The rain of golden peanuts: a glittering sky, wooden knocks on the stones, a crunch with coins in it.
M |= {
    "peanut_rain": lambda: mix("horn", [(bells([1047, 1319, 1568, 2093, 2637, 3136], 1.6, .13), .6, 0), (bells([2637, 2093, 3136, 2349, 2637], 1.4, .09), .3, .7), (air(1.6, 1800, 9000, .5), .30, .1), (rec("handleCoins2", .9, .6), .25, 1.0), (rec("elephant_trumpeting", 1.12, 1.3), .5, .25)], 2.6, .4, 1.6, -1),
    "peanut_land": lambda: mix("hit", [(bells([520, 780], .16, .02, wood=True), .8, 0), (rec("dropLeather", 1.5, .2), .6, 0), (thump(190, 80, .10), .5, 0)], .28, .06),
    "peanut_take": lambda: mix("gold", [(rec("rock_hit_01", 1.9, .16), .8, 0), (rec("knifeSlice2", 1.7, .12), .35, .02), (rec("handleCoins", 1.35, .3), .8, .05), (bells([1568, 2093], .4, .05), .30, .06)], .5, .08),
}
# The baby mammoths: crunching, a small trumpet of joy, and one peanut too many.
M |= {
    "pilon_munch": lambda: mix("hit", [(rec("rock_hit_01", 2.3 * p, .10), g, at) for p, g, at in ((1, .9, 0), (1.12, .8, .15), (.94, .9, .31), (1.05, .6, .46))] + [(rec("dropLeather", 1.9, .12), .5, at) for at in (.03, .18, .34)], .62, .04),
    "pilon_happy_1": lambda: mix("buff", [(rec("elephant_trumpeting", 2.5, .42, .06), .9, 0), (bells([1319, 1760], .5, .07), .22, .1)], .75, .15, .6, -1),
    "pilon_happy_2": lambda: mix("buff", [(rec("elephant_trumpeting", 2.9, .22, .05), .8, 0), (rec("elephant_trumpeting", 2.65, .34, .08), .9, .2), (bells([1568, 2093], .5, .07), .2, .24)], .8, .15, .6, -1),
    "pilon_burst": lambda: mix("impact", [(rec("bubble", .8, .3), 1.0, 0), (thump(170, 48, .25), .9, 0), (air(.35, 900, 7000, .05), .5, 0)] + [(rec("elephant_trumpeting", 2.3 + .17 * k, .3, .05), .42, .16 + .11 * k) for k in range(6)] + [(rec("rock_hit_01", 2.0 + .1 * k, .09), .3, .42 + .07 * k) for k in range(8)] + [(bells([1047, 1319, 1568, 2093], 1.0, .08), .3, .1)], 1.7, .25, 1.0, -1),
}
if __name__ == "__main__":
    for name in [a for a in sys.argv[1:]] or list(M):
        x = M[name]()
        with wave.open(os.path.join(OUT, name + ".wav"), "wb") as w:
            w.setnchannels(1); w.setsampwidth(2); w.setframerate(SR); w.writeframes((np.clip(x, -1, 1) * 32767).astype("<i2").tobytes())
        print("%-18s %.2fs loud %.1f peak %.2f" % (name, len(x) / SR, loud(x), np.abs(x).max()))
