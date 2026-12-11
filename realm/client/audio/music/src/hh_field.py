"""hh_field -- THE HORDE ROAD, out in a field. Driving and tense. D minor, 126 bpm, 32 bars (61 s), loops whole.

  bars  1-8   the march: eighth-note bass, toms and a chip arpeggio, no theme yet
  bars  9-16  brass carries the hearth motif and its answer
  bars 17-24  strings climb over Gm / Eb while the brass rests
  bars 25-32  the motif an octave up with the choir, the answer left open for the loop
"""
from hh_common import *  # noqa: F403

A = ["Dm", "Dm", "Bb", "A", "Dm", "Dm", "Eb", "A"]
B = MOTIF_H + ["Dm", "A"] + ANSWER_H + ["Eb", "A"]
C = ["Gm", "Dm", "Eb", "A", "Gm", "Dm", "Bb", "A"]
B2 = MOTIF_H + ["Dm", "A"] + ANSWER_OPEN_H + ["Eb", "A"]

song = Song("hh_field", bpm=126, bars=32, reverb_seconds=1.8)
rows = lay_harmony(song, A + B + C + B2)
for bar, label in ((0, "march"), (8, "motif"), (16, "climb"), (24, "motif high")):
    song.section(bar, label)

brass_t = song.track("brass", brass(), vol=-8, pan=0.1, reverb=0.25, delay=0.1)
bass_t = song.track("bass", bass_pulse(), vol=-9, reverb=0.03, duck=0.2, hp=35)
strings_t = song.track("strings", strings(cutoff=2200), vol=-12, reverb=0.35, duck=0.15)
choir_t = song.track("choir", choir("ah"), vol=-17, reverb=0.4)
arp_t = song.track("arp", arp_pulse(), vol=-13, pan=-0.35, reverb=0.25, delay=0.2)
drums = song.drums("drums", vol=-7)

march_bass(bass_t, rows, step=0.5, jump=(3, 6), vel=0.8)
pad_chords(strings_t, rows, octave=3, vel=0.5)
pad_chords(choir_t, [r for r in rows if r[0] >= 96], octave=3, vel=0.5)
for beat, beats, sym in rows:
    tones = chord_tones(sym, 4)
    for k in range(int(beats * 4)):
        if (beat < 32 or 64 <= beat < 96) and k % 2 == 0 or k % 4 == 2:
            arp_t.note(beat + k * 0.25, tones[(k // 2) % len(tones)], 0.2, 0.5)
brass_t.seq(8, MOTIF, unit=0.5, vel=0.85)
brass_t.seq(10, "D5:3 F5:1 A5:4 | A5:2 G5:2 E5:4", unit=0.5, vel=0.8)
brass_t.seq(12, ANSWER, unit=0.5, vel=0.85)
brass_t.seq(14, "Eb5:3 G5:1 Bb5:4 | A5:6 -:2", unit=0.5, vel=0.8)
strings_t.seq(16, "G4:4 Bb4:2 D5:2 | F5:6 D5:2 | Eb5:4 G5:4 | E5:6 -:2 | "
                  "G5:4 Bb5:2 A5:2 | A5:4 F5:4 | F5:2 D5:2 Bb4:4 | C#5:6 E5:2", unit=0.5, vel=0.9)
brass_t.seq(24, MOTIF, unit=0.5, vel=0.9, transpose=12)
brass_t.seq(26, "D5:3 F5:1 A5:4 | A5:2 G5:2 E5:4", unit=0.5, vel=0.85)
brass_t.seq(28, ANSWER_OPEN, unit=0.5, vel=0.9, transpose=12)
brass_t.seq(30, "Eb5:3 G5:1 Bb5:4 | A5:4 C#6:4", unit=0.5, vel=0.85)
drums.pat(0, {"kick": "x.....x.x.......", "tom_lo": "....x.......x.x.", "hat": "x.x.x.x.x.x.x.x."}, bars=8)
drums.pat(8, {"kick": "x.....x.x.....x.", "snare": "....X.......X...", "hat": "x.xxx.xxx.xxx.xx",
              "tom_lo": "..........x....."}, bars=24)
for bar in (0, 8, 16, 24):
    drums.hit(bar * 4, "crash", 0.6)
    drums.hit(bar * 4, "timp_lo", 0.8)
for bar in (7, 15, 23, 31):
    drums.fill(bar, "snare snare tom_hi tom_hi tom_mid tom_mid tom_lo tom_lo", at=2.0)
song.loop(0)

if __name__ == "__main__":
    render_main(song)
