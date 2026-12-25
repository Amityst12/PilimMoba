"""Turns the spoken lines in tools/sfx_src/announcer into the voice of the arena: deeper, bigger, with a hall around it.
Needs numpy and ffmpeg (with rubberband):  python tools/pack_announcer.py [source folder] [target folder] [line ...]"""
import glob, os, subprocess, sys
import numpy as np

SR = 44100
HERE = os.path.dirname(os.path.abspath(__file__))
FF = ["ffmpeg", "-nostdin", "-v", "error", "-y"]


def load(path, filters="anull"):
    raw = subprocess.run(FF + ["-i", path, "-af", filters, "-f", "f32le", "-ac", "1", "-ar", str(SR), "-"], capture_output=True, check=True, stdin=subprocess.DEVNULL).stdout
    return np.frombuffer(raw, np.float32).astype(float)


def pitch_of(x):
    """Middle pitch of the voice in Hz."""
    found = []
    for i in range(0, len(x) - 2646, 1100):
        w = x[i:i + 2646] * np.hanning(2646)
        if np.sqrt(np.mean(w ** 2)) < .02: continue
        c = np.correlate(w, w, "full")[2645:]; a, b = SR // 400, SR // 65; k = a + int(np.argmax(c[a:b]))
        if c[k] > .45 * c[0]: found.append(SR / k)
    return float(np.median(found)) if found else 160.0


def curve(x, points):
    """An equalizer: (frequency, dB) points, straight lines between them."""
    f = np.fft.rfftfreq(len(x), 1 / SR); gain = np.interp(np.log2(np.maximum(f, 10)), [np.log2(p) for p, _ in points], [g for _, g in points])
    return np.fft.irfft(np.fft.rfft(x) * 10 ** (gain / 20), len(x))


def hall(seconds, seed):
    n = int(SR * seconds); rng = np.random.default_rng(seed); t = np.arange(n) / SR
    ir = curve(rng.normal(0, 1, n), [(20, -30), (150, -8), (400, 0), (2500, -2), (6000, -14), (14000, -40)]) * np.exp(-t * 6.9 / seconds)
    for at, g in ((.013, 9), (.021, -7), (.034, 6), (.047, -5), (.068, 4)):  # The nearest walls.
        ir[int(SR * (at + rng.uniform(0, .004)))] += g
    ir = np.concatenate([np.zeros(int(SR * .024)), ir]); return ir / np.sqrt((ir ** 2).sum())


def through(x, ir):
    n = len(x) + len(ir); return np.fft.irfft(np.fft.rfft(x, n) * np.fft.rfft(ir, n), n)


def loudness(x):
    """Roughly LUFS: the ear hardly notices the lowest tones and is keen on the high ones."""
    y = curve(x, [(20, -40), (60, -6), (120, -1), (1000, 0), (2000, 3), (20000, 4)]); n = int(SR * .4)
    total = np.concatenate([[0], np.cumsum(y ** 2)]); p = (total[n:] - total[:-n])[::2205] / n if len(y) > n else np.array([np.mean(y ** 2)])
    p = p[p > p.max() * .1]; return 10 * np.log10(p.mean() + 1e-12)


def epic(path):
    voice = load(path, "highpass=f=70"); f0 = pitch_of(voice)
    deeper = float(np.clip(128.0 / f0, .74, .92))  # Slower and lower together: a bigger chest.
    slow = f"asetrate={int(24000 * deeper)},aresample={SR},atempo={min(1.12, 1 / deeper ** .55):.3f}"
    main = load(path, "aresample=24000,highpass=f=70," + slow)
    main = main / np.abs(main).max()
    main = curve(main, [(20, -30), (70, -4), (130, 4), (240, 2.5), (450, -2.5), (1200, 0), (3200, 4), (6000, 2), (11000, 1), (18000, -6)])
    giant = load(path, "aresample=24000,highpass=f=70," + slow + ",rubberband=pitch=0.6"); giant = curve(giant / np.abs(giant).max(), [(20, -30), (50, 0), (500, 0), (1600, -12), (5000, -40)])
    sides = [load(path, "aresample=24000,highpass=f=70," + slow + f",rubberband=pitch={p}") for p in (.991, 1.008)]
    n = max(len(main), len(giant), *(len(s) for s in sides)) + int(SR * .05); pad = lambda y, d=0: np.pad(y, (d, max(0, n - len(y) - d)))[:n]
    core = np.tanh(1.2 * (pad(main) + .42 * pad(giant))) / np.tanh(1.2)
    out = []
    for k in range(2):
        dry = core + .24 * pad(sides[k] / np.abs(sides[k]).max(), int(SR * (.011 + .006 * k)))
        wet = through(curve(dry, [(20, -30), (200, -4), (900, 0), (20000, 0)]), hall(1.7, 11 + k)); y = np.pad(dry, (0, len(wet) - len(dry))) + .30 * wet
        out.append(y)
    out = np.stack(out); goal = -17.5
    for _ in range(4):
        out *= 10 ** ((goal - loudness(out.mean(0))) / 20); out = .89 * np.tanh(out / .89 * 1.02)
    end = int(np.max(np.nonzero(np.abs(out).max(0) > .0015))) + 1; out = out[:, :end]; k = min(end, int(SR * .25)); out[:, -k:] *= np.linspace(1, 0, k) ** 1.5
    return out, f0, deeper


def save(path, x):
    raw = (np.clip(x.T, -1, 1) * 32767).astype("<i2").tobytes()
    subprocess.run(FF + ["-f", "s16le", "-ar", str(SR), "-ac", "2", "-i", "-", "-c:a", "libvorbis", "-q:a", "5", path], input=raw, check=True)


if __name__ == "__main__":
    src = sys.argv[1] if len(sys.argv) > 1 else os.path.join(HERE, "sfx_src", "announcer")
    dst = sys.argv[2] if len(sys.argv) > 2 else os.path.join(HERE, "..", "assets", "audio", "announcer")
    os.makedirs(dst, exist_ok=True)
    for path in sorted(glob.glob(os.path.join(src, "*.wav")) + glob.glob(os.path.join(src, "*.ogg"))):
        name = os.path.splitext(os.path.basename(path))[0]
        if len(sys.argv) > 3 and name not in sys.argv[3:]: continue
        x, f0, deeper = epic(path); save(os.path.join(dst, name + ".ogg"), x)
        print(f"{name:16s} {x.shape[1] / SR:.2f} s  voice {f0:.0f} -> {f0 * deeper:.0f} Hz", flush=True)
