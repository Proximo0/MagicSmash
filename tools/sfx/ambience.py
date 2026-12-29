#!/usr/bin/env python3
"""HORDE & HEARTH ambience beds: one seamless loop for each field, the town and a glade. Python 3 + numpy (+ ffmpeg).

REGENERATE
    python3 tools/sfx/ambience.py            # writes realm/client/audio/ambience/amb_<name>.ogg
    python3 tools/sfx/ambience.py wood town  # only these
The same seed gives the same sound. Each bed is a noise floor shaped in the frequency domain (wind, water, hum) with
seeded events laid over it (creaks, crows, drips, frogs, gusts, chains, embers, the smith's hammer), rendered past
its length and folded so its end crossfades into its start. The client's Music autoload plays it under the music at
the settings screen's AMBIENCE volume. Tone: dark, lonely, a little uneasy.
"""
import os
import subprocess
import sys
import tempfile
import wave
import zlib

import numpy as np

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import sfx  # noqa: E402  (its building blocks; same rate)
from sfx import SR, at, biquad, env, metal, osc, sweep, thump, tt  # noqa: E402

SEED = 1337
SECS = 24.0
FOLD = 3.0
RMS = 0.09
LEVEL = {"town": 0.6}  # a bed that sits lower than the rest (the hearth is in the room with you all the time)
OUT = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "..", "realm", "client", "audio", "ambience")


def shaped(rng, secs, lo, hi, tilt=-1.0):
    """Noise with a band lo..hi Hz and a spectral tilt (dB per octave / 3), shaped in one FFT."""
    n = int(secs * SR)
    spec = np.fft.rfft(rng.standard_normal(n))
    f = np.fft.rfftfreq(n, 1 / SR)
    g = np.where((f >= lo) & (f <= hi), (np.maximum(f, 1.0) / lo) ** (tilt / 2), 0.0)
    edge = 0.15
    g *= np.clip((f - lo * (1 - edge)) / (lo * edge * 2 + 1e-9), 0, 1) * np.clip((hi * (1 + edge) - f) / (hi * edge * 2), 0, 1)
    x = np.fft.irfft(spec * g, n)
    return x / (np.abs(x).max() + 1e-9)


def lfo(secs, rate, phase=0.0, depth=0.5):
    """1 - depth .. 1, slowly."""
    return 1 - depth * (0.5 + 0.5 * np.sin(2 * np.pi * rate * tt(secs) + phase))


def wander(rng, secs, rate, depth=0.6):
    """A smooth random gain curve (sum of a few slow sines)."""
    t = tt(secs)
    g = np.zeros(len(t))
    for k in range(4):
        g += np.sin(2 * np.pi * rate * (k + 1) * 0.73 * t + rng.uniform(0, 6.28)) / (k + 1)
    g = (g - g.min()) / (g.max() - g.min() + 1e-9)
    return 1 - depth + depth * g


def times(rng, total, mean_gap, lo=0.3):
    """Random event times over `total` s with about `mean_gap` s between them."""
    out, t = [], rng.uniform(0.0, mean_gap)
    while t < total - lo:
        out.append(t)
        t += rng.exponential(mean_gap) + lo
    return out


def creak(rng):
    n = rng.uniform(0.5, 1.1)
    f0 = rng.uniform(90, 160)
    s = osc(sweep(f0, f0 * rng.uniform(0.7, 1.3), n) * (1 + 0.25 * np.sin(2 * np.pi * rng.uniform(20, 40) * tt(n))), "saw")
    return biquad(s, "bp", rng.uniform(500, 900), 4.0) * np.sin(np.pi * tt(n) / n) ** 2


def caw(rng):
    out = np.zeros(int(1.4 * SR))
    for k in range(rng.integers(1, 4)):
        n = 0.22
        f = sweep(rng.uniform(1100, 1400), rng.uniform(700, 850), n)
        v = osc(f, "saw") * (0.6 + 0.4 * osc(f * 0.5, "square"))
        v = biquad(v, "bp", 1500, 1.5) * env(int(n * SR), 0.01, 0.12, 2.0)
        out += at(v, k * 0.34, len(out))
    return out


def drip(rng):
    n = 0.18
    f = sweep(rng.uniform(1200, 2200), 500, n, 0.4)
    return osc(f) * env(int(n * SR), 0.001, 0.05)


def croak(rng):
    n = rng.uniform(0.25, 0.45)
    pulses = 0.5 + 0.5 * np.sign(np.sin(2 * np.pi * rng.uniform(28, 40) * tt(n)))
    v = osc(rng.uniform(90, 140) + np.zeros(int(n * SR)), "square") * pulses
    return biquad(v, "bp", 420, 2.0) * np.sin(np.pi * tt(n) / n)


def clink(rng):
    out = np.zeros(int(1.2 * SR))
    for k in range(rng.integers(2, 5)):
        c = sfx.Ctx(int(rng.integers(1 << 30)), "clink")
        out += at(metal(c, rng.uniform(900, 1500), 0.5, 0.12) * 0.5, k * rng.uniform(0.08, 0.2), len(out))
    return out


def crackle(rng, secs, rate, size=1.0, top=2600):
    """Ember pops heard from across the room: `rate` a second, most of them faint, each a short dull tick that
    dies away (band 400 to `top` Hz). Not a hiss of raw clicks: that was harsh and it was the whole bed.
    Softened 28 Dec 2026 (Curtis: soften the crackling): the hearth and the edge now pop half as loud, less often,
    and duller (`top` 1500 Hz)."""
    out = np.zeros(int(secs * SR))
    for t in times(rng, secs, 1.0 / rate, 0.05):
        seg = out[int(t * SR):int(t * SR) + int(rng.uniform(0.008, 0.03) * SR)]
        k = len(seg)
        if k < 16:
            continue
        seg += rng.uniform(-1, 1, k) * np.exp(-np.arange(k) / (k * rng.uniform(0.12, 0.3))) * rng.uniform(0.2, 1.0) ** 2 * size
    return biquad(biquad(biquad(out, "hp", 400, 0.7), "lp", top, 0.7), "lp", top, 0.7)


def hammer(rng):
    c = sfx.Ctx(int(rng.integers(1 << 30)), "anvil")
    ring = metal(c, rng.uniform(600, 700), 0.9, 0.25, (1.0, 2.31, 3.9, 5.1)) * 0.6
    return ring + at(thump(220, 90, 0.15, 0.04) * 0.4, 0, len(ring))


def bell(rng):
    c = sfx.Ctx(int(rng.integers(1 << 30)), "bell")
    return metal(c, rng.uniform(180, 230), 3.0, 1.2, (1.0, 2.0, 2.4, 3.0, 4.5))


def lay(bed, rng, total, gap, make, gain, lo=0.5, hi=1.0):
    for t in times(rng, total, gap):
        bed += at(make(rng) * gain * rng.uniform(lo, hi), t, len(bed))


def road(rng, n):
    bed = shaped(rng, n, 80, 1800, -1.5) * wander(rng, n, 0.05, 0.6) * 0.35
    crick = osc(4400 + np.zeros(int(n * SR))) * (0.5 + 0.5 * np.sign(np.sin(2 * np.pi * 15 * tt(n)))) * wander(rng, n, 0.2, 0.9) * 0.04
    bed += crick
    bed += at(bell(rng) * 0.06, rng.uniform(4.0, n - 8.0), len(bed))  # one far bell a loop, faint
    lay(bed, rng, n, 9.0, caw, 0.08, 0.3, 0.6)
    return bed


def wood(rng, n):
    bed = shaped(rng, n, 150, 3000, -1.2) * wander(rng, n, 0.07, 0.7) * 0.32
    bed += shaped(rng, n, 40, 200, -1.0) * 0.12
    lay(bed, rng, n, 3.5, creak, 0.22)
    lay(bed, rng, n, 8.0, caw, 0.16)
    return bed


def marsh(rng, n):
    bed = shaped(rng, n, 60, 900, -1.5) * wander(rng, n, 0.04, 0.5) * 0.25
    bed += shaped(rng, n, 2500, 7000, 0.0) * wander(rng, n, 0.3, 0.95) * 0.04
    lay(bed, rng, n, 0.9, drip, 0.12, 0.3, 1.0)
    lay(bed, rng, n, 2.2, croak, 0.2)
    return bed


def peaks(rng, n):
    bed = shaped(rng, n, 200, 2400, -0.8) * wander(rng, n, 0.09, 0.85) * 0.42
    bed += shaped(rng, n, 30, 160, -1.0) * wander(rng, n, 0.05, 0.6) * 0.2
    howl = osc(sweep(520, 610, n) * (1 + 0.04 * np.sin(2 * np.pi * 0.13 * tt(n)))) * wander(rng, n, 0.06, 1.0) * 0.035
    return bed + howl


def tower(rng, n):
    t = tt(n)
    drone = (np.sin(2 * np.pi * 55 * t) + 0.7 * np.sin(2 * np.pi * 55.4 * t) + 0.4 * np.sin(2 * np.pi * 82.4 * t)) * 0.12
    drone *= lfo(n, 1 / 8.0, 0.0, 0.35)
    bed = drone + shaped(rng, n, 100, 1200, -1.5) * 0.1
    lay(bed, rng, n, 6.0, clink, 0.12)
    lay(bed, rng, n, 9.0, creak, 0.12)
    return bed


def edge(rng, n):
    bed = shaped(rng, n, 120, 2200, -1.0) * wander(rng, n, 0.06, 0.7) * 0.3
    bed += shaped(rng, n, 25, 90, -1.0) * lfo(n, 1 / 6.0, 1.0, 0.6) * 0.3
    bed += crackle(rng, n, 1.0, 0.1, 1500)
    return bed


def town(rng, n):
    # The hearth: a low glow that breathes, with a pop now and then.
    bed = shaped(rng, n, 70, 700, -2.0) * wander(rng, n, 0.7, 0.45) * 0.1 + crackle(rng, n, 1.6, 0.11, 1500)
    bed += shaped(rng, n, 60, 400, -1.0) * 0.12
    murmur = shaped(rng, n, 250, 900, -0.5) * wander(rng, n, 0.6, 0.9) * wander(rng, n, 0.05, 0.6) * 0.08
    bed += murmur
    lay(bed, rng, n, 5.0, hammer, 0.12, 0.4, 0.8)
    lay(bed, rng, n, 12.0, caw, 0.05, 0.3, 0.6)
    return bed


def chirp(rng):
    """A small bird: two to five quick notes that fall or rise."""
    out = np.zeros(int(1.2 * SR))
    f0 = rng.uniform(2600, 4200)
    gap = rng.uniform(0.09, 0.16)
    for k in range(rng.integers(2, 6)):
        n = rng.uniform(0.05, 0.09)
        f = sweep(f0 * rng.uniform(0.95, 1.08), f0 * rng.uniform(0.75, 1.2), n)
        out += at(osc(f) * np.sin(np.pi * tt(n) / n) ** 2, k * gap, len(out))
    return out


def cuckoo(rng):
    """A far bird's two soft notes, the second a third lower."""
    out = np.zeros(int(1.2 * SR))
    for k, f in enumerate((660.0, 550.0)):
        n = 0.22
        v = osc(f + np.zeros(int(n * SR))) * np.sin(np.pi * tt(n) / n) ** 2
        out += at(biquad(v, "lp", 1200, 0.7), k * 0.34, len(out))
    return out


def plop(rng):
    """A fish rises."""
    n = 0.22
    return osc(sweep(rng.uniform(500, 700), rng.uniform(180, 240), n, 0.5)) * env(int(n * SR), 0.002, 0.06)


def glade(rng, n):
    # A sheltered place: leaves in a light wind, water lapping at a bank, small birds near and far, a fish rising.
    bed = shaped(rng, n, 400, 5000, -0.8) * wander(rng, n, 0.08, 0.75) * 0.22
    bed += shaped(rng, n, 150, 900, -1.5) * lfo(n, 1 / 3.1, 0.0, 0.7) * wander(rng, n, 0.11, 0.5) * 0.12
    lay(bed, rng, n, 1.6, chirp, 0.07, 0.3, 1.0)
    lay(bed, rng, n, 11.0, cuckoo, 0.05, 0.5, 0.9)
    lay(bed, rng, n, 6.0, plop, 0.08, 0.4, 1.0)
    lay(bed, rng, n, 7.0, croak, 0.05, 0.3, 0.7)
    return bed


BEDS = {"road": road, "wood": wood, "marsh": marsh, "peaks": peaks, "tower": tower, "edge": edge, "town": town, "glade": glade}


def render(name, seed=SEED):
    rng = np.random.default_rng([seed, zlib.crc32(name.encode())])
    x = BEDS[name](rng, SECS + FOLD)
    head, tail = int(SECS * SR), int(FOLD * SR)
    fade = np.linspace(0, 1, tail)
    out = x[:head].copy()
    # The part past the end fades out over the start while the start fades in: the loop has no seam.
    out[:tail] = out[:tail] * np.sqrt(fade) + x[head:head + tail] * np.sqrt(1 - fade)
    # Even loudness across beds (RMS), with a soft ceiling for the pops and hammer strikes.
    out = out * (RMS * LEVEL.get(name, 1.0) / (np.sqrt((out ** 2).mean()) + 1e-9))
    return np.tanh(out / 0.8) * 0.8


def main(argv):
    os.makedirs(OUT, exist_ok=True)
    want = argv or list(BEDS)
    with tempfile.TemporaryDirectory() as tmp:
        for name in want:
            x = render(name)
            wav = os.path.join(tmp, name + ".wav")
            pcm = np.clip(np.round(x * 32767), -32768, 32767).astype("<i2")
            with wave.open(wav, "wb") as w:
                w.setnchannels(1)
                w.setsampwidth(2)
                w.setframerate(SR)
                w.writeframes(pcm.tobytes())
            subprocess.run(["ffmpeg", "-v", "error", "-y", "-i", wav, "-map_metadata", "-1", "-c:a", "libvorbis", "-q:a", "1",
                            os.path.join(OUT, "amb_%s.ogg" % name)], check=True)
    kb = sum(os.path.getsize(os.path.join(OUT, "amb_%s.ogg" % n)) for n in want) // 1024
    print("AMBIENCE ok beds=%d kb=%d" % (len(want), kb))


if __name__ == "__main__":
    main(sys.argv[1:])
