"""THE WORLD'S EDGE (field 5): almost nothing, E Phrygian, 48 to the minute.

A bass viol holds E. A bowed psaltery sighs a falling semitone, F to E and C to B, high up. A harp touches the
open fifth now and then, and a drum a long way off. A violin, far away and behind a wall of air, tries THE HEARTH
MOTIF: the first time it breaks off after three notes, the second time it gets through, the last time it stops
on the leaning note and lets it fall. Once the ground itself sinks to F and back.
"""
from hh_common import Score, main

s = Score("hh_edge", bpm=48, meter=4, bars=20, seed=7717, key=4, scale=(0, 1, 3, 5, 7, 8, 10))
s.hall(rt=(4.2, 3.4, 1.6), predelay=0.04, early=0.2)
s.dark = 5200.0

viol = s.track("viol", gain=-8.0, pan=0.0, width=0.35, send=0.24, jitter=0.03, highpass=30.0)
glass = s.track("psaltery_bow", gain=-5.0, pan=-0.32, width=0.5, send=0.34, jitter=0.03, late=0.02, vib=3.0)
harp = s.track("harp", gain=-10.0, pan=0.25, width=0.6, send=0.28, jitter=0.02, strum=0.07)
far = s.track("violin", "far_violin", gain=-5.0, pan=0.34, width=0.3, send=0.45, jitter=0.03, late=0.03, lowpass=3200.0,
              echo=(1.25, 0.4, 1800.0))
trem = s.track("cellos_trem", gain=-12.0, pan=-0.2, width=0.9, send=0.36, jitter=0.03)
drum = s.track("bass_drum", gain=-11.0, pan=0.1, width=0.6, send=0.34, jitter=0.02)

s.rit(s.bar(20), s.bar(21), 0.88)

# The ground: E, an octave doubled; once F (bars 13-14).
viol.hold_note(s.bar(1), "e2", 48, "p")
viol.hold_note(s.bar(1), "e1", 48, "pp")
viol.play("p f2:8_ e2:8_", at=s.bar(13), shape="swell")
viol.play("pp f1:8_ e1:8_", at=s.bar(13), shape="swell")
viol.hold_note(s.bar(17), "e2", 16, "p")
viol.hold_note(s.bar(17), "e1", 16, "pp")

# The sighs.
glass.play("p r:1 f6:1.5~ e6:1.5", at=s.bar(2))
glass.play("pp r:2 c6:1~ b5:1", at=s.bar(4))
glass.play("p f6:2~ e6:2", at=s.bar(8))
glass.play("pp r:1 c6:1.5~ b5:1.5", at=s.bar(12))
glass.play("p a5:4_ | c6:2~ a5:2 | c6:2~ b5:2", at=s.bar(13), shape="swell")
glass.play("p r:1 f6:1.5~ e6:1.5", at=s.bar(18))
glass.play("pp r:2 c6:1~ b5:1", at=s.bar(20))

# The far violin and the motif.
far.play("p r:2 b4:1 e5:1 | f5:2~ e5:2", at=s.bar(5))
far.play("mp b4:1 e5:1 f5:1~ e5:1 | d5:1 c5:1 b4:2~ | b4:2 r:2", at=s.bar(9))
far.play("p b4:1 e5:1 f5:2~ | f5:1~ e5:3", at=s.bar(17))

# The harp, now and then.
for bar, what in ((1, "[e2,b2,e3]:4"), (3, "[e2,b2,g3]:4"), (5, "e2:4"), (7, "[e2,b2,e3]:4"), (9, "[e2,b2,g3]:4"),
                  (10, "[c3,f3,a3]:2 [e2,b2,e3]:2"), (13, "[f2,c3,f3]:4"), (14, "[f2,c3,a3]:4"), (15, "[e2,b2,e3]:4"),
                  (17, "[e2,b2,g3]:4"), (19, "e2:2 b2:2")):
    harp.play("p " + what, at=s.bar(bar))

# A shiver, and the drum a long way off.
trem.play("pp [e3,b3]:8", at=s.bar(7), shape="swell")
trem.play("p [f3,c4]:8_ [e3,b3]:8", at=s.bar(13), shape="swell")
trem.play("pp e3:8", at=s.bar(19), shape="swell")
for bar, beat in ((1, 0.0), (3, 0.0), (7, 0.0), (11, 2.0), (13, 0.0), (15, 0.0), (19, 0.0)):
    drum.play("B:1", at=s.bar(bar, beat), vel="p" if bar in (13, 15) else "pp")

if __name__ == "__main__":
    main(s)
