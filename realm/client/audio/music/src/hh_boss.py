"""SURGE: the tide and boss music. A tarantella in D minor, 6/8, 132 dotted beats a minute.

It starts at once: drums and bounced bows for four bars, then the fiddle's dance over the old falling ground
D minor, C, B flat, A. A second strain turns to F and climbs. Then everything drops to a low drum and a pedal
while the fiddle plays THE HEARTH MOTIF bent out of shape (its rising fourth is now a tritone), twice, the second
time hammering; a run up the dominant; the dance again with the recorder on top; and a close that stops on the
dominant, so the loop throws itself back into D minor.
"""
from hh_common import Score, main

s = Score("hh_boss", bpm=198, meter=3, bars=72, seed=8821, target=-15.0)
s.hall(rt=(1.6, 1.3, 0.8), predelay=0.012, early=0.5)
s.dark = 6500.0

fid = s.track("violin", "fiddle", gain=0.0, pan=-0.2, width=0.45, send=0.2, jitter=0.007, gap=0.02)
rec = s.track("recorder_tenor", gain=-1.5, pan=0.25, width=0.4, send=0.22, jitter=0.007, gap=0.02)
spic = s.track("cellos_spic", gain=-6.5, pan=0.15, width=0.8, send=0.2, jitter=0.006)
bass = s.track("bass_spic", gain=-4.5, pan=0.0, width=0.3, send=0.14, jitter=0.006)
hc = s.track("harpsichord", gain=-10.5, pan=0.3, width=0.5, send=0.2, strum=0.012, jitter=0.006)
drum = s.track("frame_drum", gain=2.0, pan=-0.1, width=0.6, send=0.18, jitter=0.005)
boom = s.track("bass_drum", gain=-2.0, pan=0.0, width=0.5, send=0.16, jitter=0.005)
tamb = s.track("tambourine", gain=-1.0, pan=0.35, width=0.6, send=0.2, jitter=0.006)

# name: (bass, bounced-bow notes root fifth octave, harpsichord chord)
CH = {
    "Dm": ("d2", ("d3", "a3", "d4"), "[a3,d4,f4]"), "C": ("c2", ("c3", "g3", "c4"), "[g3,c4,e4]"),
    "Bb": ("bb1", ("bb2", "f3", "bb3"), "[f3,bb3,d4]"), "A": ("a1", ("a2", "e3", "a3"), "[e3,a3,c#4]"),
    "F": ("f2", ("f2", "c3", "f3"), "[f3,a3,c4]"), "Gm": ("g1", ("g2", "d3", "g3"), "[g3,bb3,d4]"),
    "Do": ("d2", ("d3", "ab3", "d4"), "[ab3,d4,f4]"), "Eb": ("eb2", ("eb3", "bb3", "eb4"), "[g3,bb3,eb4]"),
    "D5": ("d2", ("d3", "a3", "d4"), "[a3,d4]"),
}
GROUND = ["Dm", "C", "Bb", "A"]
DANCE = GROUND * 3 + ["Dm", "C", "Bb/A", "Dm"]
SECOND = ["F", "C", "Gm", "A"] * 3 + ["F", "C", "Gm/A", "Dm"]
BENT = ["Do", "Do", "Eb", "D5"]


def halves(name):
    a, _, b = name.partition("/")
    return CH[a], CH[b or a]


def gallop(name):
    return " ".join("%s:.5 %s:.5 %s:.5" % h[1] for h in halves(name))


def lilt(name):
    return " ".join("%s:1 %s:.5" % h[1][:2] for h in halves(name))


def roots(name, short=False):
    return " ".join(("%s:1 %s:.5" % (h[0], h[0])) if short else ("%s:1.5" % h[0]) for h in halves(name))


def struck(name, short=False):
    return " ".join(("%s:1^ %s:.5" % (h[2], h[2])) if short else ("%s:1.5^" % h[2]) for h in halves(name))


def lay(track, vel, first, chords, shape, **kw):
    track.play(vel + " " + " | ".join(shape(c, **kw) for c in chords), at=s.bar(first))


def bars(parts):
    return " | ".join(parts)


# The band, section by section: bars 1-4, 5-20, 21-36, 37-48, 49-64, 65-72.
lay(spic, "f", 1, ["Dm", "Dm", "Dm", "A"], gallop)
lay(spic, "mf", 5, DANCE, gallop)
lay(spic, "mf", 21, SECOND, lilt)
lay(spic, "mf", 37, BENT * 2, lilt)
lay(spic, "mf", 45, ["A"] * 4, gallop)
lay(spic, "f", 49, DANCE, gallop)
lay(spic, "f", 65, GROUND * 2, gallop)

lay(bass, "f", 1, ["Dm", "Dm", "Dm", "A"] + DANCE + SECOND, roots)
lay(bass, "mf", 37, BENT * 2, roots)
lay(bass, "mf", 45, ["A"] * 4, roots, short=True)
lay(bass, "f", 49, DANCE + GROUND * 2, roots, short=True)

lay(hc, "f", 1, ["Dm", "Dm", "Dm", "A"] + DANCE, struck)
lay(hc, "mf", 21, SECOND, struck)
lay(hc, "mf", 37, BENT, struck)
lay(hc, "mf", 41, BENT, struck, short=True)
lay(hc, "f", 45, ["A"] * 4, struck, short=True)
lay(hc, "f", 49, DANCE + GROUND * 2, struck, short=True)

MAIN, FILL, LIGHT = "D:.5^ t:.5 t:.5 T:.5 t:.5 t:.5", "D:.5^ t:.5 D:.5 D:.5 T:.5 T:.5", "D:1^ t:.5 T:1 t:.5"
LOW, ROLL = "D:1.5 d:1.5", "D:.5^ D:.5 D:.5 D:.5^ D:.5 D:.5"
FOUR = [MAIN, MAIN, MAIN, FILL]
drum.play("f " + bars(FOUR * 5), at=s.bar(1))
drum.play("mf " + bars([LIGHT, LIGHT, LIGHT, FILL] * 4), at=s.bar(21))
drum.play("mf " + bars([LOW] * 4 + ["D:1^ d:.5 D:1 d:.5"] * 4), at=s.bar(37))
drum.play("mf < " + bars([MAIN, MAIN, ROLL, ROLL]) + " ff", at=s.bar(45))
drum.play("f " + bars(FOUR * 4), at=s.bar(49))
drum.play("ff " + bars([MAIN] * 7 + [ROLL]), at=s.bar(65))

boom.play("f " + bars(["B:3"] * 20), at=s.bar(1))
boom.play("mf " + bars(["B:3", ".:3"] * 8), at=s.bar(21))
boom.play("mp " + bars(["B:3", ".:3"] * 4), at=s.bar(37))
boom.play("mf < " + bars(["B:3", "B:3", "B:1.5 B:1.5", "B:1.5 B:1.5"]) + " ff", at=s.bar(45))
boom.play("f " + bars(["B:1.5 B:1.5"] * 24), at=s.bar(49))

JINGLE = ".:.5 x:.5 x:.5 .:.5 x:.5 x:.5"
tamb.play("p " + bars([JINGLE] * 16), at=s.bar(21))
tamb.play("mf " + bars([JINGLE] * 16), at=s.bar(49))
tamb.play("f " + bars(["x:.5 x:.5 x:.5 x:.5 x:.5 x:.5"] * 8), at=s.bar(65))

# The dance.
DANCE_TUNE = (
    "d5:1~ a4:.5 d5:1~ f5:.5 | e5:1~ c5:.5 e5:1~ g5:.5 | f5:.5~ e5:.5~ d5:.5 f5:.5~ e5:.5~ d5:.5 | c#5:1~ e5:.5 a4:1.5 | "
    "d5:1~ a4:.5 d5:1~ f5:.5 | e5:1~ c5:.5 e5:1~ g5:.5 | f5:.5~ g5:.5~ a5:.5 g5:.5~ f5:.5~ d5:.5 | e5:.5~ f5:.5~ e5:.5 c#5:1.5 | "
    "a5:1~ f5:.5 d5:1~ f5:.5 | g5:1~ e5:.5 c5:1~ e5:.5 | f5:1~ d5:.5 bb4:1~ d5:.5 | e5:.5~ d5:.5~ c#5:.5 e5:.5~ d5:.5~ c#5:.5 | "
    "d5:.5~ e5:.5~ f5:.5 g5:.5~ a5:.5~ f5:.5 | g5:.5~ f5:.5~ e5:.5 g5:.5~ e5:.5~ c5:.5 | f5:.5~ e5:.5~ d5:.5 e5:.5~ d5:.5~ c#5:.5 | d5:1.5^ d5:1.5")
SECOND_TUNE = (
    "a5:1~ f5:.5 c5:1~ f5:.5 | g5:1~ e5:.5 c5:1~ e5:.5 | bb5:.5~ a5:.5~ g5:.5 bb5:.5~ a5:.5~ g5:.5 | a5:1~ e5:.5 c#5:1.5 | "
    "a5:1~ f5:.5 c5:1~ f5:.5 | g5:1~ e5:.5 c5:1~ e5:.5 | d5:.5~ g5:.5~ bb5:.5 a5:.5~ g5:.5~ f5:.5 | e5:1~ c#5:.5 a4:1.5 | "
    "f5:.5~ g5:.5~ a5:.5 c6:1~ a5:.5 | g5:.5~ a5:.5~ g5:.5 e5:1~ c5:.5 | d5:.5~ e5:.5~ f5:.5 g5:.5~ a5:.5~ bb5:.5 | a5:1.5 a5:.5~ g5:.5~ e5:.5 | "
    "f5:1~ a5:.5 c6:1~ a5:.5 | g5:1~ c6:.5 e5:1~ g5:.5 | f5:.5~ e5:.5~ d5:.5 e5:.5~ d5:.5~ c#5:.5 | d5:3")
fid.play("f r:3 | r:3 | r:3 | a4:.5~ b4:.5~ c#5:.5 e5:.5~ d5:.5~ c#5:.5", at=s.bar(1))
fid.play("f " + DANCE_TUNE, at=s.bar(5))
fid.play("mf " + SECOND_TUNE, at=s.bar(21))
rec.play("mp c5:3_ | c5:3 | d5:3_ | e5:3 | c5:3_ | c5:3 | d5:3_ | e5:3 | a5:3_ | g5:3 | g5:3_ | a5:3 | "
         "c6:3_ | c6:1.5 g5:1.5 | bb5:1.5 a5:1.5 | a5:3", at=s.bar(21))

# The motif bent: plain, then hammered, then the run up the dominant.
fid.play("f d5:1.5 ab5:1.5 | f5:1.5 ab5:1.5 | g5:1.5 eb5:1.5 | d5:3", at=s.bar(37), shape="swell")
fid.play("f d5:.5^ d5:.5 d5:.5 ab5:.5^ ab5:.5 ab5:.5 | f5:.5^ f5:.5 f5:.5 ab5:.5^ ab5:.5 ab5:.5 | "
         "g5:.5^ g5:.5 g5:.5 eb5:.5^ eb5:.5 eb5:.5 | d5:.5^ d5:.5 d5:.5 d5:1.5", at=s.bar(41))
rec.play("mf d5:1.5 ab5:1.5 | f5:1.5 ab5:1.5 | g5:1.5 eb5:1.5 | d5:3", at=s.bar(41))
fid.play("mf < a4:.5~ bb4:.5~ c#5:.5 d5:.5~ e5:.5~ f5:.5 | e5:.5~ f5:.5~ g5:.5 a5:.5~ g5:.5~ f5:.5 | "
         "e5:.5~ f5:.5~ g5:.5 a5:.5~ bb5:.5~ a5:.5 | ff c#6:1.5~ a5:.5 g5:.5 e5:.5", at=s.bar(45))

# The dance again with the recorder on top, and the close.
fid.play("f " + DANCE_TUNE, at=s.bar(49))
rec.play("mf " + DANCE_TUNE, at=s.bar(49))
CLOSE = ("d5:1.5^ f5:1.5 | e5:1.5^ g5:1.5 | f5:1.5^ d5:1.5 | e5:1.5 c#5:1.5 | a5:1.5^ f5:1.5 | g5:1.5^ e5:1.5 | "
         "f5:.5~ e5:.5~ d5:.5 bb4:.5~ d5:.5~ f5:.5 | e5:1.5^ a5:1.5^")
fid.play("ff " + CLOSE, at=s.bar(65))
rec.play("f " + CLOSE, at=s.bar(65))

if __name__ == "__main__":
    main(s)
