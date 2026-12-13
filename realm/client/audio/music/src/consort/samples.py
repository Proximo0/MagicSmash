"""The recordings the consort plays: where they are, and what was measured in each.

Every sound in the Horde & Hearth soundtrack is a recording of a real instrument from two CC0 libraries by Versilian
Studios (fetched by ../fetch_samples.sh into $HH_SAMPLES, default ~/.cache/hh-music-samples; never committed):
    VSCO-2-CE  https://github.com/sgossner/VSCO-2-CE   solo violin, solo double bass, string sections
    VCSL       https://github.com/sgossner/VCSL        harps, harpsichords, bowed psaltery, recorders, organ, drums
The libraries name their files by note and loudness but not by one rule (the octave numbers differ, some sets are
20 cents flat, the levels vary by 20 dB), so each file is measured once: where the note starts, where its attack
ends, how long it holds, how loud it is and how far off pitch. The measurements are kept beside the samples.
"""
import json
import os
import re

import numpy as np
from scipy import ndimage, signal

from . import wav

SR = 44100
ANALYSIS_VERSION = 6
_NOTE = {"C": 0, "D": 2, "E": 4, "F": 5, "G": 7, "A": 9, "B": 11}
SUSTAINED = ("bowed", "blown", "organ")
_BLOCK = 256


def root():
    r = os.environ.get("HH_SAMPLES", os.path.join(os.path.expanduser("~"), ".cache", "hh-music-samples"))
    if not os.path.isdir(os.path.join(r, "VCSL")) or not os.path.isdir(os.path.join(r, "VSCO-2-CE")):
        raise SystemExit("samples not found under %s: run fetch_samples.sh (see README.md)" % r)
    return r


def note_number(name):
    """'A#3' -> 58 (C4 = 60)."""
    m = re.fullmatch(r"([A-Ga-g])(#|b)?(-?\d)", name)
    if not m:
        raise ValueError("not a note: %r" % name)
    return 12 * (int(m.group(3)) + 1) + _NOTE[m.group(1).upper()] + {"#": 1, "b": -1, None: 0}[m.group(2)]


def hz(midi):
    return 440.0 * 2.0 ** ((midi - 69.0) / 12.0)


def pitch_track(seg, midi):
    """The pitch of the tone in `seg` against `midi`, frame by frame: cents (within +-100) and each frame's weight.
    Each frame holds twelve periods or more; its autocorrelation's peak near four periods, refined between the
    samples, gives the period."""
    period = SR / hz(midi)
    size = 2048
    while size < 12 * period:
        size *= 2
    hop = size // 4
    if len(seg) < size + hop:
        return np.zeros(0), np.zeros(0)
    count = 1 + (len(seg) - size) // hop
    frames = np.lib.stride_tricks.sliding_window_view(seg, size)[::hop][:count].astype(np.float64)
    frames = frames - frames.mean(axis=1, keepdims=True)
    ac = np.fft.irfft(np.abs(np.fft.rfft(frames, 2 * size, axis=1)) ** 2, axis=1)[:, :size]
    k = 4
    lo, hi = int(k * period * 0.944), int(k * period * 1.06) + 2
    i = lo + np.argmax(ac[:, lo:hi], axis=1)
    rows = np.arange(count)
    y0, y1, y2 = ac[rows, i - 1], ac[rows, i], ac[rows, i + 1]
    den = y0 - 2 * y1 + y2
    frac = np.where(np.abs(den) > 1e-12, 0.5 * (y0 - y2) / np.where(np.abs(den) > 1e-12, den, 1.0), 0.0)
    cents = 1200.0 * np.log2(k * period / (i + np.clip(frac, -1, 1)))
    return cents, np.sqrt(np.mean(frames ** 2, axis=1))


def fine_cents(seg, midi):
    """How far the tone in `seg` is from `midi` in cents: the mean of its pitch track (a vibrato averages out),
    leaving out the quietest frames and the wildest tenth at each end."""
    cents, weight = pitch_track(seg, midi)
    if len(cents) == 0:
        return 0.0
    keep = cents[weight >= 0.3 * weight.max()]
    keep = np.sort(keep)
    cut = len(keep) // 10
    keep = keep[cut:len(keep) - cut] if len(keep) > 10 else keep
    return float(np.mean(keep))


class Sample:
    """One recording. `data` (float32 [n, 2] at SR) loads when first asked for."""

    def __init__(self, store, rel, midi, kind):
        self.store, self.rel, self.midi, self.kind = store, rel, midi, kind
        self._data = None
        self._blocks = None
        self.start = self.attack = self.hold = self.end = 0
        self.level = -30.0
        self.cents = 0.0

    @property
    def data(self):
        if self._data is None:
            x, sr = wav.read(os.path.join(self.store.root, self.rel))
            if x.shape[1] == 1:
                x = np.repeat(x, 2, axis=1)
            elif x.shape[1] > 2:
                x = x[:, :2]
            if sr != SR:
                x = signal.resample_poly(x, SR, sr, axis=0).astype(np.float32)
            self._data = np.ascontiguousarray(x, dtype=np.float32)
        return self._data

    def level_between(self, a, b):
        """dB RMS of the recording between two positions (to within a few milliseconds)."""
        if self._blocks is None:
            mono = self.data.mean(axis=1).astype(np.float64)
            count = len(mono) // _BLOCK
            self._blocks = np.concatenate([[0.0], np.cumsum((mono[:count * _BLOCK].reshape(count, _BLOCK) ** 2).sum(axis=1))])
        i, j = int(a) // _BLOCK, min(int(b) // _BLOCK, len(self._blocks) - 1)
        if j - i < 2:
            return self.level
        return float(10 * np.log10((self._blocks[j] - self._blocks[i]) / ((j - i) * _BLOCK) + 1e-14))

    def measure(self):
        """start: just before the sound; attack: where it reaches its held level; hold: where the held part ends;
        end: where the tail has died away. level: dB RMS of the held part (of the first quarter second for a
        plucked or struck sound). cents: the pitch against the note the file is named for."""
        x = self.data
        mono = x.mean(axis=1)
        n = len(mono)
        env = ndimage.uniform_filter1d(np.abs(mono), size=int(0.012 * SR))
        peak = float(env.max()) + 1e-12
        tail = np.nonzero(env > peak * 10 ** (-52 / 20.0))[0]
        self.end = int(min(n, (tail[-1] if len(tail) else n) + int(0.05 * SR)))
        if self.kind in SUSTAINED:
            onset = int(np.argmax(env > 0.06 * peak))
            a, b = onset + int(0.3 * SR), min(onset + int(2.0 * SR), self.end)
            ref = float(np.median(env[a:b])) if b > a + 100 else peak * 0.5
            up = np.nonzero(env[onset:] >= 0.7 * ref)[0]
            self.attack = onset + (int(up[0]) if len(up) else 0)
            held = np.nonzero(env >= 0.45 * ref)[0]
            self.hold = int(held[-1]) if len(held) else self.end
            # A string can ring on for seconds after the bow has left it, well above that line. The held part
            # ends where the level first stays 6 dB under what it was in the second after the attack.
            rms = np.sqrt(ndimage.uniform_filter1d(mono.astype(np.float64) ** 2, size=int(0.08 * SR)))
            first = rms[self.attack:min(self.attack + SR, self.hold)]
            if len(first) > 100:
                under = (rms[:self.hold] < 0.5 * float(np.median(first))).astype(np.int8)
                under[:min(self.attack + int(0.3 * SR), self.hold)] = 0
                run = int(0.2 * SR)
                stays = np.nonzero(np.convolve(under, np.ones(run, np.int32), "valid") >= run)[0]
                if len(stays):
                    self.hold = int(stays[0])
            self.start = max(onset - int(0.02 * SR), 0)
            seg = mono[self.attack:min(self.hold, self.attack + 4 * SR)]
            self.level = float(20 * np.log10(np.sqrt(np.mean(seg ** 2)) + 1e-9)) if len(seg) > 100 else -40.0
            pitch_seg = mono[self.attack + int(0.1 * SR):min(self.hold, self.attack + int(5.0 * SR))]
        else:
            hard = np.abs(mono)
            onset = int(np.argmax(hard > 0.1 * hard.max()))
            self.start = max(onset - int(0.002 * SR), 0)
            self.attack = onset
            self.hold = self.end
            seg = mono[onset:min(onset + int(0.25 * SR), self.end)]
            self.level = float(20 * np.log10(np.sqrt(np.mean(seg ** 2)) + 1e-9)) if len(seg) > 100 else -40.0
            pitch_seg = mono[onset + int(0.03 * SR):min(onset + int(0.8 * SR), self.end)]
        self.cents = fine_cents(pitch_seg, self.midi) if self.midi is not None and self.kind != "perc" else 0.0
        return [self.start, self.attack, self.hold, self.end, round(self.level, 2), round(self.cents, 1)]


class Store:
    """All samples by path under the sample folder, with their measurements cached in analysis.json there."""

    def __init__(self):
        self.root = root()
        self.samples = {}
        self._cache_path = os.path.join(self.root, "analysis-v%d.json" % ANALYSIS_VERSION)
        self._cache = {}
        self._dirty = False
        if os.path.exists(self._cache_path):
            with open(self._cache_path) as f:
                self._cache = json.load(f)

    def get(self, rel, midi, kind):
        key = "%s|%s|%s" % (rel, midi, kind)
        s = self.samples.get(key)
        if s is None:
            s = Sample(self, rel, midi, kind)
            got = self._cache.get(key)
            if got is None:
                got = s.measure()
                self._cache[key] = got
                self._dirty = True
            s.start, s.attack, s.hold, s.end, s.level, s.cents = got
            self.samples[key] = s
        return s

    def save(self):
        if self._dirty:
            tmp = self._cache_path + ".tmp"
            with open(tmp, "w") as f:
                json.dump(self._cache, f)
            os.replace(tmp, self._cache_path)
            self._dirty = False

    def scan(self, folder, pattern, octave, kind, layer_of=None):
        """The files of `folder` that match `pattern` (group 1 the note name, group 2 the loudness layer when
        `layer_of` maps it to 0 = soft .. n = loud): a list of layers, each {midi: [Sample, ...]}."""
        rx = re.compile(pattern)
        layers = {}
        base = os.path.join(self.root, folder)
        for name in sorted(os.listdir(base)):
            m = rx.search(name)
            if not m:
                continue
            midi = note_number(m.group(1)) + 12 * octave
            layer = layer_of[m.group(2)] if layer_of else 0
            layers.setdefault(layer, {}).setdefault(midi, []).append(self.get(folder + "/" + name, midi, kind))
        if not layers:
            raise SystemExit("no samples match %s in %s" % (pattern, base))
        return [layers[k] for k in sorted(layers)]
