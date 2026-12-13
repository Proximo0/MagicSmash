"""EMBERS: the town. A slow air by the fire, G Dorian, 3/4, 76 to the minute.

The folk harp plays alone first (so walking into town is quiet), then a tenor recorder sings the air over it. The
middle strain is darker and lower: the bowed harp over E flat and B flat, the recorder only answering. The air
comes back with both and a hand drum barely touched, and the harp ends alone on an open fifth on D that falls
back into G when the loop turns.
"""
from hh_common import Score, main

s = Score("hh_town", bpm=76, meter=3, bars=40, seed=2203, key=7, scale=(0, 2, 3, 5, 7, 9, 10))
s.hall(rt=(1.9, 1.6, 0.9), predelay=0.012, early=0.45)
s.dark = 7500.0

harp = s.track("harp", gain=-3.0, pan=-0.12, width=0.6, send=0.24, jitter=0.012, strum=0.04, tone=(("hs", 1400.0, 5.0),))
rec = s.track("recorder_tenor", gain=-2.5, pan=0.25, width=0.4, send=0.3, jitter=0.014, late=0.01, gap=0.03, vib=5.0)
bow = s.track("bowed_harp", gain=-1.5, pan=-0.36, width=0.5, send=0.34, jitter=0.02, late=0.015, vib=4.0)
viol = s.track("viol", gain=-9.0, pan=0.1, width=0.35, send=0.25, jitter=0.02, highpass=40.0)
drum = s.track("frame_drum", gain=-4.0, pan=0.3, width=0.5, send=0.3, jitter=0.012)

for phrase_end in (8, 16, 24, 32):
    s.rit(s.bar(phrase_end, 1.0), s.bar(phrase_end + 1), 0.92)
s.rit(s.bar(39), s.bar(41), 0.8)

# The harp. First strain: bass, middle, top, one to a beat; the second time round the middle beat divides.
harp.play("mp g2:1 d3:1 bb3:1 | bb2:1 f3:1 d4:1 | f2:1 c3:1 a3:1 | c3:1 g3:1 e4:1 | "
          "g2:1 d3:.5 g3:.5 bb3:1 | bb2:1 f3:.5 bb3:.5 d4:1 | f2:1 c3:.5 f3:.5 a3:1 | d2:1 a2:1 d3:.5 f3:.5", at=s.bar(1))
harp.play("p g2:1 d3:1 bb3:1 | bb2:1 f3:1 d4:1 | f2:1 c3:1 a3:1 | c3:1 g3:1 e4:1 | "
          "g2:1 d3:1 bb3:1 | bb2:1 f3:1 d4:1 | f2:1 c3:1 a3:1 | d2:1 a2:1 f3:1", at=s.bar(9))
harp.play("p [eb2,bb2,g3]:3 | [bb2,f3,d4]:3 | [f2,c3,a3]:3 | [g2,d3,bb3]:2 d3:1 | "
          "[eb2,bb2,g3]:3 | [bb2,f3,d4]:3 | [d2,a2,f3]:3 | [g2,d3,g3]:2 d3:1", at=s.bar(17))
harp.play("mp g2:1 d3:.5 g3:.5 bb3:1 | bb2:1 f3:.5 bb3:.5 d4:1 | f2:1 c3:.5 f3:.5 a3:1 | c3:1 g3:.5 c4:.5 e4:1 | "
          "g2:1 d3:.5 g3:.5 bb3:1 | bb2:1 f3:.5 bb3:.5 d4:1 | f2:1 c3:.5 f3:.5 a3:1 | d2:1 a2:1 f3:1", at=s.bar(25))
harp.play("mp g2:1 d3:.5 g3:.5 bb3:.5 d4:.5 | eb2:1 bb2:.5 eb3:.5 g3:.5 bb3:.5 | bb2:1 f3:.5 bb3:.5 d4:.5 f4:.5 | f2:1 c3:.5 f3:.5 a3:.5 c4:.5 | "
          "p g2:1 d3:.5 g3:.5 bb3:1 | eb2:1 bb2:.5 eb3:.5 g3:1 | d2:1 a2:1 f3:1 | [d2,a2,d3]:3", at=s.bar(33))

# The air, on the recorder.
AIR = ("d5:1.5~ c5:.5 bb4:1 | mo d5:2 f5:1 | f5:1~ e5:.5~ d5:.5 c5:1 | e5:2~ d5:.5~ c5:.5 | "
       "d5:1.5~ c5:.5 bb4:1 | d5:1~ bb4:1~ g4:1 | a4:1.5~ bb4:.5 c5:1 | a4:2, r:1")
rec.play("mp " + AIR, at=s.bar(9))
rec.play("p r:1 d5:.5~ c5:.5~ bb4:1", at=s.bar(20))
rec.play("p r:1 bb4:.5~ a4:.5~ g4:1", at=s.bar(24))
rec.play("mf d5:1.5~ c5:.5 bb4:1 | mo d5:2 f5:1 | g5:1~ f5:.5~ e5:.5 c5:1 | e5:2~ d5:.5~ c5:.5 | "
         "d5:1.5~ c5:.5 bb4:1 | d5:1~ bb4:1~ g4:1 | > a4:1.5~ bb4:.5 c5:1 | mp a4:2, r:1", at=s.bar(25))

# The dark strain, on the bowed harp; then long notes under the air's return.
bow.play("mp g4:2~ bb4:1 | f4:2~ d4:1 | c4:1 f4:1~ a4:1 | g4:3 | g4:1 bb4:1~ eb5:1 | d5:2~ bb4:1 | a4:1.5~ g4:.5~ f4:1 | g4:3", at=s.bar(17))
bow.play("p bb3:3_ | d4:3_ | c4:3_ | g3:3 | bb3:3_ | f4:2~ d4:1 | c4:3_ | a3:3", at=s.bar(25), shape="swell")
bow.play("pp g3:3_ | g3:3_ | f3:3_ | f3:3 | g3:3_ | g3:3", at=s.bar(33), shape="swell")

# A bass under the dark strain and the return.
viol.play("p eb2:3_ | bb1:3_ | f2:3_ | g2:3 | eb2:3_ | bb1:3_ | d2:3_ | g2:3", at=s.bar(17), shape="swell")
viol.play("p g2:3_ | bb1:3_ | f2:3_ | c2:3 | g2:3_ | bb1:3_ | f2:3_ | d2:3", at=s.bar(25), shape="swell")

# The hand drum, only under the return.
drum.play("p " + " | ".join(["D:1.5 t:.5 t:1", "D:1 .:1 t:1"] * 4), at=s.bar(25))

if __name__ == "__main__":
    main(s)
