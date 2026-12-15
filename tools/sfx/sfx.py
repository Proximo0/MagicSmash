#!/usr/bin/env python3
"""HORDE & HEARTH sound effects, synthesised from noise, oscillators, envelopes and filters. Python 3 + numpy only.

REGENERATE
    python3 tools/sfx/sfx.py            # writes realm/client/audio/sfx/<name>.wav (16-bit mono 44.1 kHz)
    python3 tools/sfx/sfx.py --list     # prints the sound names
    python3 tools/sfx/sfx.py hit_1 bell # only these
    python3 tools/sfx/sfx.py --seed=7 --out=DIR
The same seed gives byte-identical files (each sound seeds its own generator from the seed and its name).
After adding or changing a sound, open the Godot project once so the .import file of a new WAV is made, and add the
name to FieldSound / the hook table in realm/client/field/field_sound.gd. Tone: dark, occult, gritty.
"""
import os
import sys
import wave
import zlib

import numpy as np

SR = 44100
SEED = 1337
MAX_SECS = 2.4


# ---------------------------------------------------------------- building blocks
class Ctx:
    def __init__(self, seed, name):
        self.rng = np.random.default_rng([seed, zlib.crc32(name.encode())])

    def noise(self, secs):
        return self.rng.uniform(-1.0, 1.0, int(secs * SR))


def tt(secs):
    return np.arange(int(secs * SR)) / SR


def env(n, attack=0.002, decay=0.1, curve=3.0):
    """Linear attack, then exponential-ish decay over the rest (decay is the time to fall by e^-curve)."""
    t = np.arange(n) / SR
    a = np.minimum(1.0, t / max(attack, 1e-4))
    return a * np.exp(-curve * t / max(decay, 1e-3))


def sweep(f0, f1, secs, power=1.0):
    """Frequency track from f0 to f1 (power > 1 bends it late)."""
    n = int(secs * SR)
    u = (np.arange(n) / max(n - 1, 1)) ** power
    return f0 + (f1 - f0) * u


def osc(freq, kind="sine", phase0=0.0):
    freq = np.asarray(freq, dtype=float)
    ph = phase0 + 2 * np.pi * np.cumsum(freq) / SR
    if kind == "sine":
        return np.sin(ph)
    if kind == "square":
        return np.sign(np.sin(ph) + 1e-9)
    if kind == "saw":
        return 2.0 * ((ph / (2 * np.pi)) % 1.0) - 1.0
    if kind == "tri":
        return 2.0 * np.abs(2.0 * ((ph / (2 * np.pi)) % 1.0) - 1.0) - 1.0
    raise ValueError(kind)


def biquad(x, kind, f, q=0.707):
    """RBJ biquad: lp, hp, bp. f may be a number (cutoff Hz)."""
    w = 2 * np.pi * min(f, SR * 0.45) / SR
    al = np.sin(w) / (2 * q)
    c = np.cos(w)
    if kind == "lp":
        b0, b1, b2 = (1 - c) / 2, 1 - c, (1 - c) / 2
    elif kind == "hp":
        b0, b1, b2 = (1 + c) / 2, -(1 + c), (1 + c) / 2
    else:
        b0, b1, b2 = al, 0.0, -al
    a0, a1, a2 = 1 + al, -2 * c, 1 - al
    b0, b1, b2, a1, a2 = b0 / a0, b1 / a0, b2 / a0, a1 / a0, a2 / a0
    y = np.zeros(len(x))
    x1 = x2 = y1 = y2 = 0.0
    for i, v in enumerate(x.tolist()):
        o = b0 * v + b1 * x1 + b2 * x2 - a1 * y1 - a2 * y2
        x2, x1, y2, y1 = x1, v, y1, o
        y[i] = o
    return y


def onepole(x, f):
    a = 1 - np.exp(-2 * np.pi * f / SR)
    y = np.zeros(len(x))
    s = 0.0
    for i, v in enumerate(x.tolist()):
        s += a * (v - s)
        y[i] = s
    return y


def lp_sweep(x, f0, f1, q=1.0, steps=16):
    """Low-pass whose cutoff moves f0 -> f1 (done in blocks, state carried by overlap-free processing)."""
    n = len(x)
    out = np.zeros(n)
    edges = np.linspace(0, n, steps + 1).astype(int)
    for k in range(steps):
        f = f0 * (f1 / f0) ** (k / max(steps - 1, 1))
        a, b = edges[k], edges[k + 1]
        lo = max(0, a - 256)
        out[a:b] = biquad(x[lo:b], "lp", f, q)[a - lo:]
    return out


def drive(x, amt=3.0):
    return np.tanh(x * amt) / np.tanh(amt)


def crush(x, bits=8):
    s = 2 ** (bits - 1)
    return np.round(x * s) / s


def delay_shift(x, secs):
    d = int(secs * SR)
    return np.concatenate([np.zeros(d), x])


def mix(*parts):
    n = max(len(p) for p in parts)
    out = np.zeros(n)
    for p in parts:
        out[:len(p)] += p
    return out


def at(x, secs, total):
    out = np.zeros(total)
    d = int(secs * SR)
    m = max(0, min(len(x), total - d))
    out[d:d + m] = x[:m]
    return out


def reverb(x, mixamt=0.25, size=1.0, tail=0.4):
    """Light Schroeder reverb: four combs into two allpasses."""
    n = len(x) + int(tail * SR)
    xp = np.concatenate([x, np.zeros(n - len(x))])
    acc = np.zeros(n)
    for d_ms, g in ((29.7, 0.77), (37.1, 0.75), (41.1, 0.73), (43.7, 0.71)):
        d = int(d_ms * size * SR / 1000)
        y = xp.copy()
        for s in range(d, n, d):
            e = min(s + d, n)
            y[s:e] += g * y[s - d:e - d]
        acc += y / 4
    for d_ms, g in ((5.0, 0.7), (1.7, 0.7)):
        d = int(d_ms * SR / 1000)
        y = acc.copy()
        for i in range(d, n):
            y[i] = -g * acc[i] + acc[i - d] + g * y[i - d]
        acc = y
    return xp * (1 - mixamt) + acc * mixamt * 2.0


def thump(freq0=140, freq1=45, secs=0.25, decay=0.08):
    f = sweep(freq0, freq1, secs, 0.5)
    return osc(f) * env(len(f), 0.001, decay, 4.0)


def metal(ctx, base, secs, decay, parts=(1.0, 2.76, 5.4, 8.93, 11.34)):
    """Inharmonic ring: a clang or a bell."""
    n = int(secs * SR)
    out = np.zeros(n)
    for k, r in enumerate(parts):
        ph = ctx.rng.uniform(0, 6.28)
        out += np.sin(2 * np.pi * base * r * tt(secs) + ph) * np.exp(-tt(secs) / (decay / (1 + 0.6 * k))) / (1 + 0.5 * k)
    return out


def choir(freq, secs, voices=5, detune=0.012, ctx=None, vib=5.0):
    """A dark drone: detuned saws through a low-pass, with a slow vibrato."""
    t = tt(secs)
    out = np.zeros(len(t))
    for k in range(voices):
        det = 1 + detune * (k - (voices - 1) / 2) / max(voices - 1, 1) * 2
        f = freq * det * (1 + 0.004 * np.sin(2 * np.pi * (vib + 0.3 * k) * t + k))
        out += osc(f, "saw", ctx.rng.uniform(0, 6) if ctx else 0)
    return out / voices


def norm(x, peak=0.8):
    m = np.max(np.abs(x))
    return x * (peak / m) if m > 1e-9 else x


def finish(x, peak=0.8, fade=0.01):
    x = norm(x, peak)
    f = int(fade * SR)
    if f and len(x) > f:
        x[-f:] *= np.linspace(1, 0, f)
    x[:8] *= np.linspace(0, 1, 8)
    return x


# ---------------------------------------------------------------- the sounds
def hit(ctx, v):
    """Hero melee hit: a steel slap over a body thump."""
    n = [0.16, 0.18, 0.2][v]
    s = ctx.noise(n)
    slap = biquad(s, "bp", [2400, 1900, 3000][v], 1.2) * env(len(s), 0.0005, 0.03)
    body = thump([170, 140, 120][v], 55, n, 0.07)
    ring = metal(ctx, [620, 540, 700][v], n, 0.05, (1.0, 2.76)) * 0.25
    return finish(drive(slap * 0.9 + body * 0.9 + ring, 2.0))


def spell(ctx, v):
    n = 0.5
    f = sweep([180, 260][v], [900, 520][v], n, 2.0)
    a = osc(f, "saw") * env(int(n * SR), 0.05, 0.25, 3.0)
    a = lp_sweep(a, 400, 3500, 2.0, 12)
    sh = biquad(ctx.noise(n), "bp", [3000, 1800][v], 2.0) * env(int(n * SR), 0.08, 0.2) * 0.6
    return finish(reverb(a * 0.7 + sh, 0.2, 0.8, 0.15))


def crit(ctx, v):
    n = 0.4
    s = ctx.noise(n)
    crack = biquad(s, "hp", 3500) * env(len(s), 0.0003, 0.025) * 1.2
    clang = metal(ctx, 880, n, 0.16)
    body = thump(220, 50, n, 0.12)
    return finish(drive(crack + clang * 0.7 + body * 1.1, 2.5))


def hurt(ctx, v):
    n = 0.35
    f = sweep([210, 170][v], [110, 80][v], n)
    vo = osc(f * (1 + 0.03 * np.sin(2 * np.pi * 30 * tt(n))), "saw")
    vo = biquad(vo, "bp", [900, 700][v], 2.5) * env(int(n * SR), 0.01, 0.12)
    sn = biquad(ctx.noise(0.15), "lp", 1500) * env(int(0.15 * SR), 0.001, 0.04)
    return finish(drive(mix(vo * 1.1, sn * 0.9, thump(120, 50, 0.2, 0.06) * 0.8), 2.0))


def hero_death(ctx, v):
    n = 1.2
    f = sweep(190, 45, n, 0.6)
    vo = osc(f, "saw") * env(int(n * SR), 0.02, 0.5, 3.0)
    vo = lp_sweep(vo, 1400, 150, 2.0, 16)
    low = thump(90, 30, 0.6, 0.25)
    return finish(reverb(drive(mix(vo, at(low, 0.5, int(n * SR))), 1.8), 0.3, 1.2, 0.5))


def mon_small(ctx, v):
    n = 0.35
    sq = osc(sweep([380, 300, 450][v], [90, 70, 110][v], n, 0.7), "square") * env(int(n * SR), 0.002, 0.1)
    sq = crush(biquad(sq, "lp", 1800), 6)
    wet = biquad(ctx.noise(n), "bp", [900, 1300, 700][v], 0.9)
    wet = wet * env(len(wet), 0.001, 0.07) * (0.6 + 0.4 * np.sin(2 * np.pi * 38 * tt(n)))
    return finish(drive(sq * 0.5 + wet * 1.0 + thump(130, 50, n, 0.07) * 0.5, 2.0))


def mon_big(ctx, v):
    n = 0.9
    f = sweep([110, 85][v], [30, 24][v], n, 0.5)
    roar = drive(osc(f, "saw"), 3) * env(int(n * SR), 0.01, 0.35, 3.0)
    roar = lp_sweep(roar, 1200, 120, 1.5, 14)
    wet = biquad(ctx.noise(n), "bp", 600, 0.7) * env(int(n * SR), 0.005, 0.15) * 1.4
    thud = at(thump(90, 28, 0.5, 0.2), 0.12, int(n * SR))
    return finish(reverb(drive(roar + wet + thud * 1.3, 1.6), 0.18, 1.0, 0.3))


def gold(ctx, v):
    n = 0.3
    a = metal(ctx, 2100, n, 0.07, (1.0, 1.5, 2.4))
    b = at(metal(ctx, 2800, n, 0.08, (1.0, 1.5, 2.4)), 0.05, int(n * SR))
    t = biquad(ctx.noise(0.02), "hp", 5000)
    return finish(mix(a * 0.6, b * 0.6, at(t, 0, int(n * SR)) * 0.4), 0.6)


def item(ctx, v):
    n = 0.25
    s = biquad(ctx.noise(n), "bp", 1100, 1.0) * env(int(n * SR), 0.003, 0.04) * 0.8
    k = osc(sweep(300, 160, n), "tri") * env(int(n * SR), 0.002, 0.06)
    return finish(drive(s + k + thump(110, 60, n, 0.04) * 0.5, 1.5), 0.7)


def rare(ctx, v):
    n = 1.4
    out = np.zeros(int(n * SR))
    for k, (fr, d) in enumerate(((660, 0), (990, 0.12), (1320, 0.24), (1760, 0.36))):
        out += at(metal(ctx, fr, 1.0, 0.45, (1.0, 2.0, 3.01)), d, len(out)) * (0.8 - 0.12 * k)
    return finish(reverb(out, 0.3, 1.3, 0.5), 0.7)


def levelup(ctx, v):
    n = 1.4
    notes = (220.0, 261.63, 329.63, 440.0)
    out = np.zeros(int(n * SR))
    for k, fr in enumerate(notes):
        d = 0.0 + k * 0.1
        c = choir(fr, 1.0, 4, 0.01, ctx) * env(int(1.0 * SR), 0.05, 0.6, 3.0)
        out += at(lp_sweep(c, 3000, 900, 1.0, 6), d, len(out)) * 0.5
    out += at(metal(ctx, 880, 1.2, 0.5, (1.0, 2.0, 3.0)), 0.3, len(out)) * 0.5
    return finish(reverb(out, 0.3, 1.3, 0.6), 0.75)


def horn(ctx, v):
    n = 2.3
    t = tt(n)
    f = 58 * (1 + 0.012 * np.sin(2 * np.pi * 4.5 * t)) * (1 + 0.05 * np.minimum(1, t / 0.5))
    h = osc(f, "saw") + 0.6 * osc(f * 2.003, "saw") + 0.4 * osc(f * 3.01, "square")
    e = np.minimum(1, t / 0.35) * np.minimum(1, (n - t) / 0.7)
    h = lp_sweep(h * e, 250, 1100, 2.0, 14)
    return finish(reverb(drive(h, 2.0), 0.3, 1.5, 0.4), 0.85, 0.05)


def boss_roar(ctx, v):
    n = 2.2
    t = tt(n)
    f = sweep(95, 38, n, 0.7) * (1 + 0.08 * np.sin(2 * np.pi * 22 * t))
    r = drive(osc(f, "saw") + 0.5 * osc(f * 1.5, "square"), 4)
    e = np.minimum(1, t / 0.12) * np.exp(-0.9 * t) * np.minimum(1, (n - t) / 0.5)
    r = lp_sweep(r * e, 1600, 160, 2.0, 18)
    g = biquad(ctx.noise(n), "bp", 500, 0.8) * e * 0.9 * (0.6 + 0.4 * np.sin(2 * np.pi * 17 * t))
    return finish(reverb(drive(r + g, 1.6), 0.25, 1.4, 0.5), 0.9, 0.08)


def boss_death(ctx, v):
    n = 2.4
    t = tt(n)
    r = osc(sweep(80, 20, n, 0.6), "saw") * np.exp(-1.1 * t)
    r = lp_sweep(drive(r, 3), 900, 80, 1.5, 16)
    boom = at(thump(110, 24, 1.0, 0.4), 0.1, int(n * SR))
    deb = biquad(ctx.noise(n), "lp", 2000) * np.exp(-3 * t) * 0.7
    deb *= 0.5 + 0.5 * np.sign(np.sin(2 * np.pi * 14 * t * (1 + t)))
    bell = at(metal(ctx, 110, 2.0, 0.9, (1.0, 2.4, 3.9)), 0.6, int(n * SR)) * 0.35
    return finish(reverb(drive(r + boom * 1.2 + deb, 1.8) + bell, 0.3, 1.5, 0.6), 0.9, 0.08)


def portal(ctx, v):
    n = 1.0
    t = tt(n)
    w = osc(sweep(110, 660, n, 2.0), "saw") * np.sin(np.pi * np.minimum(1, t / n)) ** 1.5
    w = lp_sweep(w, 300, 3000, 2.5, 14)
    sh = biquad(ctx.noise(n), "bp", 2500, 3.0) * np.sin(np.pi * t / n) * 0.5
    c = choir(220, n, 3, 0.02, ctx) * np.sin(np.pi * t / n) * 0.3
    return finish(reverb(w * 0.8 + sh + c, 0.35, 1.3, 0.5), 0.75)


def ui_click(ctx, v):
    n = 0.07
    k = osc(sweep(900, 400, n), "tri") * env(int(n * SR), 0.0005, 0.02)
    s = biquad(ctx.noise(n), "bp", 2200, 1.5) * env(int(n * SR), 0.0003, 0.012)
    return finish(k * 0.6 + s * 0.6, 0.5, 0.005)


def ui_open(ctx, v):
    n = 0.4
    s = biquad(ctx.noise(n), "bp", 3200, 0.8)
    f = np.sin(np.pi * np.minimum(1, tt(n) / 0.25)) ** 2 * np.exp(-3 * tt(n))
    s = s * f
    flap = at(biquad(ctx.noise(0.05), "lp", 900) * env(int(0.05 * SR), 0.001, 0.015), 0.19, int(n * SR))
    return finish(s * 0.8 + flap * 1.5, 0.55)


def ui_error(ctx, v):
    n = 0.22
    a = osc(np.full(int(n * SR), 130.0), "square") * env(int(n * SR), 0.002, 0.12)
    b = osc(np.full(int(n * SR), 137.0), "square") * env(int(n * SR), 0.002, 0.12)
    return finish(biquad(a + b, "lp", 900) * 0.8, 0.55)


def bell(ctx, v):
    n = 2.2
    b = metal(ctx, 196, n, 1.1, (1.0, 2.0, 2.4, 3.0, 4.07, 5.43))
    st = biquad(ctx.noise(0.02), "lp", 3000) * 0.5
    return finish(reverb(b + at(st, 0, len(b)), 0.25, 1.4, 0.5), 0.8, 0.1)


def chest(ctx, v):
    n = 0.6
    cr = osc(sweep(170, 130, 0.35) * (1 + 0.15 * np.sin(2 * np.pi * 40 * tt(0.35))), "saw")
    cr = biquad(cr, "bp", 600, 3.0) * env(int(0.35 * SR), 0.01, 0.15)
    th = at(thump(120, 45, 0.3, 0.09), 0.3, int(n * SR))
    ch = at(metal(ctx, 1500, 0.25, 0.06, (1.0, 1.5, 2.7)), 0.34, int(n * SR)) * 0.4
    return finish(reverb(mix(cr * 0.9, th, ch), 0.15, 0.8, 0.2), 0.75)


def rite_toll(ctx, v):
    """A rite is posted: a deep bell tolled twice far off, with a low drone under it."""
    n = 2.4
    out = np.zeros(int(n * SR))
    for d, g in ((0.0, 1.0), (0.9, 0.7)):
        out += at(metal(ctx, 98, 1.5, 1.0, (1.0, 2.0, 2.4, 3.0, 4.07)), d, len(out)) * g
    drone = choir(49, n, 4, 0.01, ctx) * np.minimum(1, tt(n) / 0.6) * np.minimum(1, (n - tt(n)) / 0.8) * 0.25
    return finish(reverb(biquad(out, "lp", 2400) + biquad(drone, "lp", 300), 0.4, 1.6, 0.6), 0.75, 0.1)


def rite_chant(ctx, v):
    """A rite begins: a low choir swells on D and A, a drum strikes, a breath of noise rises."""
    n = 2.2
    t = tt(n)
    swell = np.minimum(1, t / 0.5) * np.minimum(1, (n - t) / 0.7)
    c = (choir(73.4, n, 5, 0.015, ctx) + 0.7 * choir(110, n, 5, 0.015, ctx)) * swell
    c = lp_sweep(c, 400, 1400, 1.5, 12)
    drum = at(thump(90, 35, 0.6, 0.25), 0.05, int(n * SR)) * 1.4
    air = biquad(ctx.noise(n), "bp", 900, 1.2) * swell * 0.15
    return finish(reverb(drive(c, 1.5) + drum + air, 0.35, 1.5, 0.5), 0.85, 0.08)


def rite_won(ctx, v):
    """A rite is won: a rising D major choir chord with bright bells over it."""
    n = 2.4
    out = np.zeros(int(n * SR))
    for k, fr in enumerate((146.83, 220.0, 293.66, 369.99, 440.0)):
        c = choir(fr, 1.8, 4, 0.01, ctx) * env(int(1.8 * SR), 0.15, 1.2, 2.0)
        out += at(lp_sweep(c, 1200, 3200, 1.0, 8), k * 0.08, len(out)) * 0.45
    for k, fr in enumerate((880, 1174.7, 1760)):
        out += at(metal(ctx, fr, 1.2, 0.5, (1.0, 2.0, 3.0)), 0.35 + k * 0.12, len(out)) * 0.35
    return finish(reverb(out, 0.35, 1.5, 0.6), 0.8, 0.1)


def curse_wake(ctx, v):
    """A cursed chest wakes: the lid creaks, whispers rise, a dissonant swell under it."""
    n = 1.8
    t = tt(n)
    creak = osc(sweep(140, 95, 0.7) * (1 + 0.2 * np.sin(2 * np.pi * 33 * tt(0.7))), "saw")
    creak = biquad(creak, "bp", 700, 4.0) * env(int(0.7 * SR), 0.05, 0.3)
    wh = biquad(ctx.noise(n), "bp", 2600, 2.5) * (0.5 + 0.5 * np.sin(2 * np.pi * 7 * t)) * np.minimum(1, t / 0.8) * np.exp(-1.2 * t)
    sw = (choir(77.8, n, 3, 0.03, ctx) + choir(110, n, 3, 0.03, ctx)) * np.minimum(1, t / 0.6) * np.exp(-0.9 * t) * 0.6
    return finish(reverb(mix(creak * 0.9, wh * 0.5, lp_sweep(sw, 300, 1200, 1.5, 8)), 0.35, 1.3, 0.5), 0.75, 0.08)


def rare_spot(ctx, v):
    """A named rare comes into sight: a low brass stab and a falling minor second."""
    n = 1.6
    t = tt(n)
    f = np.where(t < 0.45, 146.83, 138.59)
    h = osc(f, "saw") + 0.6 * osc(f * 1.5, "saw")
    e = np.minimum(1, t / 0.03) * np.exp(-1.6 * t)
    h = lp_sweep(drive(h * e, 2.5), 2400, 350, 2.0, 14)
    hit = thump(120, 40, 0.5, 0.15) * 1.2
    return finish(reverb(h + at(hit, 0, len(h)), 0.3, 1.3, 0.5), 0.8, 0.08)


def camp_alarm(ctx, v):
    """A camp wakes: war drums beat four times under a low shout and a horn blast."""
    n = 2.0
    out = np.zeros(int(n * SR))
    for k, d in enumerate((0.0, 0.28, 0.56, 0.7)):
        out += at(thump(110 - 8 * k, 38, 0.5, 0.12), d, len(out)) * (1.0 + 0.2 * (k == 3))
        out += at(biquad(ctx.noise(0.08), "bp", 300, 1.0) * env(int(0.08 * SR), 0.001, 0.03), d, len(out)) * 0.5
    t = tt(1.2)
    shout = (choir(98, 1.2, 6, 0.04, ctx) + 0.5 * biquad(ctx.noise(1.2), "bp", 700, 1.5)) * np.minimum(1, t / 0.08) * np.exp(-2.2 * t)
    out += at(lp_sweep(drive(shout, 2.5), 1800, 500, 1.5, 10), 0.85, len(out)) * 0.6
    return finish(reverb(drive(out, 1.4), 0.25, 1.2, 0.4), 0.85, 0.08)


def pick_strike(ctx, v):
    """A pick bites stone (gathering): a hard click, a ringing iron head, grit falling after."""
    n = 0.45
    click = biquad(ctx.noise(0.03), "hp", 2500, 0.8) * env(int(0.03 * SR), 0.0005, 0.012)
    ring = metal(ctx, 1450 + 90 * v, 0.35, 0.08, (1.0, 2.31, 3.9)) * 0.45
    grit = biquad(ctx.noise(0.3), "bp", 4200, 1.2) * env(int(0.3 * SR), 0.03, 0.14) * 0.22
    body = thump(260, 120, 0.1, 0.03) * 0.5
    out = np.zeros(int(n * SR))
    out += at(click, 0, len(out)) + at(ring, 0, len(out)) + at(body, 0, len(out)) + at(grit, 0.04, len(out))
    return finish(reverb(out, 0.15, 0.6, 0.25), 0.75, 0.02)


def rustle(ctx, v):
    """Leaves pulled and stems snapped (gathering nightshade): a flutter of soft noise and a small crack."""
    n = 0.5
    t = tt(n)
    flut = biquad(ctx.noise(n), "bp", 3000 + 500 * v, 0.9) * (0.55 + 0.45 * np.sin(2 * np.pi * (17 + 4 * v) * t) ** 2)
    flut *= np.minimum(1, t / 0.05) * np.exp(-6.0 * t)
    snap = biquad(ctx.noise(0.02), "hp", 1800, 0.7) * env(int(0.02 * SR), 0.0005, 0.006)
    out = flut * 0.6 + at(snap, 0.18 + 0.04 * v, len(flut)) * 0.8
    return finish(out, 0.6, 0.03)


def spit(ctx, v):
    """A monster spits or looses a shot: a wet pluck with a falling throat note."""
    n = 0.28
    wet = biquad(ctx.noise(n), "bp", [1400, 1900][v], 1.6) * env(int(n * SR), 0.002, 0.05)
    throat = osc(sweep([420, 520][v], [150, 190][v], n, 0.6), "tri") * env(int(n * SR), 0.004, 0.08) * 0.6
    puff = biquad(ctx.noise(0.06), "lp", 900) * env(int(0.06 * SR), 0.001, 0.02) * 0.7
    return finish(drive(wet + throat + at(puff, 0, int(n * SR)), 1.6), 0.6, 0.02)


def splat(ctx, v):
    """A lobbed glob lands: a soft thud and a wet spatter that hisses away."""
    n = 0.6
    thud = thump([140, 120][v], 45, n, 0.07)
    spat = biquad(ctx.noise(n), "bp", 800, 0.8) * env(int(n * SR), 0.002, 0.09) * 1.1
    hiss = biquad(ctx.noise(n), "hp", 3500) * np.minimum(1, tt(n) / 0.05) * np.exp(-6 * tt(n)) * 0.25
    return finish(drive(thud * 0.9 + spat + hiss, 1.8), 0.65, 0.03)


def acid_spit(ctx, v):
    """A caster hawks and spits acid: a throaty retch, then a wet glob let go."""
    n = 0.42
    t = tt(n)
    retch = osc(sweep([190, 230][v], [95, 110][v], n, 0.5) * (1 + 0.12 * np.sin(2 * np.pi * 41 * t)), "saw")
    retch = biquad(retch, "bp", [520, 640][v], 2.5) * np.minimum(1, t / 0.03) * np.exp(-7.0 * t)
    glob = biquad(ctx.noise(0.2), "bp", [1100, 1350][v], 2.2) * env(int(0.2 * SR), 0.003, 0.06)
    bub = osc(sweep(300, 900, 0.09), "sine") * env(int(0.09 * SR), 0.002, 0.03) * 0.5
    out = retch * 0.9 + at(glob, 0.14, len(retch)) + at(bub, 0.16, len(retch))
    return finish(drive(out, 1.8), 0.6, 0.03)


def acid_land(ctx, v):
    """Acid lands and eats the ground: a wet slap, then a hiss that sizzles away over a few bubbles."""
    n = 1.1
    t = tt(n)
    slap = mix(thump([150, 130][v], 50, 0.25, 0.05) * 0.8, biquad(ctx.noise(0.12), "bp", 700, 0.9) * env(int(0.12 * SR), 0.001, 0.04))
    hiss = biquad(ctx.noise(n), "bp", [3200, 3800][v], 0.6) * np.minimum(1, t / 0.04) * np.exp(-3.4 * t)
    hiss *= 0.7 + 0.3 * np.sin(2 * np.pi * (23 + 5 * v) * t) ** 2
    out = at(slap, 0, len(t)) + hiss * 0.4
    for k in range(5):
        f0 = 380 + 240 * ctx.rng.uniform()
        pop = osc(sweep(f0, f0 * 2.2, 0.05), "sine") * env(int(0.05 * SR), 0.003, 0.02) * 0.28 * (1 - 0.12 * k)
        out += at(pop, 0.15 + 0.16 * k + 0.05 * ctx.rng.uniform(), len(t))
    return finish(drive(out, 1.5), 0.62, 0.05)


def bolt_charge(ctx, v):
    """A caster gathers a bolt: a thin whine that climbs and tightens, grit crackling in it."""
    n = 0.8
    t = tt(n)
    f = sweep([260, 310][v], [980, 1170][v], n, 1.6)
    whine = (osc(f, "saw") * 0.5 + osc(f * 1.505) * 0.5) * (t / n) ** 1.5
    whine = lp_sweep(whine, 900, 4200, 2.0, 12)
    crackle = biquad(ctx.noise(n), "hp", 5000) * (ctx.rng.uniform(0, 1, len(t)) > 0.985) * (t / n) * 1.5
    trem = 0.75 + 0.25 * np.sin(2 * np.pi * sweep(14, 38, n) * t)
    return finish(reverb(whine * trem + crackle, 0.2, 0.8, 0.2), 0.5, 0.02)


def bolt_fire(ctx, v):
    """The bolt is loosed: a crack, and a note that falls away fast as it flies."""
    n = 0.38
    t = tt(n)
    crack = biquad(ctx.noise(0.03), "hp", 3000, 0.8) * env(int(0.03 * SR), 0.0004, 0.01) * 1.2
    zap = osc(sweep([1900, 2300][v], [240, 300][v], n, 0.4), "saw") * env(len(t), 0.001, 0.09)
    zap = lp_sweep(drive(zap, 2.5), 5200, 900, 2.2, 10)
    air = biquad(ctx.noise(n), "bp", 2400, 0.7) * env(len(t), 0.01, 0.12) * 0.3
    out = at(crack, 0, len(t)) + zap * 0.8 + at(thump(220, 70, 0.18, 0.05) * 0.7, 0, len(t)) + air
    return finish(reverb(out, 0.18, 0.9, 0.25), 0.7, 0.03)


def rune_hum(ctx, v):
    """A rune is laid and fills: a low drone that swells, a glassy ring climbing over it, quickening."""
    n = 1.5
    t = tt(n)
    drone = lp_sweep(choir([65.4, 73.4][v], n, 4, 0.03, ctx) * np.minimum(1, t / 0.5), 220, 1500, 1.8, 14)
    ring = metal(ctx, [523, 587][v], n, 0.9, (1.0, 2.0, 3.01)) * (t / n) ** 2 * 0.35
    pulse = 0.6 + 0.4 * np.sin(2 * np.pi * sweep(3, 11, n, 2.0) * t) ** 2
    return finish(reverb((drone * 0.9 + ring) * pulse * (t / n) ** 0.7, 0.3, 1.2, 0.2), 0.55, 0.04)


def rune_blast(ctx, v):
    """The rune erupts: a deep blow, stone splitting, and a ring of glass that hangs after."""
    n = 1.2
    out = np.zeros(int(n * SR))
    out += at(thump([120, 105][v], 32, 0.7, 0.16) * 1.3, 0, len(out))
    out += at(biquad(ctx.noise(0.5), "bp", 900, 0.7) * env(int(0.5 * SR), 0.001, 0.12) * 0.9, 0, len(out))
    out += at(biquad(ctx.noise(0.25), "hp", 3800) * env(int(0.25 * SR), 0.001, 0.05) * 0.5, 0.01, len(out))
    out += at(metal(ctx, [392, 440][v], 1.0, 0.45, (1.0, 2.7, 4.2, 6.1)) * 0.3, 0.02, len(out))
    return finish(reverb(drive(out, 1.7), 0.3, 1.4, 0.5), 0.85, 0.08)


def anvil(ctx, v):
    """The smith's hammer on the anvil (an upgrade, a socket, a fusing): a hard strike, a long iron ring, a bounce."""
    n = 1.0
    strike = biquad(ctx.noise(0.02), "hp", 1800, 0.8) * env(int(0.02 * SR), 0.0003, 0.008)
    ring = metal(ctx, [880, 830][v], 0.9, 0.32, (1.0, 2.41, 3.87, 5.6, 7.1)) * 0.55
    body = thump(220, 90, 0.2, 0.05) * 0.6
    bounce = metal(ctx, [880, 830][v] * 1.01, 0.4, 0.07, (1.0, 2.41, 3.87)) * 0.25
    out = np.zeros(int(n * SR))
    out += at(strike, 0, len(out)) + at(ring, 0, len(out)) + at(body, 0, len(out)) + at(bounce, 0.16, len(out))
    return finish(reverb(out, 0.22, 1.0, 0.35), 0.75, 0.04)


def coins(ctx, v):
    """Coins counted out (a sale, a purchase, a trade): six to nine small clinks over a third of a second."""
    n = 0.6
    out = np.zeros(int(n * SR))
    k = 6 + 3 * v
    for i in range(k):
        t0 = 0.02 + 0.33 * (i / k) + ctx.rng.uniform(-0.015, 0.015)
        base = ctx.rng.uniform(2300, 3600)
        out += at(metal(ctx, base, 0.14, 0.03, (1.0, 1.47, 2.31)), t0, len(out)) * ctx.rng.uniform(0.35, 0.7)
    tick = biquad(ctx.noise(n), "hp", 6000) * np.exp(-tt(n) / 0.2) * 0.06
    return finish(reverb(out + tick, 0.12, 0.6, 0.2), 0.55, 0.03)


def card(ctx, v):
    """A card is turned (picked in the field, set in the deck): a paper flick, then a soft high chime."""
    n = 0.7
    flick = biquad(ctx.noise(0.08), "bp", 2600 + 400 * v, 1.4) * env(int(0.08 * SR), 0.002, 0.02)
    snap = biquad(ctx.noise(0.015), "hp", 3000) * env(int(0.015 * SR), 0.0005, 0.004) * 0.6
    chime = metal(ctx, [1320, 1480][v], 0.6, 0.18, (1.0, 2.0, 3.0)) * 0.3
    out = np.zeros(int(n * SR))
    out += at(flick, 0, len(out)) + at(snap, 0.05, len(out)) + at(chime, 0.06, len(out))
    return finish(reverb(out, 0.25, 1.1, 0.35), 0.6, 0.04)


def wolf_howl(ctx, v):
    """Werewolves are near: one long howl that climbs, holds and slides away, a second voice joining under it."""
    n = 2.0
    t = tt(n)
    base = [330.0, 292.0][v]
    f = base * (0.62 + 0.38 * np.minimum(1, t / 0.35) ** 0.7) * (1 - 0.22 * np.maximum(0, (t - 1.3) / 0.7) ** 1.5)
    f = f * (1 + 0.012 * np.sin(2 * np.pi * 5.5 * t) * np.minimum(1, t / 0.8))
    voice = osc(f, "saw") * 0.6 + osc(f * 2.0) * 0.25 + osc(f * 3.0) * 0.1
    voice = biquad(voice, "bp", [850, 760][v], 1.6) + biquad(voice, "bp", [1500, 1350][v], 2.5) * 0.5
    amp = np.minimum(1, t / 0.25) * np.minimum(1, (n - t) / 0.6)
    second = osc(f * 0.75 * (1 + 0.01 * np.sin(2 * np.pi * 4.3 * t)), "saw")
    second = biquad(second, "bp", 620, 1.4) * np.clip((t - 0.5) / 0.4, 0, 1) * np.minimum(1, (n - t) / 0.5) * 0.45
    breath = biquad(ctx.noise(n), "bp", 1800, 0.7) * amp * 0.06
    return finish(reverb(voice * amp + second + breath, 0.45, 1.6, 0.4), 0.6, 0.05)


def ghost_moan(ctx, v):
    """Ghosts are near: a hollow moan that wavers and sinks, cold air moving round it."""
    n = 1.7
    t = tt(n)
    f = sweep([240, 205][v], [170, 150][v], n, 1.4) * (1 + 0.035 * np.sin(2 * np.pi * 3.1 * t) + 0.015 * np.sin(2 * np.pi * 7.3 * t))
    tone = osc(f) * 0.7 + osc(f * 2.01) * 0.2 + osc(f * 1.5) * 0.15
    air = biquad(ctx.noise(n), "bp", [900, 780][v], 3.0) * 0.5 + biquad(ctx.noise(n), "bp", 2600, 1.2) * 0.12
    amp = np.minimum(1, t / 0.5) ** 1.5 * np.minimum(1, (n - t) / 0.7)
    trem = 0.8 + 0.2 * np.sin(2 * np.pi * 2.2 * t) ** 2
    return finish(reverb((tone * 0.55 + air) * amp * trem, 0.5, 1.8, 0.6), 0.5, 0.06)


def vampire_hiss(ctx, v):
    """A vampire is near: a sharp hiss through bared teeth, a low breath under it."""
    n = 0.9
    t = tt(n)
    hiss = biquad(ctx.noise(n), "hp", [4200, 4800][v], 0.9) * 0.9 + biquad(ctx.noise(n), "bp", [2600, 3000][v], 2.5) * 0.6
    hiss = biquad(hiss, "lp", 8500) * np.minimum(1, t / 0.04) * np.exp(-2.6 * t) * (0.75 + 0.25 * np.sin(2 * np.pi * 31 * t) ** 2)
    growl = osc(sweep([110, 95][v], [70, 62][v], n, 0.6) * (1 + 0.1 * np.sin(2 * np.pi * 27 * t)), "saw")
    growl = biquad(growl, "lp", 420) * np.minimum(1, t / 0.08) * np.exp(-3.5 * t) * 0.5
    return finish(reverb(drive(hiss + growl, 1.6), 0.22, 1.0, 0.3), 0.55, 0.03)


def seal(ctx, v):
    """A letter sealed and sent (the post): paper folded, a soft press into wax, a low knock."""
    n = 0.55
    fold = biquad(ctx.noise(0.18), "bp", 2000, 0.9) * env(int(0.18 * SR), 0.02, 0.06) * 0.5
    press = biquad(ctx.noise(0.12), "lp", 700) * env(int(0.12 * SR), 0.004, 0.04)
    knock = thump(160, 70, 0.2, 0.04) * 0.8
    out = np.zeros(int(n * SR))
    out += at(fold, 0, len(out)) + at(press, 0.2, len(out)) + at(knock, 0.21, len(out))
    return finish(out, 0.6, 0.03)


# name -> (function, variants, seed-independent note)
def wings(ctx, v):
    """A flock of small birds takes to the air (a glade): quick wingbeats that scatter and thin, a chirp or two over them."""
    n = 1.1
    t = tt(n)
    rate = 19 + 3 * v
    flut = biquad(ctx.noise(n), "bp", 1700 + 300 * v, 0.8) * (0.5 + 0.5 * np.sin(2 * np.pi * rate * t + ctx.rng.uniform(0, 6.28))) ** 3
    flut2 = biquad(ctx.noise(n), "bp", 2600, 0.9) * (0.5 + 0.5 * np.sin(2 * np.pi * rate * 1.31 * t)) ** 3
    out = (flut * 0.7 + flut2 * 0.45) * np.minimum(1, t / 0.04) * np.exp(-3.2 * t)
    for _ in range(2 + v):
        f = sweep(ctx.rng.uniform(3200, 4200), ctx.rng.uniform(2400, 3000), 0.07)
        out += at(osc(f) * env(int(0.07 * SR), 0.004, 0.03) * 0.18, ctx.rng.uniform(0.05, 0.5), len(out))
    return finish(out, 0.5, 0.05)


def cast(ctx, v):
    """A line cast over water (fishing): the rod's whip through the air, then the float's small plop and its ring."""
    n = 0.85
    whip = biquad(ctx.noise(0.22), "bp", 2600 + 500 * v, 1.6) * np.sin(np.pi * tt(0.22) / 0.22) ** 2
    whip *= osc(sweep(9, 22, 0.22)) * 0.5 + 0.5
    plop = thump(520 + 60 * v, 150, 0.09, 0.03) * 0.9
    drip = osc(sweep(1500, 2300 + 200 * v, 0.05)) * env(int(0.05 * SR), 0.002, 0.02) * 0.35
    wash = biquad(ctx.noise(0.3), "lp", 1400, 0.7) * env(int(0.3 * SR), 0.02, 0.12) * 0.25
    out = np.zeros(int(n * SR))
    out += at(whip * 0.55, 0, len(out)) + at(plop, 0.36, len(out)) + at(drip, 0.41, len(out)) + at(wash, 0.37, len(out))
    return finish(reverb(out, 0.14, 0.7, 0.2), 0.6, 0.04)


def fish_catch(ctx, v):
    """A fish pulled out of the water: a splash, falling drops, a wet slap of the tail."""
    n = 0.9
    t = tt(0.45)
    splash = lp_sweep(ctx.noise(0.45), 5200, 900, 0.8, 10) * np.minimum(1, t / 0.006) * np.exp(-t / 0.11)
    out = np.zeros(int(n * SR))
    out += at(splash * 0.9, 0, len(out)) + at(thump(300, 90, 0.12, 0.05) * 0.6, 0.0, len(out))
    for k in range(5 + 2 * v):
        f0 = ctx.rng.uniform(1300, 2600)
        d = osc(sweep(f0, f0 * 1.5, 0.04)) * env(int(0.04 * SR), 0.002, 0.015) * ctx.rng.uniform(0.12, 0.3)
        out += at(d, 0.12 + 0.07 * k + ctx.rng.uniform(0, 0.04), len(out))
    slap = biquad(ctx.noise(0.06), "bp", 900 + 200 * v, 1.0) * env(int(0.06 * SR), 0.001, 0.02) * 0.6
    out += at(slap, 0.33, len(out)) + at(slap * 0.6, 0.47, len(out))
    return finish(reverb(out, 0.16, 0.8, 0.25), 0.65, 0.05)


def fish_bite(ctx, v):
    """A bite (fishing): the float yanked under, a sharp double plunk and a quick splash, bright enough to cut
    through a fight so she strikes in time."""
    n = 0.6
    t = tt(0.2)
    out = np.zeros(int(n * SR))
    plunk = thump(760 + 80 * v, 220, 0.07, 0.02) * 1.0
    out += at(plunk, 0.0, len(out)) + at(plunk * 0.7, 0.085, len(out))
    splash = lp_sweep(ctx.noise(0.2), 6200, 1500, 0.8, 10) * np.minimum(1, t / 0.004) * np.exp(-t / 0.05)
    out += at(splash * 0.75, 0.02, len(out))
    blip = osc(sweep(1800, 2900 + 150 * v, 0.06)) * env(int(0.06 * SR), 0.002, 0.03) * 0.3
    out += at(blip, 0.05, len(out))
    return finish(reverb(out, 0.12, 0.6, 0.18), 0.75, 0.03)


def line_slack(ctx, v):
    """The fish got away (fishing): the line goes slack with a falling whistle and a dull wet flop on the water."""
    n = 0.8
    whine = osc(sweep(1100, 420, 0.35)) * env(int(0.35 * SR), 0.01, 0.2) * 0.22
    flop = thump(240, 90, 0.12, 0.05) * 0.5
    wash = biquad(ctx.noise(0.3), "lp", 900, 0.7) * env(int(0.3 * SR), 0.02, 0.15) * 0.2
    out = np.zeros(int(n * SR))
    out += at(whine, 0.0, len(out)) + at(flop, 0.3, len(out)) + at(wash, 0.3, len(out))
    return finish(reverb(out, 0.14, 0.7, 0.2), 0.5, 0.05)


def sizzle(ctx, v):
    """Fish laid on the hearth's iron (cooking): fat spitting on a hot plate, a few sharp pops, the fire under it."""
    n = 1.5
    t = tt(n)
    hiss = biquad(ctx.noise(n), "hp", 3800 + 500 * v, 0.7) * (0.55 + 0.45 * np.sin(2 * np.pi * 7.0 * t + ctx.rng.uniform(0, 6)) ** 2)
    hiss *= np.minimum(1, t / 0.03) * np.exp(-1.6 * t)
    fire = biquad(ctx.noise(n), "lp", 420, 0.7) * (0.6 + 0.4 * np.sin(2 * np.pi * 3.1 * t)) * 0.5 * np.exp(-0.9 * t)
    out = hiss * 0.6 + fire
    for _ in range(9 + 3 * v):
        pop = biquad(ctx.noise(0.012), "bp", ctx.rng.uniform(2200, 5200), 2.0) * env(int(0.012 * SR), 0.0004, 0.004)
        out += at(pop * ctx.rng.uniform(0.3, 0.8), ctx.rng.uniform(0.02, 1.1), len(out))
    return finish(out, 0.5, 0.2)


def smelt(ctx, v):
    """The furnace (smelting): the bellows' breath into the coals, the roar rising, the hiss of metal poured."""
    n = 1.9
    t = tt(n)
    breath = biquad(ctx.noise(n), "lp", 700, 0.8) * np.sin(np.pi * np.minimum(1, t / 0.9)) ** 2
    roar = lp_sweep(ctx.noise(n), 250, 1100, 1.2, 12) * np.minimum(1, t / 0.7) * np.exp(-0.5 * np.maximum(0, t - 1.0)) * 0.7
    pour = biquad(ctx.noise(0.7), "hp", 4200, 0.8) * env(int(0.7 * SR), 0.05, 0.4, 3.0) * 0.5
    glow = osc(sweep(90, 140, n)) * 0.25 * np.minimum(1, t / 0.5) * np.exp(-0.8 * np.maximum(0, t - 1.1))
    out = breath * 0.8 + roar + glow + at(pour, 1.05, len(t))
    return finish(reverb(drive(out, 1.6), 0.18, 1.0, 0.3), 0.6, 0.15)


def bind(ctx, v):
    """Essence bound into a rune at the stone (runecrafting): a breath drawn in, a low voice, a cold glassy strike."""
    n = 1.8
    t = tt(n)
    draw = biquad(ctx.noise(0.8), "bp", 900, 2.5) * np.linspace(0, 1, int(0.8 * SR)) ** 2 * 0.5
    voice = lp_sweep(choir(98.0, 1.3, 5, 0.02, ctx, 4.0), 500, 1400, 1.2, 8) * env(int(1.3 * SR), 0.3, 0.9, 2.5) * 0.6
    strike = metal(ctx, 1244.5, 1.0, 0.45, (1.0, 2.4, 3.1, 4.7)) * 0.5
    under = metal(ctx, 311.1, 1.0, 0.5, (1.0, 1.5, 2.02)) * 0.4
    out = np.zeros(len(t))
    out += at(draw, 0, len(out)) + at(voice, 0.05, len(out)) + at(strike, 0.8, len(out)) + at(under, 0.8, len(out))
    return finish(reverb(out, 0.35, 1.5, 0.5), 0.6, 0.1)


def cairn(ctx, v):
    """A cairn of the dead disturbed: stones shifting on stones, and a thin breath let out of them."""
    n = 1.2
    out = np.zeros(int(n * SR))
    for k in range(4):
        knock = thump(ctx.rng.uniform(260, 420), ctx.rng.uniform(110, 160), 0.07, 0.02)
        grit = biquad(ctx.noise(0.09), "bp", ctx.rng.uniform(1400, 2400), 1.2) * env(int(0.09 * SR), 0.001, 0.03) * 0.5
        d = 0.02 + 0.16 * k + ctx.rng.uniform(0, 0.05)
        out += at(knock * 0.7, d, len(out)) + at(grit, d, len(out))
    t = tt(0.9)
    breath = biquad(ctx.noise(0.9), "bp", sweep(700, 1500, 0.9).mean(), 3.0) * np.sin(np.pi * t / 0.9) ** 2 * 0.35
    breath += osc(sweep(520, 780, 0.9)) * np.sin(np.pi * t / 0.9) ** 2 * 0.06
    out += at(breath, 0.3, len(out))
    return finish(reverb(out, 0.3, 1.3, 0.4), 0.55, 0.08)


def skill_up(ctx, v):
    """A life skill gains a level: three plain rising notes on a small bell, warm and short."""
    n = 1.3
    out = np.zeros(int(n * SR))
    for k, fr in enumerate((523.25, 659.25, 783.99)):
        out += at(metal(ctx, fr, 0.9, 0.35, (1.0, 2.0, 3.01, 4.2)) * (0.5 + 0.12 * k), 0.11 * k, len(out))
    out += at(choir(261.63, 0.9, 3, 0.008, ctx) * env(int(0.9 * SR), 0.08, 0.5, 3.0) * 0.18, 0.1, len(out))
    return finish(reverb(out, 0.28, 1.1, 0.45), 0.6, 0.08)


# ---- the bands' missiles (14 Dec 2026): arrows, thrown axes, bombs, wisps, the fire line

def bow_draw(ctx, v):
    """An archer draws: wood and gut creak as the string comes back, tightening."""
    n = 0.5
    t = tt(n)
    creak = osc(sweep([140, 160][v], [210, 250][v], n, 0.7) * (1 + 0.3 * np.sin(2 * np.pi * 31 * t)), "saw")
    creak = biquad(creak, "bp", [900, 1050][v], 3.5) * np.minimum(1, t / 0.08) * (0.6 + 0.4 * t / n)
    grain = biquad(ctx.noise(n), "bp", 2600, 1.2) * (0.25 + 0.2 * np.sin(2 * np.pi * 13 * t) ** 2) * 0.3
    return finish(creak * 0.7 + grain, 0.4, 0.05)


def arrow_loose(ctx, v):
    """An arrow is loosed: a bowstring's low twang and the hiss of the shaft going away."""
    n = 0.45
    t = tt(n)
    twang = osc([110, 125][v] * (1 + 0.04 * np.exp(-30 * t)), "saw") * env(len(t), 0.001, 0.12)
    twang = biquad(twang, "lp", 900, 1.4)
    whoosh = biquad(ctx.noise(n), "bp", sweep([4200, 4600][v], 1600, n, 0.6).mean(), 1.0) * np.minimum(1, t / 0.02) * np.exp(-6 * t)
    snap = biquad(ctx.noise(0.02), "hp", 2500, 0.8) * env(int(0.02 * SR), 0.0003, 0.006)
    return finish(at(snap, 0, len(t)) + twang * 0.8 + whoosh * 0.45, 0.6, 0.03)


def arrow_thud(ctx, v):
    """An arrow sticks in the ground: a short woody thunk and a quiver."""
    n = 0.3
    t = tt(n)
    thunk = thump([260, 300][v], 120, 0.12, 0.03) * 0.8
    wood = biquad(ctx.noise(0.06), "bp", [1300, 1500][v], 2.0) * env(int(0.06 * SR), 0.001, 0.02)
    quiver = osc(np.full(len(t), [340.0, 380.0][v]), "tri") * np.exp(-14 * t) * (0.5 + 0.5 * np.sin(2 * np.pi * 38 * t)) * 0.25
    return finish(at(thunk, 0, len(t)) + at(wood, 0, len(t)) + quiver, 0.5, 0.03)


def axe_throw(ctx, v):
    """A thrown axe: a grunt of effort and the whirr of the blade turning over and over."""
    n = 0.6
    t = tt(n)
    whirr = biquad(ctx.noise(n), "bp", [900, 1100][v], 1.4) * (0.3 + 0.7 * np.abs(np.sin(2 * np.pi * [9, 11][v] * t))) * np.minimum(1, t / 0.05) * np.exp(-2.8 * t)
    grunt = biquad(osc(sweep(150, 100, 0.18), "saw"), "bp", 500, 2.0) * env(int(0.18 * SR), 0.005, 0.06) * 0.6
    return finish(at(grunt, 0, len(t)) + whirr, 0.55, 0.04)


def axe_land(ctx, v):
    """The axe bites the ground: a heavy chop with grit and a ringing head."""
    n = 0.5
    chop = thump([130, 150][v], 45, 0.2, 0.05) * 0.9
    grit = biquad(ctx.noise(0.15), "bp", 1800, 0.8) * env(int(0.15 * SR), 0.001, 0.04) * 0.6
    ring = metal(ctx, [620, 700][v], n, 0.12) * 0.25
    return finish(at(chop, 0, int(n * SR)) + at(grit, 0, int(n * SR)) + ring[: int(n * SR)], 0.65, 0.04)


def bomb_fuse(ctx, v):
    """A bomb lands and its fuse burns: a clunk, then a spitting hiss with crackles."""
    n = 0.75
    t = tt(n)
    clunk = thump([200, 230][v], 90, 0.12, 0.03) * 0.6
    hiss = biquad(ctx.noise(n), "hp", [4500, 5200][v], 0.7) * np.minimum(1, t / 0.08) * 0.35
    out = at(clunk, 0, len(t)) + hiss
    for k in range(9):
        pop = biquad(ctx.noise(0.008), "bp", 3000 + 2000 * ctx.rng.uniform(), 2.0) * 0.5
        out += at(pop, 0.1 + 0.07 * k + 0.03 * ctx.rng.uniform(), len(t))
    return finish(out, 0.45, 0.04)


def bomb_boom(ctx, v):
    """A bomb bursts: a deep boom, a crack on top and a rumble of falling earth."""
    n = 1.2
    t = tt(n)
    boom = thump([75, 85][v], 28, 0.7, 0.22) * 1.0
    crack = biquad(ctx.noise(0.08), "hp", 1500, 0.7) * env(int(0.08 * SR), 0.0005, 0.03) * 1.1
    rumble = lp_sweep(ctx.noise(n), 1800, 160, 0.9, 12) * np.minimum(1, t / 0.02) * np.exp(-3.2 * t) * 0.8
    return finish(reverb(drive(at(boom, 0, len(t)) + at(crack, 0, len(t)) + rumble, 2.2), 0.2, 1.0, 0.3), 0.85, 0.06)


def wisp_call(ctx, v):
    """A lantern monk calls its wisps: glassy notes climbing in a ring, a breath under them."""
    n = 1.0
    t = tt(n)
    out = biquad(ctx.noise(n), "bp", 1200, 0.8) * np.sin(np.pi * t / n) * 0.12
    for k, f0 in enumerate(([660, 880, 990, 1320], [590, 790, 885, 1180])[v]):
        note = osc(np.full(int(0.5 * SR), float(f0)), "sine") * env(int(0.5 * SR), 0.01, 0.25) * (1 + 0.3 * osc(np.full(int(0.5 * SR), 6.0), "sine"))
        out += at(note * 0.35, 0.1 + 0.16 * k, len(t))
    return finish(reverb(out, 0.35, 1.2, 0.4), 0.45, 0.08)


def fire_roar(ctx, v):
    """A fire line runs along the ground: a whump that catches, then a roar and crackle moving off."""
    n = 1.0
    t = tt(n)
    whump = thump([110, 125][v], 40, 0.3, 0.08) * 0.7
    roar = lp_sweep(ctx.noise(n), 600, 2600, 0.8, 12) * np.minimum(1, t / 0.06) * np.exp(-2.4 * t) * 0.7
    out = at(whump, 0, len(t)) + roar
    for k in range(10):
        pop = biquad(ctx.noise(0.01), "bp", 2000 + 2500 * ctx.rng.uniform(), 2.0) * 0.45
        out += at(pop, 0.08 * k + 0.04 * ctx.rng.uniform(), len(t))
    return finish(drive(out, 1.6), 0.65, 0.06)


# ---- the second bands (15 Dec 2026): bone shards and poison bolts

def shard_raise(ctx, v):
    """A bone wraith raises its shards: dry bones clicking together as they rise, over a hollow breath."""
    n = 0.8
    t = tt(n)
    out = biquad(ctx.noise(n), "bp", [700, 620][v], 1.2) * np.sin(np.pi * t / n) * 0.18
    for k in range(14):
        click = biquad(ctx.noise(0.012), "bp", 1800 + 1600 * ctx.rng.uniform(), 3.0) * env(int(0.012 * SR), 0.0003, 0.004)
        out += at(click * (0.35 + 0.35 * k / 14), 0.04 + 0.05 * k + 0.015 * ctx.rng.uniform(), len(t))
    return finish(reverb(out, 0.25, 0.8, 0.3), 0.45, 0.06)


def shard_fling(ctx, v):
    """The shards are flung: a whip of air and a brittle rattle going away."""
    n = 0.4
    t = tt(n)
    whip = biquad(ctx.noise(n), "bp", [3200, 2800][v], 1.0) * np.minimum(1, t / 0.01) * np.exp(-11 * t)
    out = whip * 0.7
    for k in range(5):
        tick_ = metal(ctx, 2400 + 500 * k, 0.05, 0.012, (1.0, 2.7)) * 0.25
        out += at(tick_, 0.03 + 0.035 * k, len(t))
    return finish(out, 0.55, 0.03)


def poison_aim(ctx, v):
    """A plague doctor aims: a thick bubbling gurgle gathering, rising slowly."""
    n = 0.7
    t = tt(n)
    out = biquad(ctx.noise(n), "lp", 500, 0.8) * 0.15 * (t / n)
    for k in range(10):
        f0 = [260, 300][v] + 40 * k + 60 * ctx.rng.uniform()
        bub = osc(sweep(f0, f0 * 1.8, 0.05), "sine") * env(int(0.05 * SR), 0.004, 0.025)
        out += at(bub * (0.25 + 0.3 * k / 10), 0.05 + 0.06 * k + 0.02 * ctx.rng.uniform(), len(t))
    return finish(out, 0.4, 0.05)


def poison_spit(ctx, v):
    """A poison bolt loosed: a wet spit and a sticky slurp of the glob leaving."""
    n = 0.4
    t = tt(n)
    spit_ = biquad(ctx.noise(0.08), "bp", [1600, 1400][v], 1.5) * env(int(0.08 * SR), 0.001, 0.03)
    slurp = osc(sweep([520, 460][v], 180, 0.2), "sine") * env(int(0.2 * SR), 0.004, 0.08) * 0.5
    hiss = biquad(ctx.noise(n), "hp", 3500, 0.7) * np.exp(-9 * t) * 0.15
    return finish(at(spit_, 0, len(t)) + at(slurp, 0.01, len(t)) + hiss, 0.55, 0.03)


def poison_hiss(ctx, v):
    """A poison bolt strikes and the venom takes: a wet splash, then a sour sizzle on the skin."""
    n = 0.7
    t = tt(n)
    splash = biquad(ctx.noise(0.12), "bp", 900, 0.9) * env(int(0.12 * SR), 0.001, 0.04)
    thud = thump([180, 200][v], 90, 0.1, 0.03) * 0.5
    sizzle = biquad(ctx.noise(n), "hp", [5200, 4800][v], 0.8) * np.minimum(1, t / 0.08) * np.exp(-3.5 * t) * 0.3
    sizzle *= 0.7 + 0.3 * np.sin(2 * np.pi * 23 * t)
    return finish(at(splash, 0, len(t)) + at(thud, 0, len(t)) + sizzle, 0.55, 0.05)


def kill_tick(ctx, v):
    """A kill in a quick run (the game raises its pitch as the run goes on): a short glassy pluck over a soft knock."""
    n = 0.16
    pl = metal(ctx, [1046.5, 1174.7][v], n, 0.05, (1.0, 2.0, 3.0)) * 0.6
    knock = thump(300, 120, n, 0.02) * 0.5
    tick = biquad(ctx.noise(0.01), "hp", 4500) * env(int(0.01 * SR), 0.0003, 0.003) * 0.4
    return finish(pl + knock + at(tick, 0, int(n * SR)), 0.6)


def pickup(ctx, v):
    """Coin picked up in a run (its pitch rises as the run goes on): one bright clink and a tiny sparkle."""
    n = 0.18
    a = metal(ctx, [2350, 2640][v], n, 0.045, (1.0, 1.5, 2.4))
    sp = at(metal(ctx, 4700, 0.08, 0.02, (1.0, 1.33)), 0.03, int(n * SR)) * 0.3
    return finish(a * 0.7 + sp, 0.55)


def streak(ctx, v):
    """A long kill streak (25, 50, 100 ... kills without a pause): a war drum, then a dark rising call on brass and bell."""
    n = 1.3
    out = np.zeros(int(n * SR))
    out += at(thump(110, 40, 0.5, 0.18), 0, len(out))
    roots = [(146.83, 220.0, 293.66), (164.81, 246.94, 329.63), (174.61, 261.63, 349.23)][v]
    for k, fr in enumerate(roots):
        b = drive(osc(fr, "saw"), 1.8) * env(int(0.6 * SR), 0.01, 0.3, 3.0)
        out += at(lp_sweep(b, 600, 2600, 1.2, 8) * 0.35, 0.06 + 0.09 * k, len(out))
        out += at(metal(ctx, fr * 4, 0.7, 0.25, (1.0, 2.0, 3.01)) * 0.3, 0.06 + 0.09 * k, len(out))
    return finish(reverb(out, 0.25, 1.1, 0.4), 0.75, 0.1)


def drop_magic(ctx, v):
    """An UNCOMMON or RARE piece found: two soft chimes a fourth apart over a cloth flop."""
    n = 0.7
    out = np.zeros(int(n * SR))
    out += at(item(ctx, 0) * 0.4, 0, len(out))
    out += at(metal(ctx, 880, 0.5, 0.18, (1.0, 2.0, 3.01)) * 0.5, 0.03, len(out))
    out += at(metal(ctx, 1174.7, 0.5, 0.2, (1.0, 2.0, 3.01)) * 0.5, 0.12, len(out))
    return finish(reverb(out, 0.22, 0.9, 0.3), 0.6, 0.05)


def drop_epic(ctx, v):
    """An EPIC or RELIC piece found: a low gong under three rising bells and a breath of choir."""
    n = 1.4
    out = np.zeros(int(n * SR))
    out += metal(ctx, 110, n, 0.6, (1.0, 2.4, 3.9)) * 0.45
    for k, fr in enumerate((587.33, 739.99, 880.0)):
        out += at(metal(ctx, fr, 0.9, 0.35, (1.0, 2.0, 3.01)) * 0.5, 0.05 + 0.1 * k, len(out))
    out += at(choir(220.0, 1.0, 4, 0.01, ctx) * env(int(1.0 * SR), 0.1, 0.5, 3.0) * 0.25, 0.1, len(out))
    return finish(reverb(out, 0.3, 1.3, 0.5), 0.72, 0.1)


def drop_prismatic(ctx, v):
    """A PRISMATIC piece (one kill in a hundred thousand): a thunder-low swell, then a shimmering arpeggio that climbs
    two octaves through bells and glass, and a choir chord that hangs over it."""
    n = 2.3
    out = np.zeros(int(n * SR))
    t = tt(n)
    swell = lp_sweep(ctx.noise(n), 120, 900, 1.0, 12) * np.sin(np.pi * np.minimum(1, t / 0.6) / 2) * np.exp(-1.2 * np.maximum(0, t - 0.6)) * 0.4
    out += swell + at(thump(70, 30, 0.8, 0.35), 0.0, len(out)) * 0.8
    notes = (293.66, 369.99, 440.0, 554.37, 587.33, 739.99, 880.0, 1108.73, 1174.66)
    for k, fr in enumerate(notes):
        out += at(metal(ctx, fr * 2, 0.9, 0.3, (1.0, 2.0, 3.01, 4.2)) * (0.32 + 0.03 * k), 0.25 + 0.075 * k, len(out))
    for fr in (293.66, 369.99, 440.0):
        out += at(choir(fr, 1.4, 4, 0.01, ctx) * env(int(1.4 * SR), 0.2, 0.9, 2.5) * 0.18, 0.8, len(out))
    return finish(reverb(out, 0.35, 1.6, 0.6), 0.8, 0.2)


SOUNDS = [
    ("hit", hit, 3), ("spell", spell, 2), ("crit", crit, 1), ("hurt", hurt, 2), ("hero_death", hero_death, 1),
    ("mon_small", mon_small, 3), ("mon_big", mon_big, 2), ("gold", gold, 1), ("item", item, 1),
    ("rare", rare, 1), ("level_up", levelup, 1), ("horn", horn, 1), ("boss_roar", boss_roar, 1),
    ("boss_death", boss_death, 1), ("portal", portal, 1), ("ui_click", ui_click, 1), ("ui_open", ui_open, 1),
    ("ui_error", ui_error, 1), ("bell", bell, 1), ("chest", chest, 1),
    ("rite_toll", rite_toll, 1), ("rite_chant", rite_chant, 1), ("rite_won", rite_won, 1),
    ("curse_wake", curse_wake, 1), ("rare_spot", rare_spot, 1), ("camp_alarm", camp_alarm, 1),
    ("pick_strike", pick_strike, 2), ("rustle", rustle, 2), ("spit", spit, 2), ("splat", splat, 2),
    ("anvil", anvil, 2), ("coins", coins, 2), ("card", card, 2), ("seal", seal, 1),
    ("acid_spit", acid_spit, 2), ("acid_land", acid_land, 2), ("bolt_charge", bolt_charge, 2),
    ("bolt_fire", bolt_fire, 2), ("rune_hum", rune_hum, 2), ("rune_blast", rune_blast, 2),
    ("wolf_howl", wolf_howl, 2), ("ghost_moan", ghost_moan, 2), ("vampire_hiss", vampire_hiss, 2),
    ("wings", wings, 2),
    ("cast", cast, 2), ("fish_catch", fish_catch, 2), ("fish_bite", fish_bite, 2), ("line_slack", line_slack, 1), ("sizzle", sizzle, 2), ("smelt", smelt, 1), ("bind", bind, 1),
    ("cairn", cairn, 1), ("skill_up", skill_up, 1),
    ("bow_draw", bow_draw, 2), ("arrow_loose", arrow_loose, 2), ("arrow_thud", arrow_thud, 2), ("axe_throw", axe_throw, 2),
    ("axe_land", axe_land, 2), ("bomb_fuse", bomb_fuse, 2), ("bomb_boom", bomb_boom, 2), ("wisp_call", wisp_call, 2),
    ("fire_roar", fire_roar, 2), ("shard_raise", shard_raise, 2), ("shard_fling", shard_fling, 2), ("poison_aim", poison_aim, 2),
    ("poison_spit", poison_spit, 2), ("poison_hiss", poison_hiss, 2),

    ("kill_tick", kill_tick, 2), ("pickup", pickup, 2), ("streak", streak, 3),
    ("drop_magic", drop_magic, 1), ("drop_epic", drop_epic, 1), ("drop_prismatic", drop_prismatic, 1),
]


def names():
    out = []
    for name, _fn, count in SOUNDS:
        out += [name] if count == 1 else ["%s_%d" % (name, i + 1) for i in range(count)]
    return out


def render(name, seed):
    for base, fn, count in SOUNDS:
        if count == 1 and name == base:
            return fn(Ctx(seed, name), 0)
        if count > 1 and name.startswith(base + "_") and name[len(base) + 1:].isdigit():
            return fn(Ctx(seed, name), int(name[len(base) + 1:]) - 1)
    raise SystemExit("unknown sound " + name)


def write_wav(path, x):
    cap = int(MAX_SECS * SR)
    if len(x) > cap:  # a reverb tail that runs long is cut with a fade
        x = x[:cap].copy()
        x[-int(0.2 * SR):] *= np.linspace(1, 0, int(0.2 * SR))
    pcm = np.clip(np.round(x * 32767), -32768, 32767).astype("<i2")
    with wave.open(path, "wb") as w:
        w.setnchannels(1)
        w.setsampwidth(2)
        w.setframerate(SR)
        w.writeframes(pcm.tobytes())


def main(argv):
    seed = SEED
    out = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "..", "realm", "client", "audio", "sfx")
    want = []
    for a in argv:
        if a == "--list":
            print("\n".join(names()))
            return
        elif a.startswith("--seed="):
            seed = int(a[7:])
        elif a.startswith("--out="):
            out = a[6:]
        else:
            want.append(a)
    os.makedirs(out, exist_ok=True)
    total = 0
    for name in want or names():
        x = render(name, seed)
        p = os.path.join(out, name + ".wav")
        write_wav(p, x)
        total += os.path.getsize(p)
    print("sfx: %d files, %d bytes in %s" % (len(want or names()), total, os.path.normpath(out)))


if __name__ == "__main__":
    main(sys.argv[1:])
