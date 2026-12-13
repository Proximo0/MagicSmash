"""THE HERMIT'S PEAKS (field 3): one recorder on a mountain, B minor, 63 to the minute.

An alto recorder plays alone and the far wall of the valley answers two beats later: the echo is its second
voice, and the air is written so the two agree. A harp sets one chord under each bar, a bass viol holds B, and
notes of a bowed psaltery hang above like ice. In the middle the recorder stops; the harp walks the old falling
bass B A G F sharp with the psaltery a twelfth above every step, hollow as early organum. The air returns and
ends open on F sharp, the fifth, so the loop falls back to B.
"""
from hh_common import Score, main

s = Score("hh_peaks", bpm=63, meter=4, bars=28, seed=6613, key=11)
s.hall(rt=(3.6, 3.0, 1.5), predelay=0.035, early=0.25)
s.dark = 6000.0

rec = s.track("recorder_alto", gain=-1.0, pan=-0.1, width=0.4, send=0.24, jitter=0.02, late=0.01, gap=0.03, vib=5.0,
              echo=(2.0 * 60.0 / 63.0, 0.3, 2400.0))
harp = s.track("harp", gain=-8.0, pan=0.2, width=0.6, send=0.2, jitter=0.014, strum=0.055)
viol = s.track("viol", gain=-8.0, pan=0.05, width=0.35, send=0.22, jitter=0.02, highpass=36.0)
ice = s.track("psaltery_bow", gain=-7.0, pan=-0.38, width=0.5, send=0.32, jitter=0.03, late=0.02, vib=3.0)
cel = s.track("cellos", gain=-13.0, pan=0.3, width=0.9, send=0.3, jitter=0.03)

for end in (4, 8, 12, 16, 20, 24):
    s.rit(s.bar(end, 2.0), s.bar(end + 1), 0.92)
s.rit(s.bar(28), s.bar(29), 0.85)

# The air. Each phrase leaves room for the valley to answer.
rec.play("mp r:2 f#5:1~ b5:1 | a5:2~ f#5:1 e5:1 | f#5:4, | r:4 | "
         "r:2 f#5:1~ b5:1 | a5:1~ b5:1~ d6:2 | b5:2~ c#6:1 a5:1 | b5:3, r:1", at=s.bar(1))
rec.play("mf d6:2~ b5:1 a5:1 | b5:2~ g5:1 f#5:1 | e5:2~ f#5:1 a5:1 | f#5:4, | "
         "mp e5:2~ g5:1 f#5:1 | d5:2~ e5:1 f#5:1 | e5:3 c#5:1 | b4:4", at=s.bar(9))
rec.play("mp r:2 f#5:1~ b5:1 | a5:2~ f#5:1 e5:1 | d5:1~ e5:1~ f#5:2~ | f#5:2, r:2 | "
         "mf b5:2~ a5:1 f#5:1 | > e5:2~ d5:1 e5:1 | p f#5:4_ | r:4", at=s.bar(21))

# The harp: a chord a bar, sometimes a second touch.
BM, A, D, G, EM = "[b2,f#3,b3,d4]", "[a2,e3,a3,c#4]", "[d3,a3,d4,f#4]", "[g2,d3,g3,b3]", "[e2,b2,e3,g3]"
harp.play("p %s:4 | %s:4 | %s:2 f#3:1 b3:1 | %s:4 | %s:4 | %s:4 | %s:4 | %s:2 f#3:1 d4:1" % (BM, A, BM, BM, BM, D, A, BM), at=s.bar(1))
harp.play("mp %s:4 | %s:4 | %s:4 | %s:4 | p %s:4 | %s:4 | [f#2,c#3,e3,a3]:4 | %s:4" % (D, G, A, BM, EM, BM, BM), at=s.bar(9))
harp.play("mp b2:1 f#3:1 b3:1 d4:1 | a2:1 e3:1 a3:1 c#4:1 | g2:1 d3:1 g3:1 b3:1 | f#2:1 c#3:1 f#3:1 a3:1", at=s.bar(17))
harp.play("p %s:4 | %s:4 | %s:2 f#3:1 b3:1 | %s:4 | %s:4 | %s:4 | [f#2,c#3,f#3]:4 | f#2:2 c#3:2" % (BM, A, BM, BM, BM, EM), at=s.bar(21))

# The ground.
viol.hold_note(s.bar(1), "b1", 32, "p")
viol.play("p d2:4_ g1:4_ a1:4_ b1:4_ e2:4_ b1:4_ f#1:4_ b1:4_ b1:4_ a1:4_ g1:4_ f#1:4", at=s.bar(9), shape="swell")
viol.hold_note(s.bar(21), "b1", 16, "p")
viol.play("p b1:4_ e2:4_ f#1:8", at=s.bar(25), shape="swell")

# Ice: single high notes in the recorder's silences, and the line of the middle.
ice.play("pp f#6:4", at=s.bar(4), shape="swell")
ice.play("pp f#6:4", at=s.bar(12), shape="swell")
ice.play("p f#6:4_ | e6:4_ | d6:4_ | c#6:4", at=s.bar(17), shape="swell")
ice.play("pp b5:4", at=s.bar(24), shape="swell")
ice.play("pp c#6:8", at=s.bar(27), shape="swell")

# Low strings under the middle and the end.
cel.play("pp [b2,f#3]:4_ | [a2,e3]:4_ | [g2,d3]:4_ | [f#2,c#3]:4", at=s.bar(17), shape="swell")
cel.play("pp [b2,f#3]:4_ | [b2,e3]:4_ | [c#3,f#3]:8", at=s.bar(25), shape="swell")

if __name__ == "__main__":
    main(s)
