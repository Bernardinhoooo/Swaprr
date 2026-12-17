"""Synthesises the launch film's soundtrack: an original music bed and the sound effects.

Everything is made from sine waves and noise, so it is ours to use. Each stem is a
34-second, 48 kHz stereo WAV that starts at 0 s, so in After Effects every audio
layer simply sits at the start of the timeline. Times below match build.jsx.

    python3 make-audio.py audio/
"""
import sys
import os
import numpy as np
from scipy import signal
from scipy.io import wavfile

SR = 48000
DUR = 34.0
N = int(SR * DUR)
OUT = sys.argv[1] if len(sys.argv) > 1 else "audio"
os.makedirs(OUT, exist_ok=True)
rng = np.random.default_rng(7)

BPM = 120
BEAT = 60 / BPM          # 0.5 s
BAR = 4 * BEAT           # 2 s


def midi(n):
    return 440.0 * 2 ** ((n - 69) / 12)


def buf():
    return np.zeros((N, 2))


def place(dst, x, t, gain=1.0, pan=0.0):
    """Add a mono or stereo clip x into dst at time t (seconds)."""
    i = int(round(t * SR))
    if i >= N:
        return
    if x.ndim == 1:
        l, r = np.cos((pan + 1) * np.pi / 4), np.sin((pan + 1) * np.pi / 4)
        x = np.stack([x * l, x * r], axis=1) * np.sqrt(2)
    j = min(N, i + len(x))
    if i < 0:
        x, i = x[-i:], 0
        j = min(N, len(x))
    dst[i:j] += x[: j - i] * gain


def env(n_att, n_total, curve=4.0):
    e = np.exp(-curve * np.linspace(0, 1, n_total))
    a = min(n_att, n_total)
    e[:a] *= np.linspace(0, 1, a) ** 0.5
    return e


def lp(x, f, order=2):
    b, a = signal.butter(order, f / (SR / 2), "low")
    return signal.lfilter(b, a, x, axis=0)


def hp(x, f, order=2):
    b, a = signal.butter(order, f / (SR / 2), "high")
    return signal.lfilter(b, a, x, axis=0)


def bp(x, lo, hi, order=2):
    b, a = signal.butter(order, [lo / (SR / 2), hi / (SR / 2)], "band")
    return signal.lfilter(b, a, x, axis=0)


def reverb(x, seconds=2.4, mix=0.25, predelay=0.015, tone=6000):
    """Stereo convolution reverb with a synthetic, slightly different IR per side."""
    n = int(seconds * SR)
    t = np.arange(n) / SR
    out = np.zeros_like(x)
    for ch in range(2):
        ir = rng.standard_normal(n) * np.exp(-6.9 * t / seconds)
        ir = lp(ir, tone)
        ir[: int(predelay * SR)] = 0
        ir /= np.sqrt(np.sum(ir ** 2))
        wet = signal.fftconvolve(x[:, ch], ir)[: len(x)]
        out[:, ch] = wet
    return x * (1 - mix) + out * mix * 1.6


def sweep_filter(noise, f0, f1, q=1.2):
    """Band-pass with a centre that glides from f0 to f1 (state-variable filter)."""
    n = len(noise)
    fc = np.geomspace(f0, f1, n)
    g = np.tan(np.pi * fc / SR)
    k = 1 / q
    out = np.zeros(n)
    s1 = s2 = 0.0
    for i in range(n):
        hpv = (noise[i] - (k + g[i]) * s1 - s2) / (1 + k * g[i] + g[i] * g[i])
        bpv = g[i] * hpv + s1
        s1 = g[i] * hpv + bpv
        lpv = g[i] * bpv + s2
        s2 = g[i] * bpv + lpv
        out[i] = bpv
    return out


# ------------------------------------------------------------------ music

# One chord per bar (2 s). D – Bm – G – A, resolving to D under the end card.
D9 = [50, 57, 61, 64, 66]
Bm9 = [47, 54, 57, 61, 62]
G9 = [43, 50, 54, 57, 59]
A2 = [45, 52, 57, 59, 61]
ROOT = {id(D9): 38, id(Bm9): 35, id(G9): 31, id(A2): 33}
loop = [D9, Bm9, G9, A2]
# (start, end, chord): the last A is a one-second bar so D lands at 29 s with the end card.
chords = [(2 * k, 2 * k + 2, loop[k % 4]) for k in range(14)] + [(28, 29, A2), (29, DUR, D9)]


def pad_voice(f, n):
    t = np.arange(n) / SR
    x = np.zeros(n)
    for det in (-0.07, 0.0, 0.07):          # three slightly detuned voices
        ff = f * 2 ** (det / 12)
        for h in range(1, 7):
            x += np.sin(2 * np.pi * ff * h * t + rng.uniform(0, 6.28)) / h ** 1.6
    return x


def music():
    pad, keys, bass, drums, bells = buf(), buf(), buf(), buf(), buf()

    # Pad: long chords with soft cross-fades.
    for (a, b, ch) in chords:
        n = int((b - a + 0.6) * SR)
        x = sum(pad_voice(midi(m), n) for m in ch) / len(ch)
        att, rel = int(0.5 * SR), int(0.8 * SR)
        e = np.ones(n)
        e[:att] = np.linspace(0, 1, att) ** 1.5
        e[-rel:] = np.linspace(1, 0, rel) ** 1.5
        if a == 29:                      # the final chord rings out to silence
            e = np.exp(-np.linspace(0, 3.2, n)) * np.minimum(1, np.linspace(0, 8, n))
        place(pad, lp(x * e, 1800 if a < 29 else 2600), a - (0.25 if a else 0))
    # Gentle swell over the intro.
    ramp = np.clip(np.arange(N) / SR / 3.5, 0, 1)[:, None] ** 2
    pad *= 0.35 + 0.65 * ramp

    # Electric-piano arpeggio (FM), eighth notes from 4 s.
    def epiano(f, dur=1.1, vel=1.0):
        n = int(dur * SR)
        t = np.arange(n) / SR
        idx = 1.6 * np.exp(-t * 6) * vel
        x = np.sin(2 * np.pi * f * t + idx * np.sin(2 * np.pi * f * t))
        x += 0.25 * np.sin(2 * np.pi * 2 * f * t) * np.exp(-t * 9)
        return x * env(int(0.004 * SR), n, 5.5)

    pattern = [0, 2, 3, 4, 3, 2, 1, 2]
    for (a, b, ch) in chords:
        if a < 4 or a >= 29:
            continue
        tones = [m + 12 for m in ch]
        steps = int(round((b - a) / (BEAT / 2)))
        for s in range(steps):
            t = a + s * BEAT / 2
            if 19.0 <= t < 20.0:         # the break before the formats
                continue
            vel = 1.0 if s % 2 == 0 else 0.7
            place(keys, epiano(midi(tones[pattern[s % 8]]), vel=vel), t, 0.22 * vel,
                  pan=0.35 * np.sin(s * 1.3))
    # A few sparse notes over the opening icon.
    for t, m in [(0.3, 74), (0.9, 81), (1.5, 78), (2.4, 73), (3.0, 78)]:
        place(keys, epiano(midi(m), 2.2, 0.6), t, 0.18, pan=0.2)

    # Sub bass on the downbeat and the and-of-two, from 4 s.
    def bass_note(f, dur):
        n = int(dur * SR)
        t = np.arange(n) / SR
        x = np.sin(2 * np.pi * f * t) + 0.18 * np.sin(4 * np.pi * f * t)
        return x * env(int(0.01 * SR), n, 3.0)

    for (a, b, ch) in chords:
        if a < 4:
            continue
        r = ROOT[id(ch)]
        if a >= 29:
            place(bass, bass_note(midi(r), 4.5), a, 0.5)
            continue
        for off, d in [(0, 1.2), (1.5 * BEAT, 0.6)]:
            if a + off < b and not (19.0 <= a + off < 20.0):
                place(bass, bass_note(midi(r), d), a + off, 0.45 if a >= 8 else 0.3)

    # Drums from 8 s: half-time kick and clap, 16th shaker, a break at 19 s.
    def kick():
        n = int(0.45 * SR)
        t = np.arange(n) / SR
        f = 45 + 75 * np.exp(-t * 28)
        x = np.sin(2 * np.pi * np.cumsum(f) / SR) * np.exp(-t * 7)
        return x + 0.05 * hp(rng.standard_normal(n), 3000) * np.exp(-t * 120)

    def clap():
        n = int(0.35 * SR)
        t = np.arange(n) / SR
        x = bp(rng.standard_normal(n), 900, 3200)
        e = np.exp(-t * 18)
        for d in (0.0, 0.011, 0.022):    # three quick hits make a clap
            e += 0.6 * np.exp(-np.clip(t - d, 0, None) * 160) * (t >= d)
        return x * e * 0.5

    def shaker(vel):
        n = int(0.07 * SR)
        t = np.arange(n) / SR
        return hp(rng.standard_normal(n), 7000) * np.exp(-t * 60) * vel

    t = 8.0
    while t < 29.0 - 1e-6:
        bar_pos = (t - 8.0) % BAR
        in_break = 19.0 <= t < 20.0
        if not in_break:
            if abs(bar_pos) < 1e-6 or abs(bar_pos - 1.5 * BEAT) < 1e-6:
                place(drums, kick(), t, 0.55)
            if abs(bar_pos - 2 * BEAT) < 1e-6:
                place(drums, clap(), t, 0.32, pan=0.05)
        sixteenth = round((t - 8.0) / (BEAT / 4))
        if not in_break:
            vel = 0.5 if sixteenth % 2 else (0.9 if sixteenth % 4 == 2 else 0.35)
            place(drums, shaker(vel), t, 0.06, pan=0.4)
        t += BEAT / 4
    # Clap roll into the end card.
    for i in range(8):
        place(drums, clap(), 28.0 + i * BEAT / 4, 0.12 + 0.03 * i, pan=-0.1 + 0.03 * i)

    # Bell arpeggio, higher and brighter, while the formats are on screen.
    def bell(f, dur=1.6):
        n = int(dur * SR)
        t = np.arange(n) / SR
        x = np.sin(2 * np.pi * f * t + 0.9 * np.exp(-t * 4) * np.sin(2 * np.pi * 3.5 * f * t))
        return x * env(int(0.002 * SR), n, 4.5)

    for (a, b, ch) in chords:
        if not (20 <= a < 24):
            continue
        tones = [m + 24 for m in ch[1:]]
        for s in range(8):
            place(bells, bell(midi(tones[(s * 3) % 4])), a + s * BEAT / 2, 0.07, pan=-0.4 + 0.1 * s)

    # Swells: a riser into the app (7–8 s) and a reversed swell in the break (19–20 s).
    def riser(dur):
        n = int(dur * SR)
        x = sweep_filter(rng.standard_normal(n), 300, 6000, q=0.9)
        e = np.linspace(0, 1, n) ** 2.4
        return x * e
    place(pad, riser(1.0), 7.0, 0.05)
    place(pad, riser(1.0), 19.0, 0.06)
    place(pad, riser(1.0), 28.0, 0.05)

    pad = reverb(pad, 3.2, 0.35)
    keys = reverb(keys, 2.6, 0.32)
    bells = reverb(bells, 3.0, 0.45)
    drums = reverb(drums, 1.2, 0.12, tone=5000)

    # Duck the pad and keys a little under each kick, so the low end breathes.
    duck = np.ones(N)
    kicks = [b + off for b in np.arange(8.0, 29.0, BAR) for off in (0, 1.5 * BEAT)]
    for t in kicks:
        if 19.0 <= t < 20.0:
            continue
        i = int(t * SR)
        k = np.arange(int(0.35 * SR))
        j = min(N, i + len(k))
        duck[i:j] = np.minimum(duck[i:j], 1 - 0.35 * np.exp(-k[: j - i] / (0.09 * SR)))
    duck = duck[:, None]
    # The arc: light intro, a lift when the drums arrive, a dip at the break, peak on the formats.
    arc = np.interp(np.arange(N) / SR,
                    [0, 4, 7.8, 8.2, 18.8, 19.2, 19.9, 20.1, 24, 28.8, 29.2, DUR],
                    [1.0, 0.75, 0.75, 0.62, 0.62, 0.45, 0.45, 0.7, 0.62, 0.62, 0.9, 0.9])[:, None]
    lift = np.interp(np.arange(N) / SR, [0, 7.8, 8.2, 19.6, 20.1, 24, DUR], [0.8, 0.8, 1, 1, 1.15, 1, 1])[:, None]
    mix = (pad * 0.4 * arc + keys * 0.8) * duck + bass * 0.6 + drums * 1.0 + bells
    return mix * lift


# ------------------------------------------------------------------ sound effects

def whoosh(dur=0.7, f0=400, f1=3500, peak=0.45, sweep_pan=True):
    n = int(dur * SR)
    x = sweep_filter(rng.standard_normal(n), f0, f1, q=0.8)
    p = int(peak * n)
    e = np.concatenate([np.linspace(0, 1, p) ** 2, np.linspace(1, 0, n - p) ** 1.6])
    x = x * e
    if not sweep_pan:
        return x
    pan = np.linspace(-0.5, 0.5, n)
    l, r = np.cos((pan + 1) * np.pi / 4), np.sin((pan + 1) * np.pi / 4)
    return np.stack([x * l, x * r], axis=1) * np.sqrt(2)


def click():
    n = int(0.12 * SR)
    t = np.arange(n) / SR
    down = np.sin(2 * np.pi * 1900 * t) * np.exp(-t * 900) + 0.6 * np.sin(2 * np.pi * 240 * t) * np.exp(-t * 160)
    down += 0.4 * hp(rng.standard_normal(n), 4000) * np.exp(-t * 1400)
    up = np.zeros(n)
    k = int(0.065 * SR)
    up[k:] = 0.45 * (np.sin(2 * np.pi * 2300 * t[: n - k]) * np.exp(-t[: n - k] * 1100)
                     + 0.4 * hp(rng.standard_normal(n - k), 5000) * np.exp(-t[: n - k] * 1600))
    return down + up


def tick(f=2200, dur=0.05):
    n = int(dur * SR)
    t = np.arange(n) / SR
    return np.sin(2 * np.pi * f * t) * np.exp(-t * 140)


def pop(f0=320, f1=110, dur=0.18):
    n = int(dur * SR)
    t = np.arange(n) / SR
    f = f1 + (f0 - f1) * np.exp(-t * 30)
    return np.sin(2 * np.pi * np.cumsum(f) / SR) * np.exp(-t * 22)


def plink(f, dur=0.9):
    n = int(dur * SR)
    t = np.arange(n) / SR
    x = np.sin(2 * np.pi * f * t + 0.5 * np.exp(-t * 10) * np.sin(2 * np.pi * 2 * f * t))
    x += 0.2 * np.sin(2 * np.pi * 3 * f * t) * np.exp(-t * 14)
    return x * env(int(0.002 * SR), n, 6)


def shimmer(dur=2.6, notes=(86, 90, 93, 97, 100)):
    n = int(dur * SR)
    t = np.arange(n) / SR
    x = np.zeros(n)
    for i, m in enumerate(notes):
        trem = 0.75 + 0.25 * np.sin(2 * np.pi * (5 + i) * t + i)
        x += np.sin(2 * np.pi * midi(m) * t) * trem
    air = sweep_filter(rng.standard_normal(n), 2500, 9000, q=0.7) * 0.6
    e = np.minimum(1, t / 0.5) ** 2 * np.exp(-np.clip(t - 0.5, 0, None) * 1.8)
    return (x / len(notes) + air) * e


def boom(dur=2.5):
    n = int(dur * SR)
    t = np.arange(n) / SR
    f = 38 + 30 * np.exp(-t * 6)
    return np.sin(2 * np.pi * np.cumsum(f) / SR) * np.exp(-t * 2.2) * np.minimum(1, t / 0.01)


def sfx():
    stems = {k: buf() for k in ("whoosh", "mouse", "interface", "formats", "accents")}

    # Big moments: icon, end card.
    place(stems["accents"], shimmer(), 0.1, 0.22)
    place(stems["accents"], boom(), 0.3, 0.35)
    place(stems["accents"], shimmer(3.2, (74, 81, 85, 88, 90)), 29.0, 0.22)
    place(stems["accents"], boom(3.0), 29.1, 0.4)

    # Headlines and the window.
    for t in (3.8, 6.0, 19.5):
        place(stems["whoosh"], whoosh(0.8, 500, 4500, 0.55), t - 0.1, 0.10)
    place(stems["whoosh"], whoosh(1.1, 180, 2200, 0.5), 7.9, 0.16)        # window rises in
    place(stems["whoosh"], whoosh(1.0, 300, 2800, 0.7), 9.25, 0.09)       # files dragged in
    place(stems["whoosh"], whoosh(0.7, 2500, 400, 0.25), 18.7, 0.09)      # window leaves
    for i in range(3):                                                     # three promises
        place(stems["whoosh"], whoosh(0.6, 600, 5000, 0.5, False), 24.6 + 0.28 * i, 0.07,
              pan=-0.5 + 0.5 * i)

    # Mouse clicks: menu, JPEG, Save.
    for t in (12.6, 13.55, 15.8):
        place(stems["mouse"], click(), t, 0.32)

    # Interface: drop, rows, ticks of the checks, the menu, saved chime.
    place(stems["interface"], pop(), 10.35, 0.5)
    place(stems["interface"], tick(1400, 0.08), 10.35, 0.12)
    for i in range(5):
        place(stems["interface"], tick(2600 + 150 * i), 10.5 + 0.07 * i, 0.05, pan=-0.3)
        place(stems["interface"], tick(2900 + 150 * i), 13.9 + 0.07 * i, 0.04, pan=0.3)
    place(stems["interface"], tick(1800, 0.06), 12.65, 0.08)              # menu opens
    checks = [76, 78, 81, 85, 88]                                         # E F# A C# E, over the A chord
    for i, m in enumerate(checks):
        place(stems["interface"], plink(midi(m + 12)), 14.35 + 0.12 * i, 0.16, pan=0.35)
    place(stems["interface"], plink(midi(93), 1.4), 16.05, 0.17, pan=0.25)   # saved: A6 …
    place(stems["interface"], plink(midi(98), 1.8), 16.2, 0.17, pan=0.25)    # … to D7

    # Formats: each pill lands with a soft tick, then a bell runs across them.
    for k in range(11):
        place(stems["formats"], tick(1700 + 60 * k, 0.04), 20.05 + 0.055 * k, 0.05, pan=-0.6 + 0.12 * k)
    run = [74, 76, 78, 81, 83, 86, 88, 90, 93, 95, 98]                    # D-major pentatonic
    for k, m in enumerate(run):
        place(stems["formats"], plink(midi(m), 0.7), 21.6 + 0.11 * k, 0.09, pan=-0.6 + 0.12 * k)

    stems["whoosh"] *= 3.2
    stems["mouse"] *= 1.0
    stems["formats"] *= 1.3
    stems["interface"] *= 0.75
    stems["accents"] *= 0.45
    stems["interface"] = reverb(stems["interface"], 1.4, 0.2)
    stems["formats"] = reverb(stems["formats"], 1.8, 0.3)
    stems["accents"] = reverb(stems["accents"], 3.5, 0.4)
    stems["mouse"] = reverb(stems["mouse"], 0.6, 0.06)
    return stems


def write(name, x):
    x = np.clip(x, -1, 1)
    wavfile.write(os.path.join(OUT, name + ".wav"), SR, (x * 32767).astype(np.int16))


m = music()
fx = sfx()

# Level everything together: aim for about -16 LUFS overall with headroom on the peaks.
MUSIC = 0.30     # music bed sits under the effects
MASTER = float(os.environ.get("MASTER", "1.7"))
m = m * MUSIC
total = m + sum(fx.values())
gain = MASTER
print("mix peak %.2f" % (np.max(np.abs(total)) * gain))
write("music", m * gain)
for k, v in fx.items():
    write("sfx-" + k, v * gain)
write("mix-preview", total * gain)

