"""Shared pieces of the Horde & Hearth soundtrack (chipforge songs hh_*.py in this folder).

THE HEARTH MOTIF, the one theme every track uses. D minor with the Phrygian Eb and the harmonic C#:
a rising 4th (the call to the hearth), the Eb that leans on it, and a fall back to the dominant.
Written once here in eighth notes (unit=0.5), two bars each; the songs change its speed with `unit`.
  title  the motif tolled by a bell at quarter speed          town   a flute plays it over a plucked harp
  field  brass carries it over the marching bass              boss   the 4th bent to a tritone (BOSS_MOTIF),
  death  it falls instead of rising, then the hearth answers         then the true motif breaks through
Everything is synthesised by chipforge from these scripts: no samples.
"""
from chipforge import *  # noqa: F403

MOTIF = "A4:2 D5:2 Eb5:3 D5:1 | C5:2 Bb4:2 A4:4"
ANSWER = "A4:2 D5:2 F5:3 Eb5:1 | D5:2 C#5:2 D5:4"
# The answer that stops on the dominant, for the bar before a loop point.
ANSWER_OPEN = "A4:2 D5:2 F5:3 Eb5:1 | D5:2 Bb4:2 C#5:4"
BOSS_MOTIF = "D5:2 Ab5:2 F5:3 Ab5:1 | G5:2 Eb5:2 D5:4"
# Harmony under each of them, one string per bar ("Sym:beats", a bare symbol is the whole bar).
MOTIF_H = ["Dm:2 Eb:2", "Cm:2 A:2"]
ANSWER_H = ["Dm:2 Bb:2", "Gm:1 A:1 Dm:2"]
ANSWER_OPEN_H = ["Dm:2 Bb:2", "Gm:2 A:2"]
BOSS_H = ["Dm:2 Ddim:2", "Cm:2 D5:2"]


def lay_harmony(song, plan, first_bar=0, stretch=1):
    """Declares the harmony map from `plan` (one string per bar) and returns it as rows
    (beat, beats, symbol). `stretch` multiplies every length (2: each bar of the plan lasts two)."""
    rows = []
    for i, text in enumerate(plan):
        at = 0
        for tok in text.split():
            sym, _, n = tok.partition(":")
            beats = int(n) if n else 4
            rows.append(((first_bar + i * stretch) * 4 + at * stretch, beats * stretch, sym))
            at += beats
        assert at == 4, (i, text)
    for beat, beats, sym in rows:
        bar, off = divmod(beat, 4)
        song.chords(bar + off / 4.0, sym, per=beats / 4.0)
    return rows


def root(sym, octave=2):
    """The chord's root (or slash bass) as a MIDI number in `octave`."""
    pc, _, bass = parse_chord(sym)
    return 12 * (octave + 1) + (pc if bass is None else bass)


def pad_chords(track, rows, octave=3, vel=0.5):
    for beat, beats, sym in rows:
        for m in chord_tones(sym, octave):
            track.note(beat, m, beats, vel)


def held_bass(track, rows, octave=2, vel=0.7):
    for beat, beats, sym in rows:
        track.note(beat, root(sym, octave), beats, vel)


def march_bass(track, rows, step=0.5, octave=2, vel=0.8, jump=(2, 5, 7), tritone=()):
    """A driving bass: the root every `step` beats, an octave up on the steps in `jump`,
    the tritone on the steps in `tritone` (counted inside each bar)."""
    for beat, beats, sym in rows:
        r = root(sym, octave)
        for k in range(int(round(beats / step))):
            b = beat + k * step
            in_bar = int(round((b % 4) / step))
            m = r + 6 if in_bar in tritone else (r + 12 if in_bar in jump else r)
            track.note(b, m, step * 0.85, vel * (1.0 if in_bar % 4 == 0 else 0.85))


def render_main(song):
    import sys
    song.render(out_dir=sys.argv[1] if len(sys.argv) > 1 else "out")
