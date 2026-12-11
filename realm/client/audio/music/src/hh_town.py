"""hh_town -- EMBERS, the town. Warm but uneasy. D minor, 72 bpm, 16 bars (53 s), loops whole.

  bars  1-4   a plucked harp walks the chords alone over soft strings (Dm Bb Gm A)
  bars  5-8   a flute plays the hearth motif, then leaves the harp two bars of air
  bars  9-12  the answer, warmer, the strings rise
  bars 13-16  a closing phrase that passes through the cold Eb and stops on the dominant
A slow heartbeat on the low timpani is the only drum.
"""
from hh_common import *  # noqa: F403

song = Song("hh_town", bpm=72, bars=16, reverb_seconds=2.8, reverb_damp=0.5)
rows = lay_harmony(song, ["Dm", "Bb", "Gm", "A"] + MOTIF_H + ["Dm", "A"] + ANSWER_H + ["Bb", "A"]
                   + ["Gm", "Dm", "Eb", "A"])
song.section(0, "harp")
song.section(4, "motif")
song.section(8, "answer")
song.section(12, "close")

harp_t = song.track("harp", harp(), vol=-6, pan=-0.2, reverb=0.3, delay=0.12)
flute_t = song.track("flute", flute(), vol=-8, pan=0.2, reverb=0.4, delay=0.15)
strings_t = song.track("strings", strings(cutoff=1700, a=0.6), vol=-13, reverb=0.4)
bass_t = song.track("bass", bass_nes(), vol=-13, reverb=0.1)
bell_t = song.track("bell", bell(), vol=-17, pan=0.35, reverb=0.5)
drums = song.drums("drums", vol=-12, reverb=0.3)

for beat, beats, sym in rows:
    tones = chord_tones(sym, 3)
    steps = int(beats * 2)
    walk = [0, 1, 2, 3, 2, 1, 2, 1][:steps] if steps >= 4 else [0, 1, 2, 1][:steps]
    for k, idx in enumerate(walk):
        m = tones[idx % len(tones)] + 12 * (idx // len(tones))
        harp_t.note(beat + k * 0.5, m, 1.5, 0.75 if k == 0 else 0.55)
pad_chords(strings_t, rows, octave=3, vel=0.45)
held_bass(bass_t, rows, octave=2, vel=0.55)
flute_t.seq(4, MOTIF, unit=0.5, vel=0.75)
flute_t.seq(8, ANSWER, unit=0.5, vel=0.8)
flute_t.seq(10, "F5:4 D5:2 F5:2 | E5:6 -:2", unit=0.5, vel=0.65)
flute_t.seq(12, "Bb4:2 D5:2 G5:4 | F5:3 E5:1 D5:4 | Eb5:4 G5:2 Bb5:2 | A5:6 -:2", unit=0.5, vel=0.75)
bell_t.seq(6, "A5:8 | E5:8", unit=0.5, vel=0.5)
bell_t.seq(14, "Eb6:8 | C#6:8", unit=0.5, vel=0.45)
for bar in range(0, 16, 2):
    drums.hit(bar * 4, "timp_lo", 0.5)
    drums.hit(bar * 4 + 0.75, "timp_lo", 0.3)
song.loop(0)

if __name__ == "__main__":
    render_main(song)
