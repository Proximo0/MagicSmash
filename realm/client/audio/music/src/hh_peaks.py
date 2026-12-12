"""hh_peaks -- THE HERMIT'S PEAKS, a field. Cold, high and wide. D minor, 112 bpm, 32 bars (69 s), loops whole.

  bars  1-8   bells ring the hearth motif's first notes over shivering string eighths and a ride
  bars  9-16  the bells toll the whole motif, the brass answers far below
  bars 17-24  a climb: strings and choir up through Bb, C and F, timpani roll
  bars 25-32  bells and brass together, the answer left open for the loop
"""
from hh_common import *  # noqa: F403

A = ["Dm", "F", "C", "Dm", "Dm", "F", "Gm", "A"]
B = MOTIF_H + ["Dm", "F"] + ANSWER_H + ["Gm", "A"]
C = ["Bb", "C", "F", "Dm", "Bb", "C", "Eb", "A"]
B2 = MOTIF_H + ["Dm", "F"] + ANSWER_OPEN_H + ["Gm", "A"]

song = Song("hh_peaks", bpm=112, bars=32, reverb_seconds=3.2, reverb_damp=0.35)
rows = lay_harmony(song, A + B + C + B2)
for bar, label in ((0, "cold"), (8, "toll"), (16, "climb"), (24, "summit")):
    song.section(bar, label)

bell_t = song.track("bell", bell(), vol=-11, pan=0.25, reverb=0.55, delay=0.25)
strings_t = song.track("strings", strings(cutoff=2600, a=0.02, r=0.2), vol=-15, pan=-0.2, reverb=0.4)
pad_t = song.track("pad", strings(cutoff=1400, a=0.6, r=1.2), vol=-15, reverb=0.45)
brass_t = song.track("brass", brass(), vol=-12, reverb=0.35)
choir_t = song.track("choir", choir("ah"), vol=-18, reverb=0.5)
low_t = song.track("low", bass_pulse(), vol=-13, reverb=0.05, hp=35)
drums = song.drums("drums", vol=-10, reverb=0.4)

for beat, beats, sym in rows:
    tones = chord_tones(sym, 4)
    for k in range(int(beats * 2)):
        strings_t.note(beat + k * 0.5, tones[k % len(tones)], 0.4, 0.45 if k % 2 else 0.6)
pad_chords(pad_t, rows, octave=3, vel=0.45)
march_bass(low_t, rows, step=1.0, jump=(2,), vel=0.6)
for bar in range(0, 6, 2):
    bell_t.seq(bar, "A5:2 D6:2 -:4 | -:8", unit=0.5, vel=0.55)
bell_t.seq(8, MOTIF, unit=0.5, vel=0.7, transpose=12)
brass_t.seq(10, "D3:8 | A2:8", unit=0.5, vel=0.7)
bell_t.seq(12, ANSWER, unit=0.5, vel=0.7, transpose=12)
brass_t.seq(14, "G2:8 | A2:8", unit=0.5, vel=0.7)
pad_chords(choir_t, [r for r in rows if 64 <= r[0]], octave=4, vel=0.45)
bell_t.seq(24, MOTIF, unit=0.5, vel=0.75, transpose=12)
brass_t.seq(24, MOTIF, unit=0.5, vel=0.75, transpose=-12)
bell_t.seq(28, ANSWER_OPEN, unit=0.5, vel=0.75, transpose=12)
brass_t.seq(28, ANSWER_OPEN, unit=0.5, vel=0.75, transpose=-12)
drums.pat(0, {"ride": "x...x...x...x...", "kick": "x.........x....."}, bars=16)
drums.pat(16, {"ride": "x.x.x.x.x.x.x.x.", "kick": "x.....x...x.....", "timp": "............x.x."}, bars=8)
drums.pat(24, {"ride": "x.x.x.x.x.x.x.x.", "kick": "x.....x...x.....", "snare": "....x.......x..."}, bars=8)
for bar in (0, 8, 16, 24):
    drums.hit(bar * 4, "crash", 0.45)
drums.fill(23, "timp timp timp_hi timp_hi timp timp timp_lo timp_lo", at=2.0)
song.loop(0)

if __name__ == "__main__":
    render_main(song)
