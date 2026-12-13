"""THE TOWER (field 4): organ and harpsichord, D minor, 66 to the minute.

The ground is the first phrase of the Dies irae (the 13th-century chant: F E F D, E C D D). The organ gives it
bare; then it goes to the bass with chords above it and the harpsichord breaking them; then to the top over a
walking bass. In the middle the organ's two voices chase each other on THE HEARTH MOTIF, and the cellos and the
high pipes do the same again. The chant returns with everything, and a short close on the motif stops on the
dominant, so the bare chant begins again.
"""
from hh_common import Score, main

s = Score("hh_tower", bpm=66, meter=4, bars=28, seed=7019)
s.hall(rt=(3.8, 3.0, 1.5), predelay=0.03, early=0.3)
s.dark = 6500.0

org = s.track("organ", gain=-5.0, pan=-0.12, width=0.7, send=0.3, jitter=0.008, gap=0.03)
org4 = s.track("organ4", gain=-12.0, pan=-0.2, width=0.7, send=0.34, jitter=0.008, gap=0.03)
hc = s.track("harpsichord_fr", gain=-9.0, pan=0.28, width=0.5, send=0.26, strum=0.035, jitter=0.009, tone=(("hs", 2800.0, -2.0),))
viol = s.track("viol", gain=-6.0, pan=0.08, width=0.35, send=0.24, jitter=0.014, gap=0.03, highpass=36.0)
cel = s.track("cellos", gain=-8.0, pan=0.3, width=0.8, send=0.34, jitter=0.02)
trem = s.track("cellos_trem", gain=-9.0, pan=0.2, width=0.9, send=0.4, jitter=0.03)

for end in (4, 8, 12, 16, 20, 24):
    s.rit(s.bar(end, 2.0), s.bar(end + 1), 0.93)
s.rit(s.bar(28), s.bar(29), 0.85)

CHANT = "f4:2_ e4:2_ | f4:2_ d4:2_ | e4:2_ c4:2_ | d4:4"
WALK = "d2:2 c#2:2 | d2:2 bb1:2 | g1:2 a1:2 | d2:4"
INNER = "a3:2 a3:2 | a3:2 bb3:2 | bb3:2 a3:2 | a3:4"
MOTIF = "a4:1 d5:1 eb5:1 d5:1 | c5:1 bb4:1 a4:2"
UNDER = "d2:2 g2:2 | a1:1 bb1:1 c2:1 d2:1 | f2:1 g2:1 a2:2 | d2:4"   # the bass of the chase


def four(notes):
    """Half a bar of broken chord: four notes, a half beat each."""
    return " ".join("%s:.5" % n for n in notes.split())


def eight(notes):
    """Half a bar in quarter beats: the four notes, twice."""
    return " ".join("%s:.25" % n for n in (notes + " " + notes).split())


# 1-4: the chant bare, in octaves on the organ, over a held D.
org.play("f " + CHANT, at=s.bar(1), shift=-12)
org4.play("mp " + CHANT, at=s.bar(1))
viol.hold_note(s.bar(1), "d2", 16, "mp")
hc.play("mf [d2,a2,d3,a3]:8 [d2,a2,d3]:8", at=s.bar(1))
trem.play("p [d3,a3]:8_ [d3,a3]:8", at=s.bar(1), shape="swell")

# 5-8: the chant in the bass, chords above, the harpsichord breaking them.
viol.play("mf " + CHANT, at=s.bar(5), shift=-24)
org.play("mp [a3,d4,f4]:2 [g3,c4,e4]:2 | [a3,c4,f4]:2 [a3,d4,f4]:2 | [g3,bb3,d4]:2 [a3,c4,e4]:2 | [a3,d4,g4]:2 [a3,d4,f4]:2", at=s.bar(5))
hc.play("mp " + " | ".join([four("d5 a4 f4 a4") + " " + four("c5 g4 e4 g4"), four("c5 a4 f4 a4") + " " + four("d5 a4 f4 a4"),
                            four("d5 bb4 g4 bb4") + " " + four("e5 c5 a4 c5"), four("d5 a4 g4 a4") + " " + four("d5 a4 f4 d4")]), at=s.bar(5))

# 9-12: the chant on top, in octaves on two stops, over a walking bass.
org.play("mf " + CHANT, at=s.bar(9))
org4.play("mf " + CHANT, at=s.bar(9), shift=12)
org.play("mp " + INNER, at=s.bar(9))
viol.play("mf " + WALK, at=s.bar(9))
hc.play("mp " + " | ".join([four("d3 a3 f4 a3") + " " + four("c#3 a3 e4 a3"), four("d3 a3 f4 a3") + " " + four("bb2 f3 d4 f3"),
                            four("g2 g3 e4 bb3") + " " + four("a2 e3 c4 e3"), four("d3 a3 f4 a3") + " [d3,a3,d4]:2"]), at=s.bar(9))

# 13-16: the motif in the organ's upper voice; the lower voice follows a bar behind, an octave below.
org.play("mp " + MOTIF + " | f5:2 e5:2 | d5:4", at=s.bar(13))
org.play("mp " + MOTIF + " | a4:2 f4:1 a4:1", at=s.bar(14), shift=-12)
viol.play("p " + UNDER, at=s.bar(13))
hc.play("mp [f2,c3,a3]:1 [g2,d3,bb3]:1 [a2,e3,c#4]:2 | [d2,a2,d3,f3]:4", at=s.bar(15))

# 17-20: the same chase, the cellos leading and the high pipes following, the harpsichord running under.
cel.play("mf " + MOTIF + " | f5:2 e5:2 | d5:4", at=s.bar(17), shift=-12)
org4.play("mf " + MOTIF + " | a4:2 f4:2", at=s.bar(18), shift=12)
viol.play("mp " + UNDER, at=s.bar(17))
hc.play("mp " + " | ".join([four("d3 a3 f4 a3") + " " + four("g2 bb3 g3 bb3"), four("a2 e3 bb2 f3") + " " + four("c3 g3 d3 a3"),
                            four("f2 a3 g2 d4") + " " + four("a2 e3 c#4 e3"), four("d3 a3 d4 f4") + " [d3,a3,d4]:2"]), at=s.bar(17))
org.play("mp [a3,d4,f4]:4", at=s.bar(20))

# 21-24: the chant with everything.
org.play("f " + CHANT, at=s.bar(21))
org4.play("f " + CHANT, at=s.bar(21), shift=12)
org.play("mf " + INNER, at=s.bar(21))
viol.play("f " + WALK, at=s.bar(21))
cel.play("mf [d3,a3]:2 [e3,a3]:2 | [d3,a3]:2 [d3,f3]:2 | [d3,g3]:2 [e3,a3]:2 | [d3,a3]:4", at=s.bar(21))
hc.play("mf " + " | ".join([eight("f5 d5 a4 d5") + " " + eight("e5 c#5 a4 c#5"), eight("f5 d5 a4 d5") + " " + eight("f5 d5 bb4 d5"),
                            eight("e5 bb4 g4 bb4") + " " + eight("e5 c5 a4 c5"),
                            "f5:.25 d5:.25 a4:.25 d5:.25 a4:.25 f4:.25 d4:.25 f4:.25 [d3,a3,d4]:2"]), at=s.bar(21))

# 25-28: the close: the motif once more, then the dominant, held.
org.play("mp " + MOTIF + " | [c#4,e4,a4]:8", at=s.bar(25))
viol.play("p d2:2 g2:2 | a1:1 bb1:1 c2:1 d2:1 | a1:8", at=s.bar(25))
hc.play("mp [d3,a3,f4]:2 [g2,bb3,eb4]:1 [g2,bb3,d4]:1 | [a2,e3,c4]:1 [bb2,f3,d4]:1 [c3,g3,eb4]:1 [d3,a3,d4]:1 | "
        "[a2,e3,a3,c#4]:4 | p a2:1 e3:1 a3:1 c#4:1", at=s.bar(25))
trem.play("pp [a2,e3]:8", at=s.bar(27), shape="swell")

if __name__ == "__main__":
    main(s)
