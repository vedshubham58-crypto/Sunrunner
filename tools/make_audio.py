"""Makes every sound and music track for Sunrunner from code (numpy), so there are
no licensed audio files in the game. Writes .ogg files into godot/audio/.
Run: python3 tools/make_audio.py   (needs numpy and ffmpeg)"""
import numpy as np, subprocess, os, wave, tempfile

SR = 44100
OUT = os.path.join(os.path.dirname(__file__), "..", "godot", "audio")
rng = np.random.default_rng(5)


def t_(d):
    return np.arange(int(SR * d)) / SR


def env(n, a=0.005, r=0.2, shape=2.0):
    e = np.ones(n)
    na = max(1, int(a * SR))
    e[:na] = np.linspace(0, 1, na)
    nr = min(n - na, int(r * SR))
    if nr > 0:
        e[-nr:] *= np.linspace(1, 0, nr) ** shape
    return e


def lowpass(x, cut):
    # one-pole low pass, cut in Hz (scalar or array)
    a = np.exp(-2 * np.pi * np.asarray(cut) / SR) * np.ones_like(x)
    y = np.zeros_like(x)
    p = 0.0
    for i in range(len(x)):
        p = a[i] * p + (1 - a[i]) * x[i]
        y[i] = p
    return y


def save(name, x, stereo=None, q=3):
    x = np.asarray(x, dtype=np.float64)
    if stereo is not None:
        x = np.stack([x, stereo], 1)
    peak = np.max(np.abs(x)) or 1
    x = x / peak * 0.9
    ch = 2 if x.ndim == 2 else 1
    with tempfile.NamedTemporaryFile(suffix=".wav", delete=False) as f:
        tmp = f.name
    with wave.open(tmp, "wb") as w:
        w.setnchannels(ch)
        w.setsampwidth(2)
        w.setframerate(SR)
        w.writeframes((x * 32767).astype(np.int16).tobytes())
    out = os.path.join(OUT, name + ".ogg")
    subprocess.run(["ffmpeg", "-y", "-loglevel", "error", "-i", tmp, "-c:a", "libvorbis", "-q:a", str(q), out], check=True)
    os.remove(tmp)
    print(out, os.path.getsize(out))


def saw(f, t):
    return 2 * ((f * t) % 1) - 1


# ---------------------------------------------------------------- effects

def engine():
    # seamless 2 s loop: whole-number cycles of every partial
    t = t_(2.0)
    x = sum(np.sin(2 * np.pi * f * t + p) * a for f, a, p in [(55, 0.5, 0), (110, 0.35, 1), (165, 0.18, 2), (330, 0.06, 0.5)])
    n = rng.standard_normal(len(t))
    n = lowpass(n, 900) * 0.6
    # make the noise loop seamlessly with a crossfade
    k = int(0.2 * SR)
    n[:k] = n[:k] * np.linspace(0, 1, k) + n[-k:] * np.linspace(1, 0, k)
    x = x + n * (0.8 + 0.2 * np.sin(2 * np.pi * 2 * t))
    save("engine", x)


def shard():
    t = t_(0.5)
    x = 0
    for f, d in [(1318.5, 0), (1975.5, 0.05), (2637, 0.1)]:
        tt = np.clip(t - d, 0, None)
        x = x + np.sin(2 * np.pi * f * tt) * np.exp(-tt * 9) * (t >= d)
    save("shard", x * env(len(t), 0.002, 0.1))


def laser():
    t = t_(0.18)
    f = 1400 * np.exp(-t * 14) + 180
    ph = 2 * np.pi * np.cumsum(f) / SR
    x = np.sign(np.sin(ph)) * 0.4 + np.sin(ph * 0.5) * 0.6
    save("laser", lowpass(x, 5000) * env(len(t), 0.002, 0.12))


def boom():
    t = t_(1.2)
    n = rng.standard_normal(len(t))
    cut = 3000 * np.exp(-t * 4) + 120
    x = lowpass(n, cut) * np.exp(-t * 3.2)
    x += np.sin(2 * np.pi * (70 * np.exp(-t * 3) + 30) * t) * np.exp(-t * 5) * 0.9
    save("boom", x * env(len(t), 0.002, 0.3))


def crash():
    t = t_(1.6)
    n = rng.standard_normal(len(t))
    x = lowpass(n, 1800 * np.exp(-t * 2) + 100) * np.exp(-t * 2.2)
    x += np.sin(2 * np.pi * 45 * t) * np.exp(-t * 3)
    # glass and metal clatter
    for k in range(12):
        d = rng.uniform(0.05, 0.7)
        f = rng.uniform(1800, 5200)
        tt = np.clip(t - d, 0, None)
        x += np.sin(2 * np.pi * f * tt) * np.exp(-tt * 30) * (t >= d) * 0.25
    save("crash", x * env(len(t), 0.002, 0.4))


def glass():
    # Prism Barrier smashed by a Flare Dash
    t = t_(1.0)
    n = rng.standard_normal(len(t))
    x = (n - lowpass(n, 2500)) * np.exp(-t * 6) * 0.7
    for k in range(18):
        d = rng.uniform(0, 0.5)
        f = rng.uniform(2500, 7000)
        tt = np.clip(t - d, 0, None)
        x += np.sin(2 * np.pi * f * tt) * np.exp(-tt * 18) * (t >= d) * 0.35
    save("glass", x * env(len(t), 0.001, 0.3))


def flare():
    t = t_(1.4)
    n = rng.standard_normal(len(t))
    cut = 300 + 5000 * np.sin(np.pi * np.clip(t / 1.4, 0, 1)) ** 2
    x = lowpass(n, cut) * 0.8
    f = 80 + 300 * t
    x += saw(f, t) * 0.25 * np.exp(-t * 1.5)
    save("flare", x * env(len(t), 0.05, 0.6))


def skim():
    t = t_(0.45)
    n = rng.standard_normal(len(t))
    cut = 400 + 4000 * np.exp(-((t - 0.15) / 0.08) ** 2)
    x = lowpass(n, cut)
    x += np.sin(2 * np.pi * 1760 * t) * np.exp(-t * 10) * 0.25
    save("skim", x * env(len(t), 0.01, 0.2))


def gate():
    t = t_(3.0)
    x = 0
    for f in [261.6, 329.6, 392, 523.3, 659.3, 784]:
        x = x + np.sin(2 * np.pi * f * t + np.sin(2 * np.pi * 5 * t) * 0.3) * np.exp(-t * 0.8)
    n = rng.standard_normal(len(t))
    x += lowpass(n, 3000) * np.exp(-t * 3) * 0.6
    save("gate", x * env(len(t), 0.02, 1.0))


def click():
    t = t_(0.08)
    x = np.sin(2 * np.pi * 1600 * t) * np.exp(-t * 60) + np.sin(2 * np.pi * 800 * t) * np.exp(-t * 40) * 0.5
    save("click", x)


def warn():
    # low-sun alarm: two soft beeps
    t = t_(0.6)
    x = np.sin(2 * np.pi * 660 * t) * ((t < 0.12) | ((t > 0.25) & (t < 0.37)))
    save("warn", lowpass(x, 3000) * env(len(t), 0.005, 0.1))


def buy():
    t = t_(0.9)
    x = 0
    for i, f in enumerate([523.3, 659.3, 784, 1046.5]):
        d = i * 0.08
        tt = np.clip(t - d, 0, None)
        x = x + (np.sin(2 * np.pi * f * tt) + 0.3 * np.sin(4 * np.pi * f * tt)) * np.exp(-tt * 4) * (t >= d)
    save("buy", x)


def sunrise():
    # continue: the sun lifts back up
    t = t_(1.6)
    f = 220 * 2 ** (t * 1.5)
    ph = 2 * np.pi * np.cumsum(f) / SR
    x = np.sin(ph) + 0.5 * np.sin(ph * 1.5) + 0.3 * np.sin(ph * 2)
    save("sunrise", x * env(len(t), 0.2, 0.6))


# ---------------------------------------------------------------- music

def note(m):
    return 440 * 2 ** ((m - 69) / 12)


def music_run():
    """Driving synthwave loop, 100 bpm, 16 bars (38.4 s), loops seamlessly."""
    bpm = 100
    beat = 60 / bpm
    bars = 16
    n = int(bars * 4 * beat * SR)
    L = np.zeros(n)
    R = np.zeros(n)
    prog = [(57, [57, 60, 64]), (53, [53, 57, 60]), (48, [48, 52, 55]), (55, [55, 59, 62])]  # Am F C G

    def add(buf, start, sig):
        s = int(start * SR)
        e = min(n, s + len(sig))
        buf[s:e] += sig[: e - s]
        if s + len(sig) > n:  # wrap the tail so the loop is seamless
            rest = sig[e - s:]
            buf[: len(rest)] += rest

    for bar in range(bars):
        root, chord = prog[(bar // 2) % 4]
        t0 = bar * 4 * beat
        # pad
        d = 4 * beat
        tt = t_(d + 0.5)
        pad = sum(saw(note(m) * (1 + det), tt) for m in chord for det in (-0.004, 0.004))
        pad = lowpass(pad, 1400) * env(len(tt), 0.4, 0.8, 1.0) * 0.06
        add(L, t0, pad)
        add(R, t0, pad)
        # bass, eighths
        for k in range(8):
            tt = t_(beat / 2)
            b = saw(note(root - 24), tt) * env(len(tt), 0.003, 0.12)
            b = lowpass(b, 700) * 0.3
            add(L, t0 + k * beat / 2, b)
            add(R, t0 + k * beat / 2, b)
        # arpeggio, sixteenths, from bar 4
        if bar >= 4:
            arp = chord + [chord[0] + 12, chord[1] + 12]
            for k in range(16):
                m = arp[[0, 1, 2, 3, 4, 3, 2, 1][k % 8]] + 12
                tt = t_(beat / 4)
                a = np.sign(np.sin(2 * np.pi * note(m) * tt)) * 0.5 + saw(note(m), tt) * 0.5
                a = lowpass(a, 3500) * env(len(tt), 0.002, 0.1) * 0.05
                pan = 0.5 + 0.35 * np.sin(k * 0.8)
                add(L, t0 + k * beat / 4, a * (1 - pan) * 2)
                add(R, t0 + k * beat / 4, a * pan * 2)
        # drums
        for k in range(4):
            tk = t0 + k * beat
            tt = t_(0.4)
            kick = np.sin(2 * np.pi * (50 + 120 * np.exp(-tt * 30)) * tt) * np.exp(-tt * 9) * 0.5
            add(L, tk, kick)
            add(R, tk, kick)
            if k % 2 == 1:
                tt = t_(0.3)
                sn = rng.standard_normal(len(tt))
                sn = (sn - lowpass(sn, 1200)) * np.exp(-tt * 14) * 0.18 + np.sin(2 * np.pi * 190 * tt) * np.exp(-tt * 20) * 0.15
                add(L, tk, sn)
                add(R, tk, sn)
            for h in (0, 0.5):
                tt = t_(0.06)
                hh = rng.standard_normal(len(tt))
                hh = (hh - lowpass(hh, 7000)) * np.exp(-tt * 70) * (0.05 if h else 0.03)
                add(L, tk + h * beat, hh * 0.8)
                add(R, tk + h * beat, hh)
    # a little echo
    dly = int(beat * 0.75 * SR)
    L2 = L.copy(); R2 = R.copy()
    L2[dly:] += R[:-dly] * 0.25
    R2[dly:] += L[:-dly] * 0.25
    save("music_run", L2, R2, q=2)


def music_menu():
    """Slow warm pads with a soft bell line, 24 s loop."""
    d = 24.0
    n = int(d * SR)
    L = np.zeros(n); R = np.zeros(n)
    chords = [[57, 64, 67, 72], [53, 60, 64, 69], [50, 57, 62, 65], [52, 59, 64, 67]]
    for i, ch in enumerate(chords):
        t0 = i * 6.0
        tt = t_(7.0)
        pad = sum(np.sin(2 * np.pi * note(m) * tt * (1 + det)) + 0.3 * saw(note(m) * (1 + det), tt)
                  for m in ch for det in (-0.003, 0.003))
        pad = lowpass(pad, 900) * env(len(tt), 1.5, 2.5, 1.0) * 0.05
        s = int(t0 * SR)
        for buf in (L, R):
            e = min(n, s + len(pad))
            buf[s:e] += pad[: e - s]
            rest = pad[e - s:]
            buf[: len(rest)] += rest
        for k, m in enumerate([ch[3] + 12, ch[1] + 12, ch[2] + 12]):
            tb = t_(2.5)
            bell = (np.sin(2 * np.pi * note(m) * tb) + 0.4 * np.sin(2 * np.pi * note(m) * 2.76 * tb) * np.exp(-tb * 3)) * np.exp(-tb * 1.6) * 0.06
            sb = int((t0 + 0.5 + k * 1.8) * SR)
            buf = L if k % 2 else R
            e = min(n, sb + len(bell))
            buf[sb:e] += bell[: e - sb]
            (R if k % 2 else L)[sb:e] += bell[: e - sb] * 0.5
    dly = int(0.45 * SR)
    L[dly:] += R[:-dly] * 0.3
    R[dly:] += L[:-dly] * 0.3
    save("music_menu", L, R, q=2)


if __name__ == "__main__":
    os.makedirs(OUT, exist_ok=True)
    for f in [engine, shard, laser, boom, crash, glass, flare, skim, gate, click, warn, buy, sunrise]:  # music: tools/make_music_run.py + tools/make_music_menu.py
        f()
