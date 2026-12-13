"""COLD HEARTH: the title, login and hero screens. A lament on a ground, D minor, 3/4, 56 to the minute.

The bass walks down D C Bb A eight times (the lament tetrachord of Purcell's and Monteverdi's laments; ours has
C minor on its second step, so the Phrygian E flat of the hearth motif sits in the harmony). Harpsichord and bass
viol carry the ground; the violin enters on the second round with THE HEARTH MOTIF and varies it; on the fifth
round the bowed harp takes the motif while the violin holds a thread above; the sixth is the height; the last is
the ground alone again, ending on the dominant so the loop falls back into D.
"""
from hh_common import Score, brise, main

s = Score("hh_title", bpm=56, meter=3, bars=32, seed=1107)
s.hall(rt=(3.2, 2.6, 1.3), predelay=0.028, early=0.3)
s.dark = 5200.0

hc = s.track("harpsichord", gain=-10.0, pan=0.22, width=0.5, send=0.24, strum=0.045, jitter=0.01)
viol = s.track("viol", gain=-5.0, pan=0.08, width=0.35, send=0.22, jitter=0.014, gap=0.04, highpass=40.0)
vln = s.track("violin", gain=0.0, pan=-0.18, width=0.45, send=0.3, jitter=0.016, late=0.012, scoop=0.12)
harp = s.track("bowed_harp", gain=-2.5, pan=-0.34, width=0.5, send=0.32, jitter=0.02, late=0.02, vib=4.0)
cel = s.track("cellos", gain=-12.0, pan=0.3, width=0.8, send=0.36, jitter=0.02)

# The ground, eight times. Each round ends by easing into its dominant.
GROUND = ["d2:3 | c2:3 | bb1:3 | a1:3", "d2:3 | c2:3 | bb1:3 | a1:2 a1:1", "d2:3 | c2:2 c2:1 | bb1:3 | a1:3"]
for k in range(8):
    start = s.bar(1 + 4 * k)
    vel = ["mp", "mp", "mp", "mf", "mp", "mf", "mp", "mp"][k]
    viol.play(GROUND[k % 3], at=start, vel=vel, shape="swell")
    s.rit(start + 10.0, start + 12.0, 0.9 if k < 7 else 0.8)

# Harpsichord: what it does over each round (the right hand stays under the violin).
DM, CM, AMC, GMB, A = ("d3", "a3", "d4", "f4"), ("c3", "g3", "c4", "eb4"), ("c3", "a3", "c4", "e4"), ("bb2", "g3", "bb3", "d4"), ("a2", "e3", "a3", "c#4")
DARK, PLAIN = [DM, CM, GMB, A], [DM, AMC, GMB, A]


def rolled(chords):
    return " | ".join("[%s]:3" % ",".join(c) for c in chords)


def echoed(chords):
    return " | ".join("[%s]:2 %s:1" % (",".join(c), c[2]) for c in chords)


def broken(chords):
    return " | ".join(brise(*c) for c in chords)


hc.play("mp " + rolled(DARK), at=s.bar(1))
hc.play("mp " + echoed(DARK), at=s.bar(5))
hc.play("mp " + rolled(DARK[:2]) + " | " + broken(DARK[2:]), at=s.bar(9))
hc.play("mp " + broken(PLAIN), at=s.bar(13))
hc.play("p " + rolled(DARK), at=s.bar(17))
hc.play("mf " + broken(DARK[:3]) + " | [a2,e3,a3,c#4]:1.5 e4:.5 c#4:.5 a3:.5", at=s.bar(21))
hc.play("mp " + echoed(PLAIN), at=s.bar(25))
# The last round: the motif once more in the harpsichord's own top voice, then the dominant, rolled wide.
hc.play("mp [d3,a3]:1 [f3,d4]:2 | [c3,g3,eb4]:2 d4:1 | [bb2,g3,c4]:1 [d3,bb3]:2 | [a2,e3,a3,c#4,e4]:3", at=s.bar(29))

# Violin: silent for the first round, then the motif and what grows from it.
vln.play("mp a4:1 < d5:2~ | eb5:2~ mf d5:1 | > c5:1~ bb4:2~ | mp a4:2 r:1", at=s.bar(5))
vln.play("mp a4:1 d5:1~ f5:1 | eb5:1.5~ d5:.5~ c5:1 | < d5:1~ bb4:1~ g4:1 | mf e5:1~ tr c#5:2", at=s.bar(9))
vln.play("mf f5:1~ e5:.5~ d5:.5 a5:1 | g5:.5~ a5:.5~ g5:.5~ e5:.5~ c5:1 | d5:1~ bb4:.5~ c5:.5~ d5:.5~ g5:.5 | > f5:1~ e5:1~ mp c#5:1", at=s.bar(13))
vln.play("p a5:3_ | g5:3_ | g5:2~ f5:1 | e5:3", at=s.bar(17), shape="swell")
vln.play("mf a5:2~ g5:.5~ f5:.5 | eb5:1~ g5:1~ c6:1 | bb5:1.5~ a5:.5~ g5:1 | > f5:.5~ e5:.5~ d5:.5~ c#5:.5~ mp e5:1", at=s.bar(21))
vln.play("mp f5:1~ d5:1~ a4:1 | e5:1~ c5:1~ a4:1 | d5:1~ bb4:1~ g4:1 | mo a4:3", at=s.bar(25))

# Bowed harp: the motif on the fifth round, a low thread through the sixth.
harp.play("mp a3:1 d4:2~ | eb4:2~ d4:1 | c4:1~ bb3:2~ | a3:3", at=s.bar(17))
harp.play("mp d4:3 | c4:3 | bb3:2 d4:1 | c#4:3", at=s.bar(21), shape="swell")

# Cellos: a breath of low strings under rounds four to seven.
for k in (3, 4, 5, 6):
    cel.play("pp d3:3_ | c3:3_ | bb2:3_ | a2:3", at=s.bar(1 + 4 * k), vel="p" if k == 5 else "pp", shape="swell")

if __name__ == "__main__":
    main(s)
