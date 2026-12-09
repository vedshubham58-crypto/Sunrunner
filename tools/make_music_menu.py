"""Sunrunner's menu / Hangar music: a heroic 104 bpm outrun-synthwave anthem made in
code (no licensed audio), built on the flying track's synths. 32 bars, loops seamlessly:
  bars 0-3 intro (pads + arp) -> 4-11 groove (drums, octave bass) -> 12-19 chorus (lead
  anthem) -> 20-23 breakdown -> 24-31 chorus up an octave. Big half-time snare.
Writes godot/audio/music_menu.ogg.  Run: python3 tools/make_music_menu.py  (numpy, scipy, ffmpeg)"""
import numpy as np, os, subprocess, tempfile, wave
from scipy.signal import butter, lfilter

SR = 44100
OUT = os.path.join(os.path.dirname(__file__), "..", "godot", "audio", "music_menu.ogg")
rng = np.random.default_rng(23)
BPM = 104
BEAT = 60 / BPM
BAR = 4 * BEAT
BARS = 32
N = int(round(BARS * BAR * SR))
L = np.zeros(N)
R = np.zeros(N)


def t_(d):
    return np.arange(int(SR * d)) / SR


def note(m):
    return 440.0 * 2 ** ((m - 69) / 12)


def lp(x, cut, order=2):
    b, a = butter(order, min(cut, SR * 0.45) / (SR / 2), "low")
    return lfilter(b, a, x)


def hp(x, cut, order=2):
    b, a = butter(order, cut / (SR / 2), "high")
    return lfilter(b, a, x)


def saw(f, t, phase=0.0):
    return 2.0 * ((f * t + phase) % 1.0) - 1.0


def sq(f, t):
    return np.sign(np.sin(2 * np.pi * f * t))


def adsr(n, a=0.005, d=0.1, s=0.6, r=0.05):
    e = np.full(n, s)
    na, nd, nr = int(a * SR), int(d * SR), int(r * SR)
    na = max(1, min(na, n))
    e[:na] = np.linspace(0, 1, na)
    nd = min(nd, n - na)
    if nd > 0:
        e[na:na + nd] = np.linspace(1, s, nd)
    nr = min(nr, n)
    if nr > 0:
        e[-nr:] *= np.linspace(1, 0, nr)
    return e


def add(start, sig, pan=0.5, gain=1.0):
    """Adds a mono signal at time start (s); wraps the tail so the loop is seamless."""
    s = int(round(start * SR)) % N
    sig = sig * gain
    gl = np.cos(pan * np.pi / 2) * 1.414
    gr = np.sin(pan * np.pi / 2) * 1.414
    e = min(N, s + len(sig))
    L[s:e] += sig[: e - s] * gl
    R[s:e] += sig[: e - s] * gr
    if s + len(sig) > N:
        rest = sig[e - s:]
        L[: len(rest)] += rest * gl
        R[: len(rest)] += rest * gr


# Bm  G  D  A, one chord per bar
PROG = [(47, [66, 71, 74]), (43, [67, 71, 74]), (50, [66, 69, 74]), (45, [64, 69, 73])]


def section(bar):
    if bar < 4:
        return "intro"
    if bar < 12:
        return "groove"
    if bar < 20:
        return "dropA"
    if bar < 24:
        return "break"
    return "dropB"


# sidechain pump: every beat the pads and bass duck and swell back (the "breathing" of dance music)
pump = np.ones(N)
pb = t_(BEAT)
shape = 0.35 + 0.65 * (1 - np.exp(-pb * 14))
for k in range(BARS * 4):
    s = int(round(k * BEAT * SR))
    e = min(N, s + len(shape))
    pump[s:e] = shape[: e - s]

pad_bus = np.zeros(N)
bass_bus = np.zeros(N)


def add_bus(bus, start, sig):
    s = int(round(start * SR)) % N
    e = min(N, s + len(sig))
    bus[s:e] += sig[: e - s]
    if s + len(sig) > N:
        bus[: len(sig) - (e - s)] += sig[e - s:]


for bar in range(BARS):
    sec = section(bar)
    root, chord = PROG[bar % 4]
    t0 = bar * BAR

    # ---- drums
    for k in range(4):
        tk = t0 + k * BEAT
        if sec != "break":
            tt = t_(0.35)
            f = 45 + 110 * np.exp(-tt * 38)
            kick = np.sin(2 * np.pi * np.cumsum(f) / SR) * np.exp(-tt * 7.5)
            kick += rng.standard_normal(len(tt)) * np.exp(-tt * 300) * 0.3  # click
            add(tk, np.tanh(kick * 2.2) * (0.42 if k % 2 == 0 else 0.3))
        if k in (1, 3) and sec != "intro" and sec != "break":
            # big 80s gated snare
            tt = t_(0.45)
            nz = lp(hp(rng.standard_normal(len(tt)), 700), 7000)
            gate = np.where(tt < 0.26, 1.0, np.exp(-(tt - 0.26) * 60))
            sn = nz * (0.55 * np.exp(-tt * 18) + 0.45 * np.exp(-tt * 3.5)) * gate
            sn += np.sin(2 * np.pi * 185 * tt) * np.exp(-tt * 22) * 0.6
            add(tk, sn * 0.26, 0.5)
            add(tk + 0.031, sn * 0.08, 0.15)
            add(tk + 0.047, sn * 0.08, 0.85)
        # offbeat open hat
        if sec != "intro" or bar >= 2:
            tt = t_(0.14)
            oh = hp(rng.standard_normal(len(tt)), 7000) * np.exp(-tt * 22)
            add(tk + BEAT / 2, oh * 0.09, 0.62)
    # 16th closed hats in drops
    if sec in ("dropA", "dropB", "groove"):
        for k in range(16):
            tt = t_(0.04)
            ch = hp(rng.standard_normal(len(tt)), 9000) * np.exp(-tt * 90)
            add(t0 + k * BEAT / 4, ch * (0.05 if k % 2 else 0.035), 0.38)

    # ---- pads (supersaw chords, filtered in the intro)
    tt = t_(BAR + 0.05)
    pad = np.zeros(len(tt))
    for m in chord:
        for det in (-0.011, -0.004, 0.004, 0.011):
            pad += saw(note(m) * (1 + det), tt, rng.random())
    cut = {"intro": 500 + 1500 * (bar / 4), "groove": 2200, "dropA": 4200, "break": 1600, "dropB": 5000}[sec]
    pad = lp(pad, cut) * adsr(len(tt), 0.02, 0.2, 0.85, 0.05) * (0.04 if sec == "break" else 0.03)
    add_bus(pad_bus, t0, pad)

    # ---- bass: rolling offbeat 8ths + root on the beat in drops
    if sec != "intro" and sec != "break":
        for k in range(8):
            tt = t_(BEAT / 2 * 0.92)
            m = root if k % 2 else root - 12
            f = note(m)
            b = saw(f, tt) * 0.6 + np.sin(2 * np.pi * f * tt) * 0.6
            b = lp(b, 900 if k % 2 else 500) * adsr(len(tt), 0.003, 0.08, 0.7, 0.02)
            add_bus(bass_bus, t0 + k * BEAT / 2, b * 0.33)

    # ---- arp (16th plucks), from the groove on
    if sec in ("groove", "dropA", "dropB", "break"):
        arp = [chord[0], chord[1], chord[2], chord[0] + 12, chord[1] + 12]
        pattern = [0, 1, 2, 3, 4, 3, 2, 1]
        for k in range(16):
            m = arp[pattern[k % 8]] + (12 if sec == "dropB" else 0)
            tt = t_(BEAT / 4 * 0.95)
            a = (sq(note(m), tt) * 0.4 + saw(note(m), tt) * 0.6)
            a = lp(a, 3800) * np.exp(-tt * 18)
            pan = 0.5 + 0.3 * np.sin(k * 0.9 + bar)
            add(t0 + k * BEAT / 4, a * (0.045 if sec != "break" else 0.03), pan)

# ---- lead hook (4 bars, 16th grid: step, midi, length)
HOOK = [(0, 74, 3), (3, 78, 3), (6, 81, 6), (12, 83, 2), (14, 81, 2),
        (16, 79, 6), (22, 78, 2), (24, 74, 4), (28, 76, 4),
        (32, 78, 3), (35, 81, 3), (38, 86, 6), (44, 85, 2), (46, 83, 2),
        (48, 81, 6), (54, 78, 2), (56, 76, 4), (60, 73, 4)]
lead = np.zeros(N)
for bar0, up, gain in [(12, 0, 1.0), (16, 0, 1.0), (20, 0, 0.45), (24, 12, 0.9), (28, 12, 0.9)]:
    for step, m, ln in HOOK:
        start = bar0 * BAR + step * BEAT / 4
        d = ln * BEAT / 4
        tt = t_(d + 0.08)
        f = note(m + up) * (1 + 0.004 * np.sin(2 * np.pi * 5.5 * tt) * (tt > 0.12))
        ph = np.cumsum(f) / SR
        v = sum((2 * ((ph * (1 + det) + o) % 1) - 1) for det, o in ((-0.006, 0.1), (0.0, 0.5), (0.006, 0.8)))
        v += np.sign(np.sin(2 * np.pi * ph)) * 0.5
        bright = np.exp(-tt * 6)
        v = (lp(v, 5000) * bright + lp(v, 2600) * (1 - bright)) * adsr(len(tt), 0.006, 0.15, 0.75, 0.07)
        add_bus(lead, start, v * 0.085 * gain)
# lead delay (dotted eighth) for width
dly = int(round(BEAT * 0.75 * SR))
lead_l = lead + np.roll(lead, dly) * 0.3
lead_r = lead + np.roll(lead, dly * 2) * 0.22

# ---- risers into the drops, crash on each drop
for drop in (12, 24):
    d = 4 * BAR if drop == 24 else 2 * BAR
    tt = t_(d)
    nz = rng.standard_normal(len(tt))
    rise = hp(nz, 300) * (tt / d) ** 2.2
    rise = lp(rise, 6000) * 0.12
    add(drop * BAR - d, rise, 0.5)
    tt = t_(2.2)
    crash = hp(rng.standard_normal(len(tt)), 4500) * np.exp(-tt * 2.2) * 0.13
    add(drop * BAR, crash, 0.5)
# snare roll building into drop B
for k in range(16):
    tt = t_(0.08)
    sn = hp(rng.standard_normal(len(tt)), 1500) * np.exp(-tt * 40)
    add(23 * BAR + k * BEAT / 4, sn * (0.05 + 0.12 * k / 15), 0.5)

# ---- mix
pad_side = pad_bus * pump
L += pad_side + bass_bus * pump + lead_l
R += np.roll(pad_side, 40) + bass_bus * pump + lead_r
mix = np.stack([L, R], 1)
mix = hp(mix.T, 28).T
mix = np.tanh(mix * 1.6) / np.tanh(1.6)  # glue + loudness
peak = np.max(np.abs(mix))
mix = mix / peak * 0.95
rms = np.sqrt(np.mean(mix ** 2))
print("rms dBFS %.1f" % (20 * np.log10(rms)))

with tempfile.NamedTemporaryFile(suffix=".wav", delete=False) as f:
    tmp = f.name
with wave.open(tmp, "wb") as w:
    w.setnchannels(2)
    w.setsampwidth(2)
    w.setframerate(SR)
    w.writeframes((mix * 32767).astype(np.int16).tobytes())
subprocess.run(["ffmpeg", "-y", "-loglevel", "error", "-i", tmp, "-c:a", "libvorbis", "-q:a", "4", OUT], check=True)
os.remove(tmp)
print(OUT, os.path.getsize(OUT))
