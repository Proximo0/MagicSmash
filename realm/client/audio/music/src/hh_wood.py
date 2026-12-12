"""hh_wood -- THE HANGED WOOD, a field. Hushed and uneasy. D minor (Dorian B), 104 bpm, 32 bars (74 s), loops whole.

  bars  1-8   a harp walks broken chords under rustling shakers; low strings hold the root
  bars  9-16  a flute takes the hearth motif, the harp keeps walking
  bars 17-24  the wood closes in: toms, the strings rise through Gm and C, the flute rests
  bars 25-32  flute and choir carry the motif together, the answer left open for the loop
"""
from hh_common import *  # noqa: F403

A = ["Dm", "C", "Dm", "Bb", "Dm", "C", "Gm", "A"]
B = MOTIF_H + ["Dm", "C"] + ANSWER_H + ["Gm", "A"]
C = ["Gm", "C", "Dm", "Bb", "Gm", "C", "Eb", "A"]
B2 = MOTIF_H + ["Dm", "C"] + ANSWER_OPEN_H + ["Gm", "A"]

song = Song("hh_wood", bpm=104, bars=32, reverb_seconds=2.6, reverb_damp=0.55)
rows = lay_harmony(song, A + B + C + B2)
for bar, label in ((0, "walk"), (8, "motif"), (16, "closing in"), (24, "motif and choir")):
    song.section(bar, label)

harp_t = song.track("harp", harp(), vol=-10, pan=-0.2, reverb=0.4, delay=0.15)
flute_t = song.track("flute", flute(), vol=-10, pan=0.2, reverb=0.4, delay=0.12)
low_t = song.track("low", strings(cutoff=800, a=0.6, r=1.0), vol=-12, reverb=0.3)
strings_t = song.track("strings", strings(cutoff=2000, a=0.3), vol=-14, reverb=0.4)
choir_t = song.track("choir", choir("oo"), vol=-18, reverb=0.5)
drums = song.drums("drums", vol=-11, reverb=0.3)

held_bass(low_t, rows, octave=2, vel=0.6)
for beat, beats, sym in rows:
    tones = chord_tones(sym, 3) + chord_tones(sym, 4)
    order = [0, 2, 4, 3, 1, 4, 2, 5]
    for k in range(int(beats * 2)):
        harp_t.note(beat + k * 0.5, tones[order[k % len(order)] % len(tones)], 0.9, 0.55 if k % 2 else 0.7)
flute_t.seq(8, MOTIF, unit=0.5, vel=0.8)
flute_t.seq(10, "D5:3 E5:1 F5:4 | E5:2 D5:2 C5:4", unit=0.5, vel=0.7)
flute_t.seq(12, ANSWER, unit=0.5, vel=0.8)
flute_t.seq(14, "Bb4:3 C5:1 D5:4 | C#5:6 -:2", unit=0.5, vel=0.7)
strings_t.seq(16, "G4:8 | G4:4 E5:4 | F5:8 | F5:4 D5:4 | Bb4:4 D5:4 | E5:8 | Eb5:4 G5:4 | E5:8", unit=0.5, vel=0.7)
flute_t.seq(24, MOTIF, unit=0.5, vel=0.85, transpose=12)
flute_t.seq(26, "D5:3 E5:1 F5:4 | E5:2 D5:2 C5:4", unit=0.5, vel=0.75, transpose=12)
flute_t.seq(28, ANSWER_OPEN, unit=0.5, vel=0.85, transpose=12)
flute_t.seq(30, "Bb4:3 C5:1 D5:4 | C#5:4 E5:4", unit=0.5, vel=0.75, transpose=12)
pad_chords(choir_t, [r for r in rows if r[0] >= 96], octave=3, vel=0.5)
drums.pat(0, {"shaker": "x.x.x.x.x.x.x.x.", "tom_lo": "x...........x..."}, bars=16)
drums.pat(16, {"shaker": "x.xxx.x.x.xxx.x.", "tom_lo": "x.....x.x...x...", "tom_mid": "......x.......x."}, bars=8)
drums.pat(24, {"shaker": "x.x.x.x.x.x.x.x.", "tom_lo": "x.......x...x...", "kick": "x.......x......."}, bars=8)
for bar in (0, 16):
    drums.hit(bar * 4, "timp_lo", 0.6)
drums.hit(24 * 4, "gong", 0.4)
song.loop(0)

if __name__ == "__main__":
    render_main(song)
