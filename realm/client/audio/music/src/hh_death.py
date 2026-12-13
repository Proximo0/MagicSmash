"""The death sting: THE HEARTH MOTIF falling instead of rising, and the hearth's answer. Plays once.

The violin falls from D to A, leans on B flat as the motif leans on E flat, and sinks to the low D with the
bowed harp a third under it. The harp answers with D major: the fire is still lit.
"""
from hh_common import Score, main

s = Score("hh_death", bpm=76, meter=4, seed=9907, loop=False)
s.hall(rt=(2.4, 2.0, 1.0), predelay=0.02, early=0.35)
s.dark = 5600.0
s.end_db = -46.0

vln = s.track("violin", gain=0.0, pan=-0.15, width=0.45, send=0.3, jitter=0.01)
bow = s.track("bowed_harp", gain=0.0, pan=-0.3, width=0.5, send=0.32, jitter=0.012, late=0.01)
viol = s.track("viol", gain=-5.0, pan=0.08, width=0.35, send=0.24, jitter=0.012, highpass=36.0)
harp = s.track("harp", gain=-5.5, pan=0.15, width=0.6, send=0.3, strum=0.06, ring=3.2)

s.rit(s.bar(2, 2.0), s.bar(3), 0.85)
vln.play("mf d5:1.5~ a4:1.5 bb4:1~ | a4:2 > g4:1~ f4:1 | p d4:3", at=s.bar(1))
bow.play("mp r:1.5 f4:1.5 g4:1 | f4:2 e4:1 d4:1 | p a3:3", at=s.bar(1))
viol.play("mp d2:4_ | d2:2 a1:2 | p d2:3", at=s.bar(1), shape="swell")
harp.play("mp [d2,a2,d3,f#3,a3,d4,f#4]:3", at=s.bar(3))

if __name__ == "__main__":
    main(s)
