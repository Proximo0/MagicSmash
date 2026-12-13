"""THE HANGED WOOD (field 1): a slow song for the bowed harp over a drone, A minor, 60 to the minute.

Nothing here moves quickly. A bass viol holds A, a harp touches the fifth, a frame drum beats like a heart. The
bowed harp sings two plain phrases with its drone string sounding under every bow. Then the tune bends Phrygian
(B flat, over D and then E in the bass) and a bass recorder calls from further in. The tune comes back with the
recorder walking down under it and stops on E, so the wood is still waiting when the loop turns.
"""
from hh_common import Score, droned, main

s = Score("hh_wood", bpm=60, meter=4, bars=24, seed=4409, key=9)
s.hall(rt=(3.4, 2.8, 1.4), predelay=0.03, early=0.28)
s.dark = 5200.0

bow = s.track("bowed_harp", gain=-1.0, pan=-0.18, width=0.5, send=0.26, jitter=0.022, late=0.015, vib=4.0)
string = s.track("bowed_harp", "drone_string", gain=-8.0, pan=-0.1, width=0.5, send=0.26, jitter=0.022, late=0.015)
viol = s.track("viol", gain=-9.0, pan=0.06, width=0.35, send=0.24, jitter=0.02, highpass=36.0)
harp = s.track("harp", gain=-10.5, pan=0.2, width=0.6, send=0.24, jitter=0.014, strum=0.05)
rec = s.track("recorder_bass", gain=-8.5, pan=0.4, width=0.4, send=0.34, jitter=0.02, late=0.02, vib=4.0, echo=(1.0, 0.3, 1800.0))
trem = s.track("violas_trem", gain=-13.0, pan=-0.4, width=0.9, send=0.36, jitter=0.03)
drum = s.track("frame_drum", gain=-4.0, pan=0.1, width=0.5, send=0.24, jitter=0.012)

for end in (4, 8, 12, 16, 20):
    s.rit(s.bar(end, 2.0), s.bar(end + 1), 0.93)
s.rit(s.bar(24), s.bar(25), 0.85)

# The song.
FIRST = "a4:2 b4:1 c5:1 | b4:2 g4:2 | a4:3 e4:1 | a4:4,"
SECOND = "c5:2 d5:1 e5:1 | d5:2 b4:2 | c5:1.5~ b4:.5 a4:1 g4:1 | a4:4,"
BENT = "a4:2~ bb4:2 | a4:2 f4:2 | g4:1 a4:1 bb4:1~ a4:1 | e4:4,"
ASKING = "e4:2 a4:2 | c5:2~ b4:1 a4:1 | g4:2 f4:2 | e4:4,"
LAST = "c5:2 d5:1 e5:1 | d5:2 b4:2 | > a4:1 g4:1 f4:1 g4:1 | p e4:4"
bow.play("mp " + FIRST + " | " + SECOND, at=s.bar(1))
bow.play("mp " + BENT + " | p " + ASKING, at=s.bar(9))
bow.play("mf " + FIRST + " | " + LAST, at=s.bar(17))
# Its drone string, on A; silent where the tune bends over E (bars 11-12), so that phrase stands bare.
string.play("p " + droned(FIRST + " | " + SECOND, "a3"), at=s.bar(1))
string.play("p " + droned("a4:2~ bb4:2 | a4:2 f4:2", "a3"), at=s.bar(9))
string.play("pp " + droned(ASKING, "a3"), at=s.bar(13))
string.play("mp " + droned(FIRST + " | c5:2 d5:1 e5:1 | d5:2 b4:2 | > a4:1 g4:1 f4:1 g4:1 | pp e4:4", "a3"), at=s.bar(17))

# The ground under it: A, then D and E under the bent phrase, and D, E again to end each half.
viol.hold_note(s.bar(1), "a1", 32, "p")
viol.play("p d2:8_ e2:8_", at=s.bar(9), shape="swell")
viol.hold_note(s.bar(13), "a1", 8, "p")
viol.play("p d2:4_ e2:4_", at=s.bar(15), shape="swell")
viol.hold_note(s.bar(17), "a1", 24, "p")
viol.play("p d2:4_ e2:4", at=s.bar(23), shape="swell")

# The harp: the fifth, never quite the same way twice.
harp.play("p a2:1 e3:1 a3:2 | a2:2 e3:2 | a2:1 e3:1 a3:1 e3:1 | a2:4 | a2:1 e3:1 c4:2 | g2:2 d3:2 | a2:1 e3:1 a3:2 | [a2,e3,a3]:4", at=s.bar(1))
harp.play("p d3:1 a3:1 d4:2 | d3:2 a3:2 | [e2,e3]:4 | e2:2 e3:2 | a2:1 e3:1 a3:2 | a2:2 e3:2 | d3:1 a3:1 d4:2 | [e2,b2,e3]:4", at=s.bar(9))
harp.play("mp a2:1 e3:1 a3:2 | g2:1 d3:1 g3:2 | a2:1 e3:1 a3:1 e3:1 | a2:2 e3:2 | a2:1 e3:1 c4:2 | g2:2 d3:2 | p d3:1 a3:1 d4:2 | [e2,b2,e3]:4", at=s.bar(17))

# The recorder: calls in the gaps, then a line walking down under the tune's return.
rec.play("p r:1.5 e4:.5~ c4:2", at=s.bar(4))
rec.play("p r:1.5 g4:.5~ e4:2", at=s.bar(8))
rec.play("p r:1.5 a4:.5~ e4:2", at=s.bar(12))
rec.play("p r:1.5 e4:.5~ b3:2", at=s.bar(16))
rec.play("mp e4:4 | d4:4 | c4:3 b3:1 | a3:4, | e4:4 | g4:2 d4:2 | f4:2 d4:2 | p r:1.5 e4:.5~ b3:2", at=s.bar(17))

# A shiver of violas under the bent phrase and under the last one.
trem.play("p d4:8_ g3:8", at=s.bar(9), shape="swell")
trem.play("p [e3,a3]:8_ [d3,a3]:4_ [e3,b3]:4", at=s.bar(21), shape="swell")

# The heart: two soft strokes a bar; single strokes under the bent phrase; quicker at the end.
BEAT, SLOW, QUICK = "D:.5 d:3.5", "D:4", "D:.5 d:1.5 D:.5 d:1.5"
drum.play("pp " + " | ".join([BEAT] * 6), at=s.bar(3))
drum.play("pp " + " | ".join([SLOW] * 4), at=s.bar(9))
drum.play("pp " + " | ".join([BEAT] * 4), at=s.bar(13))
drum.play("p " + " | ".join([BEAT, BEAT, BEAT, QUICK, BEAT, QUICK, QUICK, SLOW]), at=s.bar(17))

if __name__ == "__main__":
    main(s)
