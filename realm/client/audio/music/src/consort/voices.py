"""The consort's instruments and how one note of each is played from its recordings.

A note is never synthesised: it is a stretch of a real recording, read at the speed that gives the pitch asked for
(the nearest recorded note is at most a few semitones away), shaped by a bow, breath or finger the way a player
would: a bowed note swells and has its own slightly different pitch, a slur glides into the next note inside one
bow, a trill or a mordent is fingered inside the note, a plucked string rings on until it is plucked again, a
harpsichord key lets go with the instrument's own key-up noise.
"""
import numpy as np

from .samples import SR, hz, Store

_FLOOR = 1e-9


def read_at(data, pos):
    """`data` ([n, 2]) read at the fractional positions `pos` (Catmull-Rom between samples); silence past its ends."""
    i = np.floor(pos).astype(np.int64)
    f = (pos - i).astype(np.float32)[:, None]
    ok = (i >= 1) & (i < len(data) - 2)
    i = np.clip(i, 1, len(data) - 3)
    y0, y1, y2, y3 = data[i - 1], data[i], data[i + 1], data[i + 2]
    out = ((((y3 - y0) * 0.5 + (y1 - y2) * 1.5) * f + (y0 - y1 * 2.5 + y2 * 2.0 - y3 * 0.5)) * f + (y2 - y0) * 0.5) * f + y1
    return out * ok[:, None]


def _smooth(x, secs):
    k = max(int(secs * SR) | 1, 3)
    w = np.hanning(k + 2)[1:-1]
    return np.convolve(np.pad(x, (k // 2, k // 2), mode="edge"), w / w.sum(), mode="valid")


class Instrument:
    """Recordings by loudness layer and note, and the numbers that say how this instrument is played.

    ref: the level (dB RMS) every note is brought to at full loudness, so no recorded note sticks out.
    dyn: how many dB softer the softest note is. split: the loudness at which the loud layer takes over.
    sound_shift: semitones the whole instrument is played away from its recordings (-12: an octave down).
    release: seconds a note takes to die after its end. xfade: seconds of a slur's crossfade.
    detune: how far a note may sit from true, in cents (one sigma). keep: seconds of a slow recorded attack to keep.
    ring: seconds a plucked note may ring. reach: how far (semitones) a recording may be bent to a note.
    tone: this instrument's tone controls (mix.tone), setting its close microphone back into the hall.
    """

    def __init__(self, name, kind, layers, releases=None, ref=-24.0, dyn=18.0, split=0.6, sound_shift=0, release=0.14,
                 xfade=0.07, detune=4.0, keep=0.10, ring=7.0, reach=4, neighbour=0.2, rel_gain=-13.0, tone=()):
        self.name, self.kind, self.layers, self.releases = name, kind, layers, releases
        self.ref, self.dyn, self.split, self.sound_shift = ref, dyn, split, sound_shift
        self.release, self.xfade, self.detune, self.keep, self.ring = release, xfade, detune, keep, ring
        self.reach, self.neighbour, self.rel_gain, self.tone = reach, neighbour, rel_gain, tuple(tone)
        self._last = None

    def span(self):
        notes = sorted(m for layer in self.layers for m in layer)
        return notes[0] + self.sound_shift - self.reach, notes[-1] + self.sound_shift + self.reach

    def pick(self, midi, vel, rng, layers=None):
        """The recording for this note: (sample, playing speed, gain)."""
        layers = layers or self.layers
        want = min(len(layers) - 1, int(vel >= self.split) * (len(layers) - 1))
        target = midi - self.sound_shift
        layer = notes = None
        # The layer for this loudness, or the nearest layer that has a recording close enough to the note.
        for k in sorted(range(len(layers)), key=lambda k: abs(k - want)):
            notes = sorted(layers[k], key=lambda m: (abs(m - target), m))
            if abs(notes[0] - target) <= self.reach + 0.5:
                layer = layers[k]
                break
        if layer is None:
            raise ValueError("%s cannot play note %d (its recordings span %d..%d)" % ((self.name, midi) + self.span()))
        choice = notes[0]
        if len(notes) > 1 and abs(notes[1] - target) <= 2 and rng.random() < self.neighbour:
            choice = notes[1]
        takes = layer[choice]
        smp = takes[int(rng.integers(len(takes)))]
        if len(takes) > 1 and smp is self._last:
            smp = takes[(takes.index(smp) + 1) % len(takes)]
        self._last = smp
        speed = 2.0 ** ((midi - (smp.midi + self.sound_shift) - smp.cents / 100.0) / 12.0) * 2.0 ** (self.sound_shift / 12.0)
        return smp, speed, 10 ** ((min(max(vel, 0.0), 1.0) - 1.0) * self.dyn / 20.0)

    def trim(self, smp, level=None):
        """The gain that brings a recording (or the stretch of it at `level` dB) to this instrument's level."""
        level = smp.level if level is None else float(np.clip(level, smp.level - 15.0, smp.level + 8.0))
        return 10 ** (min(self.ref - level, 36.0) / 20.0)


def sustained(inst, midi, dur, vel, rng, mode="bow", from_midi=None, keep=None, shape="auto", accent=0.0, slide=0.0,
              orn=None, step=2, grace=None, vibrato=0.0, release=None, xfade_out=False, cents=None, flat=False,
              use=None, xfade=None):
    """One bowed or blown note of `dur` seconds: (audio [n, 2], lead) where `lead` is how many samples before the
    note's time the audio begins (a real attack starts a little early so the note speaks on time).

    mode "bow": a new bow or breath from the recorded attack. "legato": under the bow of the note before,
    starting inside the held part and crossfading in, with the pitch gliding from `from_midi`.
    shape: the bow's pressure over the note ("swell", "decay", "cresc", "dim", "flat"; "auto" picks by length).
    orn: "tr" trill, "mo" upper mordent, "lm" lower mordent, fingered inside the note; `step` its distance in
    semitones. grace: a leaning note (a note number) the note starts from. slide: cents the note scoops up from.
    """
    smp, speed, gain = use or inst.pick(midi, vel, rng)
    xfade = inst.xfade if xfade is None else xfade
    rel = inst.release if release is None else release
    if xfade_out:
        rel = xfade
    if mode == "legato":
        pos0 = smp.attack + rng.uniform(0.03, 0.10) * SR
        fade_in, lead = xfade, 0
    else:
        keep = inst.keep if keep is None else keep
        pos0 = max(float(smp.start), smp.attack - keep * SR * speed)
        fade_in = 0.006 if pos0 <= smp.start + 1 else min(0.03, keep * 0.5)
        lead = int(min(0.45 * (smp.attack - pos0) / speed, 0.07 * SR))
    n = lead + int((dur + rel) * SR)
    t = (np.arange(n) - lead) / SR
    # Pitch: this note's own intonation, then what the fingers do inside it.
    bend = np.full(n, float(np.clip(rng.normal(0.0, inst.detune), -2 * inst.detune, 2 * inst.detune)) if cents is None else cents)
    moves = False
    if mode == "legato" and from_midi is not None:
        gap = float(np.clip((from_midi - midi) * 100.0 * 0.4, -160.0, 160.0))
        bend += gap * np.exp(-np.maximum(t, 0.0) / 0.016)
        moves = True
    if slide:
        bend -= slide * np.exp(-np.maximum(t, 0.0) / 0.035)
        moves = True
    if grace is not None:
        lean = min(0.12, dur * 0.3)
        bend += (grace - midi) * 100.0 * (t < lean)
        moves = True
    if orn in ("mo", "lm"):
        a = min(0.075, dur * 0.2)
        b = a + min(0.085, dur * 0.25)
        bend += (step if orn == "mo" else -step) * 100.0 * ((t >= a) & (t < b))
        moves = True
    elif orn == "tr":
        span = min(dur * 0.75, 1.4)
        # From the upper note, quickening: about 6 beats a second, then 9.
        phase = np.cumsum(np.interp(t, [0.0, span], [6.0, 9.0])) / SR
        upper = (np.mod(phase, 1.0) < 0.5) & (t >= 0.0) & (t < span)
        bend += step * 100.0 * upper
        moves = True
    if moves:
        bend = _smooth(bend, 0.009)
    if vibrato:
        rate = rng.uniform(5.0, 5.8)
        depth = vibrato * np.clip((t - 0.22) / 0.45, 0.0, 1.0)
        bend = bend + depth * np.sin(2 * np.pi * rate * t + rng.uniform(0, 6.28))
        moves = True
    if moves or cents is None:
        rate_curve = speed * 2.0 ** (bend / 1200.0)
        pos = pos0 + np.concatenate(([0.0], np.cumsum(rate_curve[:-1])))
    else:
        pos = pos0 + np.arange(n) * speed * 2.0 ** (bend[0] / 1200.0)
    audio = read_at(smp.data, pos)
    # A recording is not one loudness from end to end (a soft bow can take two seconds to open up), so the note
    # is levelled by the stretch of it that is played.
    gain *= inst.trim(smp, smp.level_between(max(pos0, smp.attack), min(pos[min(lead + int(dur * SR), n - 1)], smp.hold)))
    # Loudness over the note.
    env = np.ones(n)
    k = min(max(int(fade_in * SR), 2), n)
    ramp = np.linspace(0.0, 1.0, k)
    env[:k] *= np.sin(0.5 * np.pi * ramp) if mode == "legato" else ramp
    u = np.clip(t / max(dur, 1e-3), 0.0, 1.0)
    if shape == "auto":
        shape = "flat" if flat or dur < 0.35 else ("decay" if dur < 1.1 else "swell")
    if shape == "swell":
        peak = rng.uniform(0.35, 0.55)
        env *= 0.74 + 0.26 * np.sin(np.pi * np.where(u < peak, 0.5 * u / peak, 0.5 + 0.5 * (u - peak) / (1 - peak))) ** 1.2
    elif shape == "decay":
        env *= 1.0 - 0.22 * u
    elif shape == "cresc":
        env *= 0.62 + 0.38 * u
    elif shape == "dim":
        env *= 1.0 - 0.5 * u
    if accent:
        env *= 1.0 + accent * np.exp(-np.maximum(t, 0.0) / 0.09)
    r0 = lead + int(dur * SR)
    tail = np.linspace(0.0, 1.0, max(n - r0, 1))
    env[r0:] *= np.cos(0.5 * np.pi * tail) if xfade_out else np.cos(0.5 * np.pi * tail) ** 2
    return audio * (env * gain).astype(np.float32)[:, None], lead


def _room(inst, pick, change):
    """Seconds of held sound a recording has for one bow, leaving room for the change at its end."""
    smp, speed, _ = pick
    return (smp.hold - smp.attack) / SR / speed - change - 0.25


def _stretch(room, left, change):
    """How long the next bow lasts when `left` seconds of the note remain and the recording holds `room`:
    all that is left if it fits, otherwise what the recording holds, but never leaving a last stub too short
    to change the bow into."""
    if left <= room:
        return left
    part = max(room, 0.2)
    if left - part < 2.0 * change:
        part = max(left - 2.0 * change, 0.5 * left)
    return part


def held(inst, midi, dur, vel, rng, change=0.45, **kw):
    """A note of any length: if it is longer than its recording the bow changes (or the pipe's tone is taken up
    again) as often as needed, each change a slow crossfade into another stretch of held sound."""
    pick = inst.pick(midi, vel, rng)
    rel = kw.get("release")
    need = dur + (inst.xfade if kw.get("xfade_out") else (inst.release if rel is None else rel))
    if need <= _room(inst, pick, 0.0):
        return sustained(inst, midi, dur, vel, rng, use=pick, **kw)
    change = min(change, 0.3 * _room(inst, pick, 0.0))
    kw = dict(kw)
    kw.setdefault("shape", "flat")
    if kw.get("cents") is None:
        # One intonation for the whole note: two stretches a few cents apart would beat where they overlap.
        kw["cents"] = float(np.clip(rng.normal(0.0, inst.detune), -2 * inst.detune, 2 * inst.detune))
    last_kw = {k: kw.pop(k) for k in ("release", "xfade_out") if k in kw}
    part = _stretch(_room(inst, pick, change), dur, change)
    first, lead = sustained(inst, midi, part, vel, rng, release=change, use=pick, **kw)
    total = lead + int((dur + max(inst.release, inst.xfade) + 0.05) * SR)
    out = np.zeros((total, 2), np.float32)
    out[:min(len(first), total)] += first[:total]
    at = part
    pitch_now = kw.get("cents")
    while at < dur - 1e-6:
        pick = inst.pick(midi, vel, rng)
        change_now = min(change, 0.3 * _room(inst, pick, 0.0))
        part = _stretch(_room(inst, pick, change_now), dur - at, change)
        final = at + part >= dur - 1e-6
        seg, _ = sustained(inst, midi, part, vel, rng, mode="legato", shape="flat", cents=pitch_now, use=pick, xfade=change,
                           vibrato=kw.get("vibrato", 0.0), **(last_kw if final else {"release": change_now}))
        a = lead + int(at * SR)
        seg = seg[_in_step(out[a:a + int(0.2 * SR)], seg, midi):]
        room = max(total - a, 0)
        out[a:a + min(len(seg), room)] += seg[:room]
        at += part
    return out, lead


def _in_step(old, new, midi):
    """How many samples of `new` to skip so that it comes in in step with `old`, the sound it takes over from.
    Without this a steady tone (a pipe, an open string) can cancel itself for the length of the bow change."""
    span = int(1.25 * SR / hz(midi)) + 2
    w = min(len(old), len(new) - span)
    if w < span:
        return 0
    a, b = old[:w].mean(axis=1).astype(np.float64), new[:w + span].mean(axis=1).astype(np.float64)
    match = np.correlate(b, a, "valid")
    power = np.convolve(b ** 2, np.ones(w), "valid")
    return int(np.argmax(match / np.sqrt(power + 1e-12)))


def plucked(inst, midi, vel, rng, ring=None, damp_at=None, damp=0.05):
    """A plucked or struck string: the whole recording from its attack, left to ring `ring` seconds at most or
    damped at `damp_at` seconds (a finger, a key let go, the same string plucked again)."""
    smp, speed, gain = inst.pick(midi, vel, rng)
    gain *= inst.trim(smp)
    speed *= 2.0 ** (float(np.clip(rng.normal(0.0, inst.detune), -2 * inst.detune, 2 * inst.detune)) / 1200.0)
    ring = inst.ring if ring is None else ring
    n = int(min((smp.end - smp.start) / speed, ring * SR))
    cut = None
    if damp_at is not None and damp_at * SR + damp * SR < n:
        cut = int(damp_at * SR)
        n = cut + int(damp * SR)
    audio = read_at(smp.data, smp.start + np.arange(n) * speed)
    env = np.ones(n)
    k = min(int(0.0015 * SR), n)
    env[:k] = np.linspace(0.0, 1.0, k)
    if cut is not None:
        env[cut:] *= np.cos(0.5 * np.pi * np.linspace(0.0, 1.0, n - cut)) ** 2
    else:
        k = min(int(0.3 * SR), n)
        env[n - k:] *= np.cos(0.5 * np.pi * np.linspace(0.0, 1.0, k)) ** 2
    return audio * (env * gain).astype(np.float32)[:, None]


def key_up(inst, midi, vel, rng):
    """The noise of a harpsichord key let go (its jack falling back, the damper landing): its own recording."""
    if not inst.releases:
        return None
    smp, speed, gain = inst.pick(midi, vel, rng, layers=inst.releases)
    gain *= inst.trim(smp)
    n = int((smp.end - smp.start) / speed)
    audio = read_at(smp.data, smp.start + np.arange(n) * speed)
    return audio * np.float32(gain * 10 ** (inst.rel_gain / 20.0))


class Kit:
    """Struck things with no note: each stroke name has soft-to-loud layers of takes."""

    def __init__(self, name, strokes, ref=-12.0, dyn=24.0):
        self.name, self.kind, self.strokes, self.ref, self.dyn = name, "perc", strokes, ref, dyn
        self._last = None

    def hit(self, stroke, vel, rng, tune=0.0):
        layers = self.strokes[stroke]
        layer = layers[min(len(layers) - 1, int(vel * len(layers)))]
        smp = layer[int(rng.integers(len(layer)))]
        if len(layer) > 1 and smp is self._last:
            smp = layer[(layer.index(smp) + 1) % len(layer)]
        self._last = smp
        speed = 2.0 ** ((tune + rng.normal(0.0, 0.08)) / 12.0)
        n = int((smp.end - smp.start) / speed)
        audio = read_at(smp.data, smp.start + np.arange(n) * speed)
        k = min(int(0.2 * SR), n)
        audio[n - k:] *= (np.cos(0.5 * np.pi * np.linspace(0.0, 1.0, k)) ** 2).astype(np.float32)[:, None]
        peak = float(np.abs(smp.data[smp.start:smp.end]).max()) + _FLOOR
        gain = 10 ** (self.ref / 20.0) / peak * 10 ** ((min(max(vel, 0.0), 1.0) - 1.0) * self.dyn / 20.0)
        return audio * np.float32(gain)


_VSCO = "VSCO-2-CE/"
_VCSL = "VCSL/"
_N = r"([A-G]#?\d)"
_store = None
_made = {}


def store():
    global _store
    if _store is None:
        _store = Store()
    return _store


def _pitched(name):
    s = store()
    zith = _VCSL + "Chordophones/Zithers/"
    comp = _VCSL + "Chordophones/Composite Chordophones/"
    wind = _VCSL + "Aerophones/Edge-blown Aerophones/"
    strs = _VSCO + "Strings/"
    v13, v12, pf = {"1": 0, "3": 1}, {"1": 0, "2": 1}, {"p": 0, "f": 1}
    if name == "violin":  # solo violin, bowed with vibrato
        return Instrument(name, "bowed", s.scan(strs + "Solo Violin/Arco Vib", r"ArcoVib_" + _N + r"_(p|f)\.wav", 0, "bowed", pf),
                          ref=-23.0, dyn=20.0, split=0.62, release=0.16, xfade=0.065, detune=4.0, keep=0.11, reach=3,
                          tone=(("hs", 2400.0, -5.0), ("ls", 220.0, -3.0)))
    if name == "viol":  # solo double bass without vibrato: the consort's bass viol
        return Instrument(name, "bowed", s.scan(strs + "Solo Contrabass/SusNV", r"SusNV_" + _N + r"_v(\d)_rr\d", 1, "bowed", v13),
                          ref=-21.0, dyn=18.0, split=0.6, release=0.2, xfade=0.08, detune=3.0, keep=0.12, reach=4)
    if name == "bass":  # the same bass with vibrato
        return Instrument(name, "bowed", s.scan(strs + "Solo Contrabass/SusVib", r"SusVib_" + _N + r"_v(\d)_rr\d", 1, "bowed", v13),
                          ref=-21.0, dyn=18.0, split=0.6, release=0.2, xfade=0.08, detune=3.0, keep=0.12, reach=4)
    if name in ("cellos", "violas", "violins"):  # string sections, bowed
        folder, rx, lay = {"cellos": ("Cello Section/susvib", r"susvib_" + _N + r"_v(\d)_\d", v13),
                           "violas": ("Viola Section/susvib", r"susvib_" + _N + r"_v(\d)_\d", v12),
                           "violins": ("Violin Section/susVib", r"susVib_" + _N + r"_v(\d)", v12)}[name]
        return Instrument(name, "bowed", s.scan(strs + folder, rx, 1, "bowed", lay), ref=-23.0, dyn=18.0, split=0.62,
                          release=0.3, xfade=0.12, detune=1.5, keep=0.2, reach=4)
    if name in ("cellos_trem", "violas_trem", "violins_trem"):  # sections, tremolo
        folder, rx = {"cellos_trem": ("Cello Section/trem", r"trem_" + _N + r"_v(\d)_\d"),
                      "violas_trem": ("Viola Section/trem", r"trem_" + _N + r"_v(\d)_rr\d"),
                      "violins_trem": ("Violin Section/Trem", r"Trem_" + _N + r"_v(\d)")}[name]
        return Instrument(name, "bowed", s.scan(strs + folder, rx, 1, "bowed", v12), ref=-25.0, dyn=18.0, split=0.62,
                          release=0.3, xfade=0.15, detune=1.5, keep=0.2, reach=4)
    if name in ("cellos_spic", "violin_spic", "bass_spic"):  # short bounced bows
        folder, rx, lay = {"cellos_spic": ("Cello Section/spic", r"spic_" + _N + r"_v(\d)_RR\d", v12),
                           "violin_spic": ("Solo Violin/spic", r"spic_" + _N + r"_v(\d)_rr\d", v12),
                           "bass_spic": ("Solo Contrabass/Spic", r"Spic_" + _N + r"_v(\d)_rr\d", v13)}[name]
        return Instrument(name, "plucked", s.scan(strs + folder, rx, 1, "plucked", lay), ref=-20.0, dyn=16.0, split=0.6,
                          detune=3.0, ring=3.0, reach=4, neighbour=0.0)
    if name == "bass_pizz":
        return Instrument(name, "plucked", s.scan(strs + "Solo Contrabass/Pizz", r"Pizz_" + _N + r"_v(\d)_rr\d", 1, "plucked", v13),
                          ref=-20.0, dyn=16.0, detune=3.0, ring=5.0, reach=4, neighbour=0.0)
    if name in ("psaltery_bow", "bowed_harp"):  # a bowed psaltery; an octave down it is the bowed harp
        down = name == "bowed_harp"
        # These recordings ring hard between 5.6 and 9 kHz (an octave down: 2.8 to 4.5 kHz, where the ear is
        # sharpest). The bell filter takes that whistle off the note; the shelves seat the player in the room.
        return Instrument(name, "bowed", s.scan(zith + "Psaltery, Bowed and Plucked/LongBow", r"BowedPsaltery_" + _N + r"_Main_LongBow_rr\d", 1, "bowed"),
                          ref=-19.0 if down else -22.0, dyn=16.0, sound_shift=-12 if down else 0, release=0.3 if down else 0.22, xfade=0.09,
                          detune=6.0 if down else 4.0, keep=0.16 if down else 0.1, reach=5 if down else 3, neighbour=0.3,
                          tone=(("hs", 1500.0, -8.0), ("peak", 3600.0, -10.0, 0.9), ("hs", 5000.0, -5.0)) if down
                          else (("hs", 2600.0, -4.0), ("peak", 7300.0, -8.0, 1.0)))
    if name == "psaltery":  # the same psaltery, plucked
        return Instrument(name, "plucked", s.scan(zith + "Psaltery, Bowed and Plucked/Pluck", r"BowedPsaltery_" + _N + r"_Main_Pluck_rr\d", 1, "plucked"),
                          ref=-20.0, dyn=16.0, detune=2.0, ring=5.0, reach=5, neighbour=0.0)
    if name == "harp":  # folk (lever) harp
        return Instrument(name, "plucked", s.scan(comp + "Folk Harp", r"EWHarp_Normal_" + _N + r"_v(\d)_RR\d", 1, "plucked", {"2": 0, "3": 1}),
                          ref=-19.0, dyn=18.0, split=0.7, detune=1.5, ring=7.0, reach=2, neighbour=0.0)
    if name == "concert_harp":
        return Instrument(name, "plucked", s.scan(comp + "Concert Harp", r"KSHarp_" + _N + r"_(p|mp|mf|f)\d", 0, "plucked", {"p": 0, "mp": 0, "mf": 0, "f": 1}),
                          ref=-19.0, dyn=18.0, split=0.72, detune=1.5, ring=8.0, reach=3, neighbour=0.0)
    if name in ("harpsichord", "harpsichord_fr"):
        if name == "harpsichord":  # Italian, one 8-foot stop
            lay = s.scan(zith + "Harpsichord, Italian/Sustains/stop1", r"Harpsichord_stop1_" + _N + r"_\d", 1, "plucked")
            rel = s.scan(zith + "Harpsichord, Italian/Releases/stop1", r"Harpsichord_stop1-rel_" + _N + r"_\d", 1, "perc")
        else:  # French double
            lay = s.scan(zith + "Harpsichord, French/Sustains", r"Harpsi2_Normal_" + _N + r"_rr\d_Main", 1, "plucked")
            rel = s.scan(zith + "Harpsichord, French/Releases", r"Harpsi2_Rel_" + _N + r"_rr\d_Main", 1, "perc")
        return Instrument(name, "keyed", lay, releases=rel, ref=-20.0, dyn=7.0, detune=0.8, ring=9.0, reach=2, neighbour=0.0,
                          tone=(("hs", 2800.0, -5.0),))
    if name in ("recorder_alto", "recorder_tenor", "recorder_bass"):
        tag = {"recorder_alto": ("Alto", "Alt"), "recorder_tenor": ("Tenor", "Ten"), "recorder_bass": ("Bass", "Bass")}[name]
        return Instrument(name, "blown", s.scan(wind + "Baroque %s Recorder/Sustain" % tag[0], tag[1] + r"Recorder_Sus_" + _N + r"_rr\d", 1, "blown"),
                          ref=-24.0, dyn=12.0, release=0.09, xfade=0.035, detune=3.5, keep=0.2, reach=3, neighbour=0.15)
    if name in ("organ", "organ4", "organ_full"):  # a small Renaissance organ: 8-foot, 4-foot, full
        tag, octave = {"organ": ("8'", 1), "organ4": ("4'", 2), "organ_full": ("Full", 1)}[name]
        rx = r"RenOrgan_%s_Room_" % {"8'": "8foot", "4'": "4foot", "Full": "Full"}[tag] + _N + r"_rr\d"
        return Instrument(name, "organ", s.scan(wind + "Renaissance Organ/" + tag, rx, octave, "organ"),
                          ref=-25.0, dyn=8.0, release=0.16, xfade=0.3, detune=0.0, keep=0.25, reach=2, neighbour=0.0)
    raise ValueError("no instrument called %r" % name)


def _takes(folder, pattern):
    """Percussion takes of `folder` whose names match `pattern`, soft to loud by the layer in group 1."""
    import os
    import re
    s = store()
    rx = re.compile(pattern)
    layers = {}
    for f in sorted(os.listdir(os.path.join(s.root, folder))):
        m = rx.search(f)
        if m:
            layers.setdefault(m.group(1) if m.groups() else "0", []).append(s.get(folder + "/" + f, None, "perc"))
    if not layers:
        raise SystemExit("no samples match %s in %s" % (pattern, folder))
    return [layers[k] for k in sorted(layers)]


def _kit(name):
    drum = _VCSL + "Membranophones/Struck Membranophones/"
    idio = _VCSL + "Idiophones/Struck Idiophones/"
    if name == "frame_drum":  # a large and a small frame drum: open, muted and hand strokes
        return Kit(name, {
            "D": _takes(drum + "Frame Drum", r"HDrumL_Hit_v(\d)_rr\d"), "d": _takes(drum + "Frame Drum", r"HDrumL_HitMuted_v(\d)_rr\d"),
            "T": _takes(drum + "Frame Drum", r"HDrumS_Hit_v(\d)_rr\d"), "t": _takes(drum + "Frame Drum", r"HDrumS_HitMuted_v(\d)_rr\d"),
            "h": _takes(drum + "Frame Drum", r"HDrum[LS]_Hand()"),
        }, ref=-12.0, dyn=22.0)
    if name == "bass_drum":
        return Kit(name, {"B": _takes(drum + "Bass Drum 1", r"BDrumNew_hit_v(\d)_rr\d")}, ref=-10.0, dyn=24.0)
    if name == "tambourine":
        return Kit(name, {"x": _takes(idio + "Tambourine 1", r"Tamb1_Hit_v(\d)"), "s": _takes(idio + "Tambourine 1", r"Tamb1_Shake()")}, ref=-18.0, dyn=20.0)
    raise ValueError("no kit called %r" % name)


def instrument(name):
    """The instrument or kit called `name`, built once."""
    if name not in _made:
        _made[name] = _kit(name) if name in ("frame_drum", "bass_drum", "tambourine") else _pitched(name)
        store().save()
    return _made[name]
