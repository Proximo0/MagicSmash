"""hh_boss -- SURGE, a boss or a tide. D minor bent to the tritone, 152 bpm, 32 bars (51 s), loops whole.

  bars  1-8   the riff: sixteenth-note saw bass that keeps striking Ab, hard kick, organ fifths
  bars  9-16  the boss's motif on a saw lead: the hearth's rising 4th bent to a tritone
  bars 17-24  the true hearth motif breaks through on brass, with the choir
  bars 25-32  choir and riff climb Gm - A - Bb - A into the loop
"""
from hh_common import *  # noqa: F403

A = ["Dm", "Dm", "Ddim", "Dm", "Dm", "Dm", "Eb", "A"]
B = BOSS_H + ["Bb", "A"] + BOSS_H + ["Eb", "A"]
C = MOTIF_H + ["Dm", "A"] + ANSWER_H + ["Eb", "A"]
D = ["Gm", "Gm", "A", "A", "Bb", "Bb", "A", "A"]

song = Song("hh_boss", bpm=152, bars=32, reverb_seconds=1.6)
rows = lay_harmony(song, A + B + C + D)
for bar, label in ((0, "riff"), (8, "boss motif"), (16, "hearth motif"), (24, "climb")):
    song.section(bar, label)

lead_t = song.track("lead", lead_saw(), vol=-9, pan=-0.1, reverb=0.2, delay=0.12)
brass_t = song.track("brass", brass(), vol=-8, pan=0.15, reverb=0.25)
bass_t = song.track("bass", bass_saw(sub=0.15), vol=-9, reverb=0.02, duck=0.25, hp=40)
organ_t = song.track("organ", organ(), vol=-15, reverb=0.3)
choir_t = song.track("choir", choir("ah"), vol=-15, reverb=0.4)
drums = song.drums("drums", vol=-6)

march_bass(bass_t, rows, step=0.25, jump=(4, 12), tritone=(7, 15), vel=0.85)
for beat, beats, sym in rows:
    r = root(sym, 3)
    organ_t.note(beat, r, beats, 0.6)
    organ_t.note(beat, r + (6 if sym.endswith("dim") else 7), beats, 0.5)
pad_chords(choir_t, [r for r in rows if r[0] >= 64], octave=3, vel=0.55)
lead_t.seq(8, BOSS_MOTIF, unit=0.5, vel=0.85)
lead_t.seq(10, "F5:2 D5:2 Bb4:4 | A4:2 C#5:2 E5:4", unit=0.5, vel=0.8)
lead_t.seq(12, BOSS_MOTIF, unit=0.5, vel=0.9, transpose=12)
lead_t.seq(14, "G5:2 Eb5:2 Bb5:4 | A5:6 -:2", unit=0.5, vel=0.85)
brass_t.seq(16, MOTIF, unit=0.5, vel=0.9)
brass_t.seq(18, "D5:3 F5:1 A5:4 | A5:2 G5:2 E5:4", unit=0.5, vel=0.85)
brass_t.seq(20, ANSWER, unit=0.5, vel=0.9)
brass_t.seq(22, "Eb5:3 G5:1 Bb5:4 | A5:6 -:2", unit=0.5, vel=0.85)
lead_t.seq(24, "D5:4 G5:4 | Bb5:6 G5:2 | A5:4 C#6:4 | E6:6 -:2 | D6:4 Bb5:4 | F5:6 D5:2 | C#5:4 E5:4 | A5:8",
           unit=0.5, vel=0.85)
drums.pat(0, {"kick_hard": "x...x...x...x.x.", "snare_tight": "....X.......X...", "hat": "x.xxx.xxx.xxx.xx"}, bars=32)
drums.pat(24, {"tom_lo": "x..x..x.x..x..x."}, bars=8)
for bar in (0, 8, 16, 24):
    drums.hit(bar * 4, "crash", 0.7)
    drums.hit(bar * 4, "timp_lo", 0.9)
drums.hit(0, "gong", 0.5)
for bar in (7, 15, 23):
    drums.fill(bar, "snare_tight snare_tight tom_hi tom_hi tom_mid tom_mid tom_lo tom_lo", at=2.0)
drums.hit(31 * 4, "riser", 0.5)
drums.fill(31, "snare_tight snare_tight snare_tight snare_tight tom_mid tom_mid tom_lo tom_lo", at=2.0)
song.loop(0)

if __name__ == "__main__":
    render_main(song)
