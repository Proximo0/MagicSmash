"""hh_death -- THE HEARTH TAKES YOU BACK, the sting when the hero falls. D minor, 80 bpm, 2 bars and a
ring-out (about 9 s), plays once.

  bar 1   a gong and the motif turned over: it falls a 4th, then to the tritone, on a bell over a cold choir
  bar 2   the harp climbs a D major chord: the hearth answers, she will wake there
"""
from hh_common import *  # noqa: F403

song = Song("hh_death", bpm=80, bars=2, reverb_seconds=3.4, reverb_damp=0.45)
lay_harmony(song, ["Dm:2 Ddim:2", "Gm:2 D:2"])
bell_t = song.track("bell", bell(), vol=-8, pan=0.1, reverb=0.5, delay=0.2)
choir_t = song.track("choir", choir("oo"), vol=-14, reverb=0.5)
harp_t = song.track("harp", harp(), vol=-7, pan=-0.15, reverb=0.4, delay=0.15)
low_t = song.track("low", strings(cutoff=700, a=0.3, r=1.5), vol=-10, reverb=0.3)
drums = song.drums("drums", vol=-7, reverb=0.4)

bell_t.seq(0, "D5:2 A4:2 Ab4:3 F4:1 | G4:2 Bb4:2 A4:4", unit=0.5, vel=0.8)
for beat, beats, sym in ((0, 2, "Dm"), (2, 2, "Ddim"), (4, 2, "Gm"), (6, 4, "D")):
    for m in chord_tones(sym, 3):
        choir_t.note(beat, m, beats, 0.5)
    low_t.note(beat, root(sym, 2), beats, 0.6)
harp_t.seq(1, "-:4 D4 F#4 A4 D5 F#5:4", unit=0.25, vel=0.75)
drums.hit(0, "gong", 0.8)
drums.hit(0, "timp_lo", 0.9)
drums.hit(6, "timp_lo", 0.4)
song.no_loop(tail=3.0)

if __name__ == "__main__":
    render_main(song)
