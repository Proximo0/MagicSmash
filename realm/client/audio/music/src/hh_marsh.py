"""hh_marsh -- THE MOON MARSH, a field. Slow, wet and haunted. D minor, 84 bpm, 24 bars (69 s), loops whole.

  bars  1-8   a choir breathes Dm and Eb over a deep FM bass; plucks drip through the delay
  bars  9-16  a glassy FM lead sings the hearth motif at half speed
  bars 17-24  the answer, the choir opens, the timpani wade in; it stops on the dominant for the loop
"""
from hh_common import *  # noqa: F403

A = ["Dm", "Eb", "Dm", "Eb", "Bb", "Gm", "Eb", "A"]
B = ["Dm", "Eb", "Cm", "A", "Dm", "Bb", "Eb", "A"]
C = ["Dm", "Bb", "Gm:2 A:2", "Dm", "Bb", "Gm", "Eb:2 Cm:2", "A"]

song = Song("hh_marsh", bpm=84, bars=24, reverb_seconds=3.4, reverb_damp=0.4, delay_beats=0.75, delay_feedback=0.45)
rows = lay_harmony(song, A + B + C)
for bar, label in ((0, "breath"), (8, "motif"), (16, "answer")):
    song.section(bar, label)

choir_t = song.track("choir", choir("oo"), vol=-13, reverb=0.55, width=1.0)
bass_t = song.track("bass", bass_fm(), vol=-11, reverb=0.1, hp=30)
pluck_t = song.track("pluck", pluck_synth(), vol=-16, pan=0.3, reverb=0.45, delay=0.45)
lead_t = song.track("lead", lead_fm(), vol=-13, pan=-0.15, reverb=0.5, delay=0.3)
drums = song.drums("drums", vol=-10, reverb=0.45)

pad_chords(choir_t, rows, octave=3, vel=0.55)
held_bass(bass_t, rows, octave=1, vel=0.7)
for beat, beats, sym in rows:
    tones = chord_tones(sym, 4) + chord_tones(sym, 5)
    for k, off in enumerate((0.0, 1.5, 2.75)):
        if off < beats:
            pluck_t.note(beat + off, tones[(k * 2 + int(beat)) % len(tones)], 0.4, 0.5)
lead_t.seq(8, MOTIF, unit=1.0, vel=0.75)
lead_t.seq(12, "D5:6 F5:2 | F5:8", unit=0.5, vel=0.65)
lead_t.seq(14, "G5:8 | E5:8", unit=0.5, vel=0.6)
lead_t.seq(16, ANSWER, unit=1.0, vel=0.75)
lead_t.seq(20, "Bb4:8 | D5:8 | Eb5:4 C5:4 | C#5:8", unit=0.5, vel=0.65)
drums.pat(0, {"tom_lo": "x..............."}, bars=8)
drums.pat(8, {"tom_lo": "x.......x.......", "shaker": "....x.......x..."}, bars=8)
drums.pat(16, {"timp_lo": "x.......x...x...", "shaker": "..x...x...x...x."}, bars=8)
drums.hit(0, "gong", 0.35)
drums.hit(23 * 4, "reverse_cymbal", 0.3)
song.loop(0)

if __name__ == "__main__":
    render_main(song)
