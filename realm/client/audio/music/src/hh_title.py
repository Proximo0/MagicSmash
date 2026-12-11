"""hh_title -- COLD HEARTH, the title screen. D minor, 60 bpm, 16 bars (64 s), loops whole.

  bars  1-4   a bell tolls the hearth motif at quarter speed over an organ pedal and a low choir
  bars  5-8   the answer, the choir opens
  bars  9-12  the motif again an octave down on strings, the bell echoes above, a gong on bar 9
  bars 13-16  the answer left open on the dominant: the loop falls back into bar 1
"""
from hh_common import *  # noqa: F403

song = Song("hh_title", bpm=60, bars=16, reverb_seconds=3.6, reverb_damp=0.45)
rows = lay_harmony(song, MOTIF_H + ANSWER_H + MOTIF_H + ANSWER_OPEN_H, stretch=2)
song.section(0, "toll")
song.section(4, "answer")
song.section(8, "strings")
song.section(12, "open")

bell_t = song.track("bell", bell(), vol=-9, pan=0.15, reverb=0.5, delay=0.2)
organ_t = song.track("organ", organ(), vol=-17, reverb=0.3, lp=900)
choir_t = song.track("choir", choir("oo"), vol=-15, reverb=0.5, width=1.0)
strings_t = song.track("strings", strings(cutoff=1900, a=0.5), vol=-10, pan=-0.1, reverb=0.45)
low_t = song.track("low", strings(cutoff=700, a=0.8, r=1.2), vol=-11, reverb=0.3)
drums = song.drums("drums", vol=-9, reverb=0.35)

bell_t.seq(0, MOTIF, unit=1.0, vel=0.75)
bell_t.seq(4, ANSWER, unit=1.0, vel=0.75)
bell_t.seq(8, MOTIF, unit=1.0, vel=0.4, transpose=12)
bell_t.seq(12, ANSWER_OPEN, unit=1.0, vel=0.5, transpose=12)
strings_t.seq(8, MOTIF, unit=1.0, vel=0.8, transpose=-12)
strings_t.seq(12, ANSWER_OPEN, unit=1.0, vel=0.85, transpose=-12)
pad_chords(choir_t, rows, octave=3, vel=0.5)
held_bass(low_t, rows, octave=2, vel=0.6)
for bar in range(16):
    organ_t.note(bar * 4, "D2", 4, 0.6)
    organ_t.note(bar * 4, "A2", 4, 0.4 if bar < 8 else 0.55)
for bar in (0, 4, 8, 12):
    drums.hit(bar * 4, "timp_lo", 0.7)
    drums.hit(bar * 4 + 14, "timp_lo", 0.35)
    drums.hit(bar * 4 + 15, "timp_lo", 0.5)
drums.hit(32, "gong", 0.6)
drums.hit(62, "reverse_cymbal", 0.35)
song.loop(0)

if __name__ == "__main__":
    render_main(song)
