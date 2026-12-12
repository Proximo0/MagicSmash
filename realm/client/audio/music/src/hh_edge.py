"""hh_edge -- THE WORLD'S EDGE, a field. Ash and embers at the end of the map. D minor with the tritone, 144 bpm,
32 bars (53 s), loops whole.

  bars  1-8   a saw bass hammers D with the tritone, hard kicks, a pulse arpeggio like sparks
  bars  9-16  brass bends the motif (BOSS_MOTIF), the bass alone under it
  bars 17-24  the floor drops: half-time toms and timpani, strings scream over Eb and Ab
  bars 25-32  the true hearth motif breaks through high, the answer left open for the loop
"""
from hh_common import *  # noqa: F403

A = ["Dm", "Dm", "Eb", "Dm", "Dm", "Dm", "Bb", "A"]
B = BOSS_H + ["Dm", "Eb"] + BOSS_H + ["Bb", "A"]
C = ["Eb", "Ab", "Dm", "Eb", "Eb", "Ab", "Bb", "A"]
B2 = MOTIF_H + ["Dm", "A"] + ANSWER_OPEN_H + ["Bb", "A"]

song = Song("hh_edge", bpm=144, bars=32, reverb_seconds=1.6, reverb_damp=0.6)
rows = lay_harmony(song, A + B + C + B2)
for bar, label in ((0, "hammer"), (8, "bent motif"), (16, "drop"), (24, "breakthrough")):
    song.section(bar, label)

bass_t = song.track("bass", bass_saw(), vol=-10, reverb=0.03, duck=0.25, hp=35)
arp_t = song.track("arp", arp_pulse(), vol=-15, pan=0.35, reverb=0.2, delay=0.2)
brass_t = song.track("brass", brass(), vol=-9, pan=-0.1, reverb=0.25)
choir_t = song.track("choir", choir("ah"), vol=-17, reverb=0.4)
strings_t = song.track("strings", strings(cutoff=3000), vol=-12, reverb=0.35)
drums = song.drums("drums", vol=-7)

march_bass(bass_t, [r for r in rows if not 64 <= r[0] < 96], step=0.5, jump=(3,), tritone=(6,), vel=0.85)
march_bass(bass_t, [r for r in rows if 64 <= r[0] < 96], step=2.0, jump=(), vel=0.9)
for beat, beats, sym in rows:
    tones = chord_tones(sym, 5)
    for k in range(int(beats * 4)):
        if k % 3 != 2:
            arp_t.note(beat + k * 0.25, tones[k % len(tones)], 0.15, 0.45)
brass_t.seq(8, BOSS_MOTIF, unit=0.5, vel=0.85, transpose=-12)
brass_t.seq(10, "D4:6 Eb4:2 | D4:8", unit=0.5, vel=0.8)
brass_t.seq(12, BOSS_MOTIF, unit=0.5, vel=0.85, transpose=-12)
brass_t.seq(14, "Bb3:6 C4:2 | C#4:8", unit=0.5, vel=0.8)
pad_chords(choir_t, [r for r in rows if 64 <= r[0] < 96], octave=3, vel=0.5)
strings_t.seq(16, "G5:8 | Ab5:8 | A5:6 F5:2 | G5:8 | Bb5:8 | C6:8 | D6:4 Bb5:4 | C#6:8", unit=0.5, vel=0.8)
brass_t.seq(24, MOTIF, unit=0.5, vel=0.95)
brass_t.seq(26, "D5:3 F5:1 A5:4 | A5:2 G5:2 E5:4", unit=0.5, vel=0.9)
brass_t.seq(28, ANSWER_OPEN, unit=0.5, vel=0.95)
brass_t.seq(30, "Bb4:3 D5:1 F5:4 | E5:4 C#5:4", unit=0.5, vel=0.9)
pad_chords(choir_t, [r for r in rows if r[0] >= 96], octave=4, vel=0.55)
drums.pat(0, {"kick_hard": "x.....x.x.....x.", "snare": "....X.......X...", "hat": "xxxxxxxxxxxxxxxx"}, bars=16)
drums.pat(16, {"kick_hard": "x...............", "tom_lo": "........x.......", "timp_lo": "x.......x.......", "ohat": "....x.......x..."}, bars=8)
drums.pat(24, {"kick_hard": "x.....x.x.x...x.", "snare": "....X.......X...", "hat": "x.xxx.xxx.xxx.xx"}, bars=8)
for bar in (0, 8, 16, 24):
    drums.hit(bar * 4, "crash", 0.7)
drums.hit(23 * 4, "riser", 0.5)
for bar in (7, 15, 31):
    drums.fill(bar, "snare snare tom_hi tom_hi tom_mid tom_mid tom_lo tom_lo", at=2.0)
song.loop(0)

if __name__ == "__main__":
    render_main(song)
