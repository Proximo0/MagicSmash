#!/usr/bin/env python3
"""HORDE & HEARTH nature sounds (28 Dec 2026, round 6): the weather, the water and the animals, synthesised here from
noise and oscillators (numpy + ffmpeg). No recording or sample from outside: the sounds are ours, like every other
sound in the game (realm/client/audio/sfx/SOURCES.md).

REGENERATE
    python3 tools/sfx/nature.py              # writes realm/client/audio/nature/*.ogg
    python3 tools/sfx/nature.py brook frog_1 # only these
The same seed gives the same sound.

Loops (seamless: rendered past their length, the end folded over the start), played by FieldNature under the music at
the settings screen's AMBIENCE volume, each faded in and out by the hour, the weather and where the hero stands:
    rain_light   a soft hiss and scattered drops on leaves
    rain_heavy   a downpour: a dense roar, drops close by, water running off
    wind         gusts that rise and fall, a thin whistle on the strongest
    brook        a shallow stream babbling over stones (placed at the nearest brook: louder as she nears it)
    night        crickets near and far, and a tree cricket's trill
One-shots (a few of each, picked at random):
    frog_1..3    a small frog's two-part ribbit (played when a frog on screen swells its throat)
    frog_deep    a big frog's low rolling croak
    plop         a frog or a fish going into the water
    bird_1..5    songbirds by day: a falling trill, a whistled phrase, two clear notes, a wren's chatter, a fluting
    owl_1..2     an owl at night: the long hoot and its quaver, and a short pair
"""
import os
import subprocess
import sys
import tempfile
import wave
import zlib

import numpy as np

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from sfx import SR, at, biquad, osc, reverb, sweep, tt  # noqa: E402
from ambience import shaped, wander  # noqa: E402

SEED = 2812
FOLD = 2.5
OUT = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "..", "realm", "client", "audio", "nature")
## Loops: length (s) and RMS. The client sets each one's level; these keep them even with the ambience beds (0.09).
LOOP_SECS = {"rain_light": 14.0, "rain_heavy": 14.0, "wind": 20.0, "brook": 12.0, "night": 16.0}
LOOP_RMS = 0.09
ONESHOT_PEAK = 0.7


def burst_env(k, tau):
    return np.exp(-np.arange(k) / max(tau, 1.0))


def drops(rng, secs, rate, lo, hi, size=1.0):
    """Rain drops: `rate` a second, each a 2 to 7 ms tick of noise rung at lo..hi Hz; most faint, a few close."""
    out = np.zeros(int(secs * SR))
    n = rng.poisson(rate * secs)
    for t in rng.uniform(0, secs - 0.02, n):
        k = int(rng.uniform(0.002, 0.007) * SR)
        i = int(t * SR)
        f = np.exp(rng.uniform(np.log(lo), np.log(hi)))
        tick = rng.uniform(-1, 1, k) * 0.4 + np.sin(2 * np.pi * f * np.arange(k) / SR)
        out[i:i + k] += tick * burst_env(k, k * 0.25) * rng.uniform(0.05, 1.0) ** 3 * size
    return out


def plinks(rng, secs, rate, size=1.0):
    """Drops on leaves and puddles: a short ringing tone that falls a little."""
    out = np.zeros(int(secs * SR))
    for t in rng.uniform(0, secs - 0.05, rng.poisson(rate * secs)):
        n = rng.uniform(0.012, 0.03)
        f0 = rng.uniform(1300, 3800)
        v = osc(sweep(f0, f0 * 0.82, n)) * burst_env(int(n * SR), n * SR * 0.25)
        i = int(t * SR)
        out[i:i + len(v)] += v[:len(out) - i] * rng.uniform(0.1, 1.0) ** 2 * size
    return out


def rain_light(rng, n):
    bed = shaped(rng, n, 1800, 9000, -0.6) * wander(rng, n, 0.09, 0.35) * 0.5
    bed += shaped(rng, n, 500, 2600, -1.2) * 0.18
    bed += drops(rng, n, 55, 2500, 7000, 0.5)
    bed += plinks(rng, n, 4.0, 0.25)
    return biquad(bed, "lp", 9000, 0.7)


def rain_heavy(rng, n):
    bed = shaped(rng, n, 350, 8000, -0.7) * wander(rng, n, 0.12, 0.3)
    bed += shaped(rng, n, 70, 450, -1.0) * wander(rng, n, 0.05, 0.4) * 0.45
    bed += drops(rng, n, 220, 1500, 6500, 0.7)
    bed += plinks(rng, n, 9.0, 0.3)
    # Water running off a roof edge or a branch: a trickle that comes and goes.
    bed += shaped(rng, n, 600, 1800, -0.5) * wander(rng, n, 0.25, 0.9) ** 3 * 0.25
    return biquad(bed, "lp", 7500, 0.7)


def wind(rng, n):
    gust = wander(rng, n, 0.045, 0.85) ** 2
    low = shaped(rng, n, 60, 500, -1.8) * (0.35 + 0.65 * gust)
    mid = shaped(rng, n, 300, 1600, -1.2) * gust ** 1.5 * 0.55
    # A thin whistle on the strongest gusts: narrow bands of noise round two moving notes.
    w = rng.standard_normal(int(n * SR))
    whistle = biquad(w, "bp", rng.uniform(620, 760), 28.0) + biquad(w, "bp", rng.uniform(980, 1150), 30.0) * 0.6
    whistle = whistle / (np.abs(whistle).max() + 1e-9) * gust ** 4 * 0.18
    leaves = shaped(rng, n, 2000, 7000, -0.8) * gust ** 2 * wander(rng, n, 0.6, 0.6) * 0.12
    return low + mid + whistle + leaves


def brook(rng, n):
    """Babble: hundreds of small bubbles a second, each a sine that rings and rises in pitch as it dies (a bubble
    closing), in clusters that come and go, over a soft wash."""
    total = int(n * SR)
    out = np.zeros(total)
    busy = wander(rng, n, 0.7, 0.7)
    count = int(170 * n)
    ts = rng.uniform(0, n - 0.08, count)
    for t in ts:
        i = int(t * SR)
        if rng.uniform() > busy[i]:
            continue
        f0 = np.exp(rng.uniform(np.log(350), np.log(1700)))
        d = rng.uniform(0.012, 0.05) * (900.0 / f0) ** 0.5
        k = int(d * SR)
        x = np.arange(k) / SR
        f = f0 * (1 + rng.uniform(0.6, 2.2) * x / d)
        ph = 2 * np.pi * np.cumsum(f) / SR
        v = np.sin(ph) * np.exp(-x / (d * 0.3)) * (1 - np.exp(-x / 0.0015))
        out[i:i + k] += v[:total - i] * rng.uniform(0.15, 1.0) ** 2 * (f0 / 900.0) ** -0.3
    wash = shaped(rng, n, 250, 4500, -1.0) * wander(rng, n, 0.3, 0.4) * 0.12
    low = shaped(rng, n, 60, 260, -1.0) * 0.08
    return biquad(out * 0.5 + wash + low, "lp", 6000, 0.7)


def cricket(rng, n, fc, period, pulses, size):
    """One cricket: a chirp of `pulses` short pulses on a carrier `fc`, every `period` s (a little loose)."""
    total = int(n * SR)
    out = np.zeros(total)
    t = rng.uniform(0, period)
    pulse_s = rng.uniform(0.012, 0.018)
    gap_s = rng.uniform(0.028, 0.038)
    k = int(pulse_s * SR)
    shape = np.sin(np.pi * np.arange(k) / k) ** 2
    car = np.sin(2 * np.pi * fc * np.arange(k) / SR) * (1 + 0.15 * np.sin(2 * np.pi * fc * 0.5 * np.arange(k) / SR))
    while t < n - 0.3:
        for p in range(pulses):
            i = int((t + p * gap_s) * SR)
            out[i:i + k] += (car * shape)[:total - i] * size
        t += period * rng.uniform(0.92, 1.08)
    return out


def night(rng, n):
    bed = np.zeros(int(n * SR))
    # Near and far crickets, each its own pitch and pace; the far ones dull.
    for fc, period, pulses, size, far in ((4300, 0.62, 3, 0.55, False), (4700, 0.81, 4, 0.4, False), (3900, 0.5, 3, 0.3, True),
                                          (5100, 0.95, 2, 0.25, True), (4500, 0.71, 3, 0.2, True)):
        c = cricket(rng, n, fc * rng.uniform(0.97, 1.03), period, pulses, size)
        bed += biquad(c, "lp", 3000, 0.7) * 1.4 if far else c
    # A tree cricket's soft trill far off: a steady pulse that swells and fades.
    tr = osc(2850 + np.zeros(len(bed))) * (0.5 + 0.5 * np.sign(np.sin(2 * np.pi * 48 * tt(n)))) * wander(rng, n, 0.08, 0.8) * 0.04
    bed += biquad(tr, "lp", 3200, 0.7)
    # The night air.
    bed += shaped(rng, n, 80, 700, -1.5) * 0.08
    return bed


LOOPS = {"rain_light": rain_light, "rain_heavy": rain_heavy, "wind": wind, "brook": brook, "night": night}


def ribbit(rng, f0, rasp, secs=(0.09, 0.11)):
    """A small frog: two syllables of a buzzy voice (pulses at f0) through a frog's formants, raspy (amplitude
    pulses at `rasp` Hz), the second a little higher and longer."""
    out = np.zeros(int(0.5 * SR))
    for j, (d, up) in enumerate(((secs[0], 1.0), (secs[1], 1.12))):
        k = int(d * SR)
        x = np.arange(k) / SR
        f = f0 * up * (1 + 0.12 * x / d)
        ph = np.cumsum(f) / SR
        buzz = (np.mod(ph, 1.0) < 0.35).astype(float) - 0.35
        v = biquad(buzz, "bp", 900 * up, 3.0) + biquad(buzz, "bp", 2100 * up, 4.0) * 0.5
        v *= 0.55 + 0.45 * np.sign(np.sin(2 * np.pi * rasp * x))
        v *= np.sin(np.pi * x / d) ** 0.7
        out += at(v, 0.02 + j * (secs[0] + 0.05), len(out))
    # A hard pulse leaks hiss to the top of the range: a frog's voice stops by about 3.5 kHz.
    return biquad(biquad(out, "lp", 3500, 0.7), "lp", 3500, 0.7)


def frog_deep(rng):
    d = 0.65
    k = int(d * SR)
    x = np.arange(k) / SR
    f = 95 * (1 - 0.08 * x / d)
    buzz = (np.mod(np.cumsum(f) / SR, 1.0) < 0.3).astype(float) - 0.3
    v = biquad(buzz, "bp", 260, 3.0) + biquad(buzz, "bp", 520, 4.0) * 0.6 + biquad(buzz, "lp", 180, 0.7) * 0.8
    v *= 0.5 + 0.5 * np.sin(2 * np.pi * 19 * x) ** 2
    v *= np.minimum(1.0, x / 0.06) * np.minimum(1.0, (d - x) / 0.2)
    return biquad(v, "lp", 1500, 0.7)


def plop(rng):
    d = 0.2
    v = osc(sweep(rng.uniform(380, 520), rng.uniform(900, 1300), d, 0.6)) * np.exp(-tt(d) / 0.035)
    splash = rng.standard_normal(int(0.25 * SR)) * np.exp(-tt(0.25) / 0.05) * 0.35
    out = np.zeros(int(0.3 * SR))
    out += at(biquad(splash, "bp", 2400, 0.8), 0.0, len(out))
    out += at(v, 0.012, len(out))
    return out


def note(f0, f1, d, vib=0.0, vib_hz=0.0, harm=0.08):
    """A whistled note gliding f0 -> f1 over d s, with a quick vibrato and a touch of its octave."""
    k = int(d * SR)
    f = np.linspace(f0, f1, k) * (1 + vib * np.sin(2 * np.pi * vib_hz * np.arange(k) / SR))
    ph = 2 * np.pi * np.cumsum(f) / SR
    return (np.sin(ph) + harm * np.sin(2 * ph)) * np.sin(np.pi * np.arange(k) / k) ** 1.5


def phrase(notes, length=2.0):
    out = np.zeros(int(length * SR))
    for t, v in notes:
        out += at(v, t, len(out))
    return out


def bird_1(rng):
    # A falling trill (a warbler): a dozen quick notes stepping down.
    ns, t = [], 0.05
    for i in range(13):
        f = 4300 - i * 110 + rng.uniform(-60, 60)
        ns.append((t, note(f, f * 0.86, 0.045, harm=0.04)))
        t += 0.062
    return phrase(ns, 1.2)


def bird_2(rng):
    # A whistled phrase (a robin's), notes up and down with a warble.
    ns, t = [], 0.05
    for f0, f1, d in ((2600, 3200, 0.12), (3400, 2900, 0.1), (2400, 2400, 0.16), (3600, 3100, 0.09), (2900, 3500, 0.14)):
        ns.append((t, note(f0, f1, d, 0.03, 38)))
        t += d + rng.uniform(0.06, 0.12)
    return phrase(ns, 1.6)


def bird_3(rng):
    # Two clear notes, the second lower (a chickadee's "fee-bee").
    return phrase([(0.05, note(3950, 3900, 0.28, harm=0.02)), (0.42, note(3420, 3300, 0.32, 0.01, 30, 0.02))], 1.0)


def bird_4(rng):
    # A wren's chatter: fast chips at one pitch, then a run.
    ns, t = [], 0.03
    for i in range(9):
        ns.append((t, note(5200, 4400, 0.022, harm=0.15)))
        t += 0.045
    for i in range(6):
        f = 3600 + 160 * i
        ns.append((t, note(f, f * 1.1, 0.035)))
        t += 0.05
    return phrase(ns, 1.0)


def bird_5(rng):
    # A blackbird's fluting: mellow, low for a songbird, notes that slur.
    ns, t = [], 0.05
    for f0, f1, d in ((1900, 2300, 0.18), (2300, 2050, 0.14), (2600, 2600, 0.1), (2100, 1750, 0.24)):
        ns.append((t, note(f0, f1, d, 0.015, 7, 0.2)))
        t += d + 0.05
    return phrase(ns, 1.5)


def hoot(f, d, quaver=0.0):
    k = int(d * SR)
    x = np.arange(k) / SR
    ff = f * (1 - 0.06 * x / d) * (1 + 0.004 * np.sin(2 * np.pi * 5 * x))
    ph = 2 * np.pi * np.cumsum(ff) / SR
    v = np.sin(ph) + 0.12 * np.sin(2 * ph)
    if quaver > 0:
        v *= 1 - 0.5 * (0.5 + 0.5 * np.sin(2 * np.pi * quaver * x))
    return v * np.minimum(1.0, x / 0.05) * np.minimum(1.0, (d - x) / 0.12) ** 1.5


def owl_1(rng):
    # The long call: hooo ... (a pause) hu, hu-hoo-oo-oo.
    out = phrase([(0.05, hoot(410, 0.7)), (1.6, hoot(400, 0.12)), (1.95, hoot(405, 0.14)), (2.18, hoot(400, 0.9, 9.0))], 3.4)
    breath = biquad(np.random.default_rng(5).standard_normal(len(out)), "bp", 420, 2.0) * np.abs(out) * 0.25
    return biquad(out + breath, "lp", 1400, 0.7)


def owl_2(rng):
    out = phrase([(0.05, hoot(380, 0.28)), (0.5, hoot(372, 0.42))], 1.2)
    return biquad(out, "lp", 1300, 0.7)


ONESHOTS = {
    "frog_1": lambda r: ribbit(r, 260, 62),
    "frog_2": lambda r: ribbit(r, 300, 70, (0.08, 0.12)),
    "frog_3": lambda r: ribbit(r, 230, 55, (0.1, 0.1)),
    "frog_deep": frog_deep,
    "plop": plop,
    "bird_1": bird_1, "bird_2": bird_2, "bird_3": bird_3, "bird_4": bird_4, "bird_5": bird_5,
    "owl_1": owl_1, "owl_2": owl_2,
}
## Outdoors: a little space round the calls (dry for the frogs, which are close).
ROOM = {"bird": 0.18, "owl": 0.3, "frog": 0.08, "plop": 0.05}


def render(name, seed=SEED):
    rng = np.random.default_rng([seed, zlib.crc32(name.encode())])
    if name in LOOPS:
        secs = LOOP_SECS[name]
        x = LOOPS[name](rng, secs + FOLD)
        head, tail = int(secs * SR), int(FOLD * SR)
        fade = np.linspace(0, 1, tail)
        out = x[:head].copy()
        out[:tail] = out[:tail] * np.sqrt(fade) + x[head:head + tail] * np.sqrt(1 - fade)
        out = out * (LOOP_RMS / (np.sqrt((out ** 2).mean()) + 1e-9))
        return np.tanh(out / 0.8) * 0.8
    x = ONESHOTS[name](rng)
    room = next((v for k, v in ROOM.items() if name.startswith(k)), 0.1)
    x = reverb(x, room, 0.8, 0.5)
    k = min(len(x), int(0.01 * SR))
    x[-k:] *= np.linspace(1, 0, k)
    return x / (np.abs(x).max() + 1e-9) * ONESHOT_PEAK


def main(argv):
    os.makedirs(OUT, exist_ok=True)
    want = argv or (list(LOOPS) + list(ONESHOTS))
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
            subprocess.run(["ffmpeg", "-v", "error", "-y", "-i", wav, "-map_metadata", "-1", "-fflags", "+bitexact", "-flags:a", "+bitexact", "-c:a", "libvorbis",
                            "-q:a", "2" if name in LOOPS else "3", os.path.join(OUT, name + ".ogg")], check=True)
    kb = sum(os.path.getsize(os.path.join(OUT, n + ".ogg")) for n in want) // 1024
    print("NATURE ok sounds=%d kb=%d" % (len(want), kb))


if __name__ == "__main__":
    main(sys.argv[1:])
