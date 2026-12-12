"""hh_tower -- THE TOWER, a field. A ruined cathedral at war. D minor, 118 bpm, 32 bars (65 s), loops whole.

  bars  1-8   the organ hammers the march bass's chords, snare and timpani like a procession
  bars  9-16  the organ plays the hearth motif in octaves, the choir under it
  bars 17-24  the organ says the motif twice, high then low, while the strings hold a descant over it
  bars 25-32  everything on the motif, the answer left open for the loop
"""
from hh_common import *  # noqa: F403

A = ["Dm", "Gm", "A", "Dm", "Bb", "Gm", "Eb", "A"]
B = MOTIF_H + ["Dm", "Gm"] + ANSWER_H + ["Eb", "A"]
C = MOTIF_H + MOTIF_H + ANSWER_H + ["Eb", "A"]
B2 = MOTIF_H + ["Dm", "Gm"] + ANSWER_OPEN_H + ["Eb", "A"]

song = Song("hh_tower", bpm=118, bars=32, reverb_seconds=3.8, reverb_damp=0.5)
rows = lay_harmony(song, A + B + C + B2)
for bar, label in ((0, "procession"), (8, "motif"), (16, "descant"), (24, "all")):
    song.section(bar, label)

organ_t = song.track("organ", organ(), vol=-11, reverb=0.45)
chord_t = song.track("chords", organ(), vol=-17, reverb=0.4, lp=1600)
choir_t = song.track("choir", choir("ah"), vol=-15, reverb=0.5, width=1.0)
strings_t = song.track("strings", strings(cutoff=2400), vol=-12, pan=0.2, reverb=0.4)
bass_t = song.track("bass", bass_saw(), vol=-13, reverb=0.05, hp=35, duck=0.15)
drums = song.drums("drums", vol=-9, reverb=0.4)

march_bass(bass_t, rows, step=0.5, jump=(4,), vel=0.7)
for beat, beats, sym in rows:
    for k in range(int(beats)):
        for m in chord_tones(sym, 4):
            chord_t.note(beat + k, m, 0.6, 0.55 if k % 2 else 0.7)
organ_t.seq(8, MOTIF, unit=0.5, vel=0.8)
organ_t.seq(8, MOTIF, unit=0.5, vel=0.55, transpose=-12)
organ_t.seq(12, ANSWER, unit=0.5, vel=0.8)
organ_t.seq(12, ANSWER, unit=0.5, vel=0.55, transpose=-12)
pad_chords(choir_t, [r for r in rows if r[0] >= 32 and r[2] in ("Dm", "Gm", "Bb", "A")], octave=3, vel=0.5)
organ_t.seq(16, MOTIF, unit=0.5, vel=0.8)
organ_t.seq(18, MOTIF, unit=0.5, vel=0.7, transpose=-12)
organ_t.seq(20, ANSWER, unit=0.5, vel=0.8)
strings_t.seq(16, "F5:4 G5:4 | G5:4 E5:4 | A5:4 Bb5:4 | G5:4 A5:4 | F5:8 | D5:2 C#5:2 D5:4 | G5:8 | E5:8", unit=0.5, vel=0.7)
organ_t.seq(24, MOTIF, unit=0.5, vel=0.85)
strings_t.seq(24, MOTIF, unit=0.5, vel=0.8, transpose=12)
organ_t.seq(28, ANSWER_OPEN, unit=0.5, vel=0.85)
strings_t.seq(28, ANSWER_OPEN, unit=0.5, vel=0.8, transpose=12)
drums.pat(0, {"snare_tight": "x..x..x.x..x..x.", "timp_lo": "x.......x......."}, bars=8)
drums.pat(8, {"kick": "x.......x.......", "snare": "....x.......x...", "snare_tight": "..x..x.....x..x."}, bars=24)
for bar in (0, 8, 16, 24):
    drums.hit(bar * 4, "crash", 0.5)
    drums.hit(bar * 4, "gong", 0.3)
for bar in (7, 15, 23, 31):
    drums.fill(bar, "snare snare snare snare tom_mid tom_mid tom_lo tom_lo", at=2.0)
song.loop(0)

if __name__ == "__main__":
    render_main(song)
