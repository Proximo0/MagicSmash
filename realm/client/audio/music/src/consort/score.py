"""A piece for the consort: parts written in a small notation, a tempo that breathes, and the players' small
freedoms (when exactly a note falls, how loud, how true), all drawn from one seed so a piece renders the same twice.

NOTATION (one string a phrase; tokens split by spaces)
    d4:1  f#4:.5  bb3:1.5  a4:1/3   a note: name, octave (c4 = middle C), length in beats (kept until changed)
    r:2                             a rest
    [d3,a3,f4]:2                    a chord (rolled on a plucked instrument, a double stop on a bowed one)
    after a note:  ~ slurred into the next   ' short   _ held full   ^ accent   ! strong accent   , breath after
    before a note: tr trill   mo mordent   lm lower mordent   sl scoop up to it   g:c5 lean on c5 first
    pp p mp mf f ff                 loudness from here on;  < or > before notes ramps to the next loudness mark
    |                               a bar line: checked against the meter, so a miscounted bar is an error
"""
import re
import zlib
from fractions import Fraction

import numpy as np
from scipy import signal

from . import mix, voices, wav
from .samples import SR

PRE = 0.5    # seconds before the first beat that a player may start in (an early attack, a rolled chord)
TAIL = 10.0  # seconds after the last beat for strings and the hall to ring out
DYN = {"ppp": 0.2, "pp": 0.3, "p": 0.42, "mp": 0.54, "mf": 0.66, "f": 0.8, "ff": 0.93}
_PC = {"c": 0, "d": 2, "e": 4, "f": 5, "g": 7, "a": 9, "b": 11}
_NOTE = re.compile(r"^([a-g])([#b]?)(\d)$")
_TOKEN = re.compile(r"^(\[[^\]]+\]|[a-g][#b]?\d|r)(?::([0-9./]+))?([~'_^!,]*)$")
_HIT = re.compile(r"^([A-Za-z.])(?::([0-9./]+))?([\^!]*)$")
MINOR = (0, 2, 3, 5, 7, 8, 10)


def pitch(name):
    """'bb3' -> 58, 'f#4' -> 66 (c4 = 60)."""
    m = _NOTE.match(name)
    if not m:
        raise ValueError("not a note: %r" % name)
    return 12 * (int(m.group(3)) + 1) + _PC[m.group(1)] + {"#": 1, "b": -1, "": 0}[m.group(2)]


def _beats(text):
    return Fraction(text) if "/" in text else Fraction(str(float(text)))


class Note:
    def __init__(self, beat, beats, midi, vel):
        self.beat, self.beats, self.midi, self.vel = beat, beats, midi, vel
        self.slur = self.stacc = self.tenuto = self.breath = self.held = False
        self.accent = 0.0
        self.orn = self.grace = self.shape = self.stroke = None
        self.slide = 0.0
        self.voice = (0, 0)
        self.chord = None


def parse(text, meter, vel, kit=False):
    """The notes of a phrase (beats counted from its start), its length in beats and the loudness it ends at."""
    notes, pos, dur = [], Fraction(0), Fraction(1)
    ramp = orn = grace = None
    slide, chord_id = 0.0, 0
    for index, tok in enumerate(text.split()):
        if tok == "|":
            if pos % Fraction(str(meter)) != 0:
                bar = int(pos // Fraction(str(meter)))
                raise ValueError("bar %d is %s beats long, not %s (token %d of %r...)" % (bar + 1, float(pos % Fraction(str(meter))), meter, index, text[:60]))
            continue
        if tok in DYN:
            if ramp is not None and len(notes) > ramp[0]:
                first = notes[ramp[0]].beat
                for n in notes[ramp[0]:]:
                    n.vel = ramp[1] + (DYN[tok] - ramp[1]) * float((n.beat - first) / max(float(pos) - first, 1e-9))
            ramp, vel = None, DYN[tok]
            continue
        if tok in ("<", ">"):
            ramp = (len(notes), vel)
            continue
        if not kit and tok in ("tr", "mo", "lm"):
            orn = tok
            continue
        if not kit and tok == "sl":
            slide = 55.0
            continue
        if not kit and tok.startswith("g:"):
            grace = pitch(tok[2:])
            continue
        m = (_HIT if kit else _TOKEN).match(tok)
        if not m:
            raise ValueError("cannot read %r (token %d of %r...)" % (tok, index, text[:60]))
        if m.group(2):
            dur = _beats(m.group(2))
        what, flags = m.group(1), m.group(3)
        if what not in ("r", "."):
            names = what[1:-1].split(",") if what.startswith("[") else [what]
            chord_id += 1
            for k, name in enumerate(names):
                n = Note(float(pos), float(dur), 0 if kit else pitch(name), vel)
                n.stroke = name if kit else None
                n.slur, n.stacc, n.tenuto, n.breath = "~" in flags, "'" in flags, "_" in flags, "," in flags
                n.accent = 0.6 if "!" in flags else (0.3 if "^" in flags else 0.0)
                n.orn, n.grace, n.slide = orn, grace, slide
                n.voice = (0, k)
                n.chord = chord_id if len(names) > 1 else None
                notes.append(n)
            orn = grace = None
            slide = 0.0
        pos += dur
    return notes, float(pos), vel


class Track:
    """One player. gain: dB. pan: -1 left .. 1 right. width: how much of the recording's own stereo is kept.
    send: how much goes to the hall. jitter: seconds a note may fall early or late (one sigma). late: seconds this
    player sits behind the beat. strum: seconds between the notes of a rolled chord. gap: seconds of air between
    separate notes. vib: cents of vibrato a player adds to long notes of a recording that has none.
    scoop: the chance a longer note is slid up to. ring: seconds a plucked note is left ringing. tone: tone
    controls in place of the instrument's own (mix.tone). echo: (seconds, amount, Hz) a far wall's answer."""

    def __init__(self, score, inst, name, gain=0.0, pan=0.0, width=0.6, send=0.25, jitter=0.012, late=0.0, strum=0.028,
                 gap=0.02, vib=0.0, scoop=0.0, ring=None, hold=0.9, loose=0.06, scale=None, lowpass=None, highpass=None,
                 echo=None, keep=None, tone=None):
        self.score, self.inst, self.name = score, voices.instrument(inst), name
        self.gain, self.pan, self.width, self.send = gain, pan, width, send
        self.jitter, self.late, self.strum, self.gap, self.vib, self.scoop = jitter, late, strum, gap, vib, scoop
        self.ring, self.hold, self.loose, self.keep = ring, hold, loose, keep
        self.scale = scale
        self.lowpass, self.highpass, self.echo = lowpass, highpass, echo
        self.tone = tuple(getattr(self.inst, "tone", ())) if tone is None else tuple(tone)
        self.notes = []
        self.cursor = 0.0
        self.vel = DYN["mf"]
        self._voices = 0
        self._rng = np.random.default_rng([score.seed, zlib.crc32(name.encode())])
        self._drift = [(self._rng.uniform(5.0, 9.0), self._rng.uniform(0, 6.28)), (self._rng.uniform(11.0, 17.0), self._rng.uniform(0, 6.28))]

    def play(self, text, at=None, vel=None, shift=0, shape=None):
        """Adds a phrase at beat `at` (or where the last one ended); returns the beat it ends on."""
        start = self.cursor if at is None else float(at)
        notes, length, self.vel = parse(text, self.score.meter, DYN.get(vel, vel) if vel is not None else self.vel, kit=self.inst.kind == "perc")
        self._voices += 1
        for n in notes:
            n.beat += start
            n.midi += shift
            n.voice = (self._voices, n.voice[1])
            n.shape = shape
            self.notes.append(n)
        self.cursor = start + length
        return self.cursor

    def hold_note(self, beat, name, beats, vel, shape="flat"):
        """A long held note (a drone, a pedal): the bow changes as often as the length needs."""
        n = Note(float(beat), float(beats), pitch(name) if isinstance(name, str) else int(name), DYN.get(vel, vel))
        n.held, n.shape = True, shape
        self._voices += 1
        n.voice = (self._voices, 0)
        self.notes.append(n)
        return n

    def _when(self, beat):
        t = self.score.seconds(beat)
        wander = sum(np.sin(2 * np.pi * t / period + phase) for period, phase in self._drift) * 0.4 * self.jitter
        return t + self.late + wander + float(np.clip(self._rng.normal(0.0, self.jitter), -2.2 * self.jitter, 2.2 * self.jitter))

    def _vel(self, n):
        beat_in_bar = n.beat % self.score.meter
        lean = 1.03 if beat_in_bar < 1e-6 else 1.0
        return float(np.clip(n.vel * lean * (1.0 + self._rng.normal(0.0, self.loose)), 0.05, 1.0))

    def _neighbour(self, midi, up):
        scale = self.scale if self.scale is not None else self.score.scale
        for s in (1, 2, 3):
            if (midi + (s if up else -s)) % 12 in scale:
                return s
        return 2

    def _add(self, buf, audio, t, lead=0):
        a = int(round((PRE + t) * SR)) - lead
        if a < 0:
            audio, a = audio[-a:], 0
        n = min(len(audio), len(buf) - a)
        if n > 0:
            buf[a:a + n] += audio[:n]

    def perform(self, frames):
        """The part as the player plays it: float32 [frames, 2], beat 0 at PRE seconds."""
        buf = np.zeros((frames, 2), np.float32)
        kind = self.inst.kind
        if kind == "perc":
            for n in sorted(self.notes, key=lambda n: n.beat):
                self._add(buf, self.inst.hit(n.stroke, float(np.clip(self._vel(n) * (1.0 + n.accent * 0.5), 0.05, 1.0)), self._rng), self._when(n.beat))
        elif kind in ("plucked", "keyed"):
            self._pluck(buf)
        else:
            self._sustain(buf)
        return buf

    def _pluck(self, buf):
        sc, rng, inst = self.score, self._rng, self.inst
        groups = {}
        for n in self.notes:
            groups.setdefault((n.voice[0], round(n.beat, 6), n.chord), []).append(n)
        events = []
        for (_, beat, chord), members in groups.items():
            base = self._when(beat)
            members.sort(key=lambda n: n.midi)
            steps = np.cumsum([0.0] + [self.strum * rng.uniform(0.6, 1.4) for _ in members[1:]]) if chord is not None else [0.0]
            for n, off in zip(members, steps):
                events.append([base + off - 0.35 * steps[-1], n])
        events.sort(key=lambda e: e[0])
        for i, (t, n) in enumerate(events):
            again = next((u for u, m in events[i + 1:] if m.midi == n.midi), None)
            length = sc.seconds(n.beat + n.beats) - sc.seconds(n.beat)
            damp_at = None if again is None else max(again - t - 0.01, 0.03)
            if inst.kind == "keyed":
                up = max(0.07, length * (0.45 if n.stacc else (1.0 if n.tenuto or n.slur else self.hold)))
                damp_at = up if damp_at is None else min(up, damp_at)
            elif n.stacc:
                damp_at = min(0.22, damp_at or 9.9)
            vel = float(np.clip(self._vel(n) * (1.0 + n.accent * 0.35), 0.05, 1.0))
            self._add(buf, voices.plucked(inst, n.midi, vel, rng, ring=self.ring, damp_at=damp_at, damp=0.07 if inst.kind == "keyed" else 0.05), t)
            if inst.kind == "keyed":
                noise = voices.key_up(inst, n.midi, vel, rng)
                if noise is not None:
                    self._add(buf, noise, t + damp_at)

    def _sustain(self, buf):
        sc, rng, inst = self.score, self._rng, self.inst
        chains = {}
        for n in sorted(self.notes, key=lambda n: (n.beat, n.midi)):
            chains.setdefault(n.voice, []).append(n)
        for seq in chains.values():
            on = [self._when(n.beat) for n in seq]
            joined = False
            for i, n in enumerate(seq):
                nxt = seq[i + 1] if i + 1 < len(seq) else None
                tie = n.slur and nxt is not None and abs(nxt.beat - (n.beat + n.beats)) < 1e-6
                length = sc.seconds(n.beat + n.beats) - sc.seconds(n.beat)
                if tie:
                    dur = on[i + 1] - on[i]
                elif n.stacc:
                    dur = max(0.07, length * 0.5)
                else:
                    dur = max(0.07, length - (0.0 if n.tenuto or n.held else self.gap) - (0.12 if n.breath else 0.0))
                dur = max(dur, 0.05)
                vel = self._vel(n)
                kw = dict(mode="legato" if joined else "bow", from_midi=seq[i - 1].midi if joined else None, xfade_out=tie,
                          accent=n.accent, orn=n.orn, grace=n.grace, slide=n.slide)
                if n.shape:
                    kw["shape"] = n.shape
                if n.orn in ("tr", "mo"):
                    kw["step"] = self._neighbour(n.midi, True)
                elif n.orn == "lm":
                    kw["step"] = self._neighbour(n.midi, False)
                if not joined:
                    if self.keep is not None:
                        kw["keep"] = self.keep
                    elif dur < 0.3:
                        kw["keep"] = min(0.05, inst.keep)
                    elif dur < 0.8:
                        kw["keep"] = min(0.09, inst.keep)
                    if self.scoop and not n.slide and dur > 0.35 and rng.random() < self.scoop:
                        kw["slide"] = rng.uniform(25.0, 60.0)
                if self.vib and dur > 0.6:
                    kw["vibrato"] = self.vib * rng.uniform(0.7, 1.2)
                audio, lead = voices.held(inst, n.midi, dur, vel, rng, **kw)
                self._add(buf, audio, on[i], lead)
                joined = tie


class Score:
    """A piece: its tempo, its players, its room. `meter` is beats to the bar, `bpm` beats a minute.
    loop=False makes a piece that plays once and rings out (a sting)."""

    def __init__(self, name, bpm, meter=4, bars=None, seed=1, loop=True, target=-16.0, scale=MINOR, key=2):
        self.name, self.bpm, self.meter, self.bars, self.seed, self.loop, self.target = name, float(bpm), meter, bars, seed, loop, target
        self.scale = set((key + s) % 12 for s in scale)
        self.tracks = []
        self._tempo = []
        self._grid = None
        self.room = dict(seed=seed, rt=(3.0, 2.4, 1.2), predelay=0.02, early=0.35)
        self.dark = None
        self.end_db = -60.0  # a piece that plays once ends where its ring falls under this (dB of full scale)
        self.facts = {}
        self.stems = None  # set to {} before render() to keep each player's dry part

    def track(self, inst, name=None, **mixing):
        t = Track(self, inst, name or inst, **mixing)
        self.tracks.append(t)
        return t

    def bar(self, number, beat=0.0):
        """The beat at which bar `number` (from 1) starts, plus `beat` beats."""
        return (number - 1) * self.meter + beat

    def hall(self, rt=(3.0, 2.4, 1.2), predelay=0.02, early=0.35):
        self.room.update(rt=rt, predelay=predelay, early=early)

    def ease(self, start, end, factor):
        """The tempo bends by `factor` (0.85: slower) between beats `start` and `end`: a ritardando into a
        cadence, a push through the middle of a phrase. It eases in and comes back by `end`."""
        self._tempo.append((float(start), float(end), float(factor), "arch"))
        self._grid = None

    def rit(self, start, end, factor):
        """Slows steadily from beat `start` to `factor` of the tempo at beat `end`, then is back in tempo."""
        self._tempo.append((float(start), float(end), float(factor), "ramp"))
        self._grid = None

    def total_beats(self):
        if self.bars is not None:
            return self.bars * self.meter
        last = max(n.beat + n.beats for t in self.tracks for n in t.notes)
        return float(np.ceil(last / self.meter - 1e-9) * self.meter)

    def seconds(self, beat):
        """The time of `beat`, through every bend of the tempo."""
        if self._grid is None:
            end = self.total_beats() + 4 * self.meter
            b = np.arange(0.0, end + 1e-9, 1.0 / 32.0)
            speed = np.ones(len(b))
            for start, stop, factor, kind in self._tempo:
                u = np.clip((b - start) / max(stop - start, 1e-9), 0.0, 1.0)
                inside = (b >= start) & (b < stop)
                curve = np.sin(np.pi * u) ** 2 if kind == "arch" else u
                speed *= np.where(inside, 1.0 + (factor - 1.0) * curve, 1.0)
            step = 60.0 / (self.bpm * speed) / 32.0
            self._grid = (b, np.concatenate([[0.0], np.cumsum(0.5 * (step[:-1] + step[1:]))]))
        return float(np.interp(beat, self._grid[0], self._grid[1])) if beat >= 0 else beat * 60.0 / self.bpm

    def clashes(self, least=0.5):
        """Notes a semitone apart that sound together for `least` beats or more: [(bar, beat, a, b, beats)].
        A plucked note counts as sounding for two beats at most. For the composer to read, not a rule."""
        slices = {}
        for t in self.tracks:
            if t.inst.kind == "perc":
                continue
            short = t.inst.kind in ("plucked", "keyed")
            for n in t.notes:
                a, b = int(round(n.beat * 4)), int(round((n.beat + (min(n.beats, 2.0) if short else n.beats)) * 4))
                for q in range(a, max(b, a + 1)):
                    slices.setdefault(q, set()).add((t.name, n.midi))
        runs = {}
        for q in sorted(slices):
            sounding = sorted(slices[q], key=lambda x: x[1])
            for i, (ta, ma) in enumerate(sounding):
                for tb, mb in sounding[i + 1:]:
                    if (mb - ma) % 12 in (1, 11):
                        key = (ta, ma, tb, mb)
                        first, last = runs.get(key + (q - 1,), (q, q - 1))
                        runs.pop(key + (q - 1,), None)
                        runs[key + (q,)] = (first, q)
        out = []
        for (ta, ma, tb, mb, _), (first, last) in runs.items():
            beats = (last - first + 1) / 4.0
            if beats >= least:
                out.append((first // int(self.meter * 4) + 1, (first % int(self.meter * 4)) / 4.0, "%s %d" % (ta, ma), "%s %d" % (tb, mb), beats))
        return sorted(out)

    def render(self):
        """The finished stereo recording (float32 [n, 2]) and what was measured in it."""
        beats = self.total_beats()
        length = int(round(self.seconds(beats) * SR))
        pre, tail = int(PRE * SR), int(TAIL * SR)
        frames = pre + length + tail
        if self.loop and length < tail:
            raise ValueError("a loop must be longer than %s s" % TAIL)
        dry = np.zeros((length if self.loop else frames, 2), np.float64)
        bus = np.zeros_like(dry)
        levels = {}
        for t in self.tracks:
            raw = t.perform(frames)
            if self.loop:
                # What rings past the end is already sounding at the start; what started before the first beat ends the loop.
                part = raw[pre:pre + length].copy()
                part[:tail] += raw[pre + length:]
                part[length - pre:] += raw[:pre]
            else:
                part = raw
            part = part.astype(np.float64)
            for corner, kind in ((t.highpass, "highpass"), (t.lowpass, "lowpass")):
                if corner:
                    sos = signal.butter(2, corner, kind, fs=SR, output="sos")
                    part = mix.twice(lambda v: signal.sosfilt(sos, v, axis=0), part, self.loop)
            if t.tone:
                part = mix.tone(part, t.tone, self.loop)
            mid, side = 0.5 * (part[:, 0] + part[:, 1]), 0.5 * (part[:, 0] - part[:, 1])
            angle = (t.pan + 1.0) * np.pi / 4.0
            g = 10 ** (t.gain / 20.0)
            placed = np.stack([mid * np.sqrt(2.0) * np.cos(angle) + side * t.width, mid * np.sqrt(2.0) * np.sin(angle) - side * t.width], axis=1) * g
            dry += placed
            bus += placed * t.send
            if t.echo:
                # A far wall's answer: the part again, late, dull and mostly in the hall.
                delay, amount, corner = t.echo
                sos = signal.butter(2, corner, "lowpass", fs=SR, output="sos")
                again = mix.twice(lambda v: signal.sosfilt(sos, v, axis=0), placed[:, ::-1], self.loop)
                again = np.roll(again, int(delay * SR), axis=0)
                if not self.loop:
                    again[:int(delay * SR)] = 0.0
                dry += again * amount * 0.5
                bus += again * amount
            levels[t.name] = round(float(10 * np.log10(np.mean(placed ** 2) + 1e-20)), 1)
            if self.stems is not None:
                self.stems[t.name] = placed.astype(np.float32)
        wet = mix.reverb(bus, mix.make_ir(**self.room), self.loop)
        if len(wet) > len(dry):
            # A piece that plays once: the hall rings on after the players have stopped.
            dry = np.concatenate([dry, np.zeros((len(wet) - len(dry), 2))])
        out, facts = mix.master(dry + wet, target=self.target, loop=self.loop, dark=self.dark)
        if not self.loop:
            # Starts at the first sound, ends when the hall has gone quiet.
            loud = np.nonzero(np.abs(out).max(axis=1) > 10 ** (self.end_db / 20.0))[0]
            a, b = max(int(loud[0]) - int(0.01 * SR), 0), min(int(loud[-1]) + int(0.3 * SR), len(out))
            out = out[a:b].copy()
            k = int(0.3 * SR)
            out[-k:] *= np.linspace(1.0, 0.0, k, dtype=np.float32)[:, None]
        facts.update(seconds=round(len(out) / SR, 3), bars=round(beats / self.meter, 2), notes=sum(len(t.notes) for t in self.tracks),
                     wet_db=round(float(10 * np.log10(np.mean(wet ** 2) / (np.mean(dry ** 2) + 1e-20) + 1e-20)), 1), parts=levels)
        self.facts = facts
        return out, facts

    def write(self, folder):
        """Renders to `folder`/<name>.wav (24 bit) and prints one line of facts."""
        import os
        out, facts = self.render()
        os.makedirs(folder, exist_ok=True)
        wav.write(os.path.join(folder, self.name + ".wav"), out, SR, 24)
        voices.store().save()
        print("%s %s" % (self.name, " ".join("%s=%s" % (k, v) for k, v in facts.items() if k != "parts")))
        return facts
