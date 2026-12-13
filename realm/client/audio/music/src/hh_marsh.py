"""THE MOON MARSH (field 2): still water under a moon, C Phrygian, 6/8, 46 dotted beats a minute.

The harp turns broken chords over a low C; the D flat chord a step above keeps sinking back onto it (the Phrygian
fall). A plucked psaltery drips, never twice in the same place: the seed decides where. An alto recorder sings
three long phrases. In the middle the harp stills to single chords and a bowed psaltery holds a thin high line
with the cellos shivering under it; then the song again, and the harp alone.
"""
import numpy as np

from hh_common import Score, brise, main

s = Score("hh_marsh", bpm=69, meter=3, bars=36, seed=5511, key=0, scale=(0, 1, 3, 5, 7, 8, 10))
s.hall(rt=(3.0, 2.5, 1.3), predelay=0.025, early=0.3)
s.dark = 5600.0

harp = s.track("harp", gain=-6.5, pan=-0.15, width=0.6, send=0.24, jitter=0.012, strum=0.045)
rec = s.track("recorder_alto", gain=-1.5, pan=0.22, width=0.4, send=0.3, jitter=0.016, late=0.012, gap=0.03, vib=5.0)
glass = s.track("psaltery_bow", gain=-5.5, pan=-0.35, width=0.5, send=0.36, jitter=0.03, late=0.02, vib=3.0)
drip = s.track("psaltery", gain=-9.0, pan=0.4, width=0.7, send=0.4, jitter=0.03)
viol = s.track("viol", gain=-8.0, pan=0.05, width=0.35, send=0.22, jitter=0.02, highpass=36.0)
trem = s.track("cellos_trem", gain=-13.0, pan=0.3, width=0.9, send=0.36, jitter=0.03)

for end in (4, 8, 12, 16, 20, 24, 28, 32):
    s.rit(s.bar(end, 1.5), s.bar(end + 1), 0.93)
s.rit(s.bar(36), s.bar(37), 0.85)

CM, DB, BBM = ("c3", "g3", "c4", "eb4"), ("db3", "ab3", "db4", "f4"), ("bb2", "f3", "bb3", "db4")
AB, FM = ("ab2", "eb3", "ab3", "c4"), ("f2", "c3", "f3", "ab3")
CHORDS = ([CM, CM, DB, CM] * 2 + [BBM, AB, DB, CM] + [FM, CM, DB, CM] + [AB, FM, DB, CM] + [BBM, AB, DB, CM]
          + [CM, CM, DB, CM] + [BBM, AB, DB, CM] + [CM, DB, CM, CM])
ROOT = {CM: "c2", DB: "db2", BBM: "bb1", AB: "ab1", FM: "f2"}
HIGH = {CM: ("g5", "c6", "eb6"), DB: ("ab5", "db6", "f6"), BBM: ("f5", "bb5", "db6"), AB: ("ab5", "c6", "eb6"), FM: ("ab5", "c6", "f6")}


def turn(c):
    return brise(*c)


def rise(c):
    return "%s:.5 %s:.5 %s:.5 %s:1.5" % c


def rolled(c):
    return "[%s]:3" % ",".join(c)


# The harp: turning for the song (every other bar it stops at the top to listen), single chords in the middle.
for first, vel in ((1, "p"), (5, "mp"), (9, "mp"), (13, "mp"), (25, "mp"), (29, "mp")):
    four = CHORDS[first - 1:first + 3]
    harp.play(vel + " " + " | ".join([turn(four[0]), rise(four[1]), turn(four[2]), rise(four[3])]), at=s.bar(first))
harp.play("p " + " | ".join(rolled(c) for c in CHORDS[16:21]) + " | [ab2,eb3,ab3,c4]:1.5 eb3:.5 ab3:.5 c4:.5 | " + rolled(DB) + " | " + rise(CM), at=s.bar(17))
harp.play("p " + turn(CM) + " | " + rise(DB) + " | " + turn(CM) + " | c3:.5 g3:.5 c4:2", at=s.bar(33))

# The song.
ONE = "g5:2~ ab5:1 | g5:3 | f5:1~ eb5:.5 db5:1.5 | c5:3,"
TWO = "f5:1.5~ db5:1.5 | eb5:1~ c5:.5 ab4:1.5 | ab4:1~ bb4:.5 db5:1.5 | c5:3,"
THREE = "c6:1.5~ ab5:1.5 | g5:1~ ab5:.5 g5:1.5 | f5:1~ g5:.5 ab5:1.5 | g5:3,"
rec.play("mp " + ONE + " | " + TWO + " | mf " + THREE, at=s.bar(5))
rec.play("p r:1 g5:.5~ ab5:.5~ g5:1", at=s.bar(20))
rec.play("p r:1 eb5:.5~ db5:.5~ c5:1", at=s.bar(24))
rec.play("mp " + ONE + " | " + TWO, at=s.bar(25))

# The bowed psaltery: the thin line of the middle, then a thread above the song's return.
glass.play("p eb6:3_ | c6:3_ | db6:3_ | c6:3 | db6:3_ | c6:1.5~ ab5:1.5 | ab5:3_ | g5:3", at=s.bar(17), shape="swell")
glass.play("pp c6:6_ | db6:3_ | c6:3 | db6:3_ | c6:3_ | ab5:3_ | g5:3", at=s.bar(25), shape="swell")

# The bass: the root of each chord from the fifth bar on.
for k in range(4, 36):
    viol.play("%s:3_" % ROOT[CHORDS[k]], at=s.bar(k + 1), vel="p", shape="swell")

# The cellos shiver under the middle and where each strain sinks from D flat to C.
trem.play("pp [ab3,eb4]:3_ | [ab3,c4]:3_ | [ab3,db4]:3_ | [g3,c4]:3", at=s.bar(17), shape="swell")
for bar in (15, 23, 31):
    trem.play("p [ab3,db4]:3_ | [g3,c4]:3", at=s.bar(bar), shape="swell")

# The drips: none, one or two a bar, on any half beat, from the notes of the bar's chord.
rng = np.random.default_rng(s.seed)
for k, chord in enumerate(CHORDS):
    for _ in range(int(rng.choice([0, 1, 1, 2]))):
        drip.play("%s:1" % rng.choice(HIGH[chord]), at=s.bar(k + 1, 0.5 * int(rng.integers(0, 6))), vel=float(rng.uniform(0.3, 0.55)))

if __name__ == "__main__":
    main(s)
