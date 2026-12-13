"""THE FOOL'S ROAD (field 0): a walking tune in the old estampie way, D Dorian, 6/8, 64 dotted beats a minute.

Each strain is played twice, first with an open ending (it stops on E, over the bass's A) and then a closed one
(it comes home to D), as the medieval dance tunes do. A fiddle low on its D string leads over a drone, a harp
rocking on the fifth and a hand drum; the recorder takes the second strain; the middle is darker (the bowed harp
alone over the drum); then fiddle and recorder together.
"""
from hh_common import Score, main

s = Score("hh_field", bpm=96, meter=3, bars=52, seed=3301, key=2, scale=(0, 2, 3, 5, 7, 9, 10))
s.hall(rt=(2.0, 1.7, 1.0), predelay=0.015, early=0.4)
s.dark = 5600.0

fid = s.track("violin", "fiddle", gain=-1.0, pan=-0.2, width=0.45, send=0.26, jitter=0.014, late=0.006, scoop=0.3, gap=0.03)
rec = s.track("recorder_tenor", gain=-4.0, pan=0.26, width=0.4, send=0.3, jitter=0.013, late=0.008, gap=0.035)
bow = s.track("bowed_harp", gain=0.0, pan=-0.3, width=0.5, send=0.32, jitter=0.02, late=0.012, vib=3.0)
harp = s.track("harp", gain=-9.5, pan=0.12, width=0.6, send=0.22, jitter=0.011)
viol = s.track("viol", gain=-8.0, pan=0.05, width=0.35, send=0.22, jitter=0.02, highpass=40.0)
drum = s.track("frame_drum", gain=-4.0, pan=0.22, width=0.5, send=0.26, jitter=0.01)

for end in (12, 20, 32, 40, 48):
    s.rit(s.bar(end, 1.5), s.bar(end + 1), 0.94)
s.rit(s.bar(52), s.bar(53), 0.88)

HD, HC, HA = "d3:1 a3:.5 d4:1 a3:.5", "c3:1 g3:.5 c4:1 g3:.5", "a2:1 e3:.5 a3:1 e3:.5"
HCD = "c3:1 g3:.5 d3:1 a3:.5"
OPEN, CLOSED = [HD, HD, HD, HA], [HD, HD, HD, HCD]
B_OPEN, B_CLOSED = [HD, HD, HC, HA], [HD, HD, HC, HCD]


def bars(parts):
    return " | ".join(parts)


# Harp: the rocking fifth all the way, thinner in the dark middle.
harp.play("mf " + bars([HD] * 4), at=s.bar(1))
harp.play("mp " + bars(OPEN + CLOSED), at=s.bar(5))
harp.play("mp " + bars(B_OPEN + B_CLOSED), at=s.bar(13))
harp.play("mf " + bars([HD, HC, HD, HA]), at=s.bar(21))
harp.play("mf " + bars(["d3:1.5 a3:1.5", "d3:1.5 a3:1.5", "d3:1.5 a3:1.5", "a2:1.5 e3:1.5", "d3:1.5 a3:1.5", "c3:1.5 g3:1.5", "d3:1.5 a3:1.5", "d3:3"]), at=s.bar(25))
harp.play("mp " + bars(OPEN + CLOSED), at=s.bar(33))
harp.play("mp " + bars(B_OPEN + B_CLOSED), at=s.bar(41))
harp.play("mf " + bars([HD, HD, HD, "a2:1 e3:.5 a3:1.5"]), at=s.bar(49))

# Drone and bass.
viol.hold_note(s.bar(1), "d2", 12, "mf")
for first in (5, 9, 33, 37):
    viol.play("p d2:9_ a1:3" if first in (5, 33) else "p d2:9_ c2:1.5 d2:1.5", at=s.bar(first), shape="swell")
for first in (13, 17, 41, 45):
    viol.play("p d2:6_ c2:3 a1:3" if first in (13, 41) else "p d2:6_ c2:3 c2:1.5 d2:1.5", at=s.bar(first), shape="swell")
viol.play("mf d2:3_ c2:3 d2:3_ a1:3", at=s.bar(21), shape="swell")
viol.play("mf d2:9_ a1:3 d2:3_ c2:3 d2:6", at=s.bar(25), shape="swell")
viol.play("mf d2:9_ a1:3", at=s.bar(49), shape="swell")

# Drum: enters in the third bar, lilts under the tunes, only the low stroke in the middle.
LILT, STEP, LOW, FILL = "D:1 t:.5 D:1 t:.5", "D:1 t:.5 t:.5 D:.5 t:.5", "D:1.5 d:1.5", "D:.5 t:.5 t:.5 D:.5 D:.5 t:.5"
drum.play("mp " + bars([LOW, LILT]), at=s.bar(3))
drum.play("p " + bars([LILT, LILT, LILT, STEP] * 2), at=s.bar(5))
drum.play("p " + bars([LILT, STEP, LILT, STEP, LILT, STEP, LILT, FILL]), at=s.bar(13))
drum.play("mf " + bars([LILT, LILT, LILT, STEP]), at=s.bar(21))
drum.play("mp " + bars([LOW] * 7 + ["D:1.5 t:.5 t:.5 t:.5"]), at=s.bar(25))
drum.play("mp " + bars([LILT, STEP, LILT, STEP] * 2), at=s.bar(33))
drum.play("mp " + bars([LILT, STEP, LILT, STEP, LILT, STEP, LILT, FILL]), at=s.bar(41))
drum.play("mp " + bars([LILT, LILT, LOW, LOW]), at=s.bar(49))

# The tunes.
A_OPEN = "d4:1~ e4:.5 f4:1~ e4:.5 | d4:1~ c4:.5 d4:1.5 | f4:1~ g4:.5 a4:1~ g4:.5 | f4:.5~ e4:.5~ d4:.5 e4:1.5,"
A_CLOSED = "d4:1~ e4:.5 f4:1~ e4:.5 | d4:1~ c4:.5 d4:1.5 | f4:1~ g4:.5 a4:.5~ g4:.5~ f4:.5 | e4:1~ c4:.5 d4:1.5,"
B_OPEN_T = "a4:1~ b4:.5 c5:1~ b4:.5 | a4:1~ g4:.5 a4:1.5 | c5:1~ d5:.5 c5:.5~ b4:.5~ a4:.5 | g4:1~ f4:.5 e4:1.5,"
B_CLOSED_T = "a4:1~ b4:.5 c5:1~ b4:.5 | a4:1~ g4:.5 a4:1.5 | c5:1~ b4:.5 a4:.5~ g4:.5~ f4:.5 | e4:1~ c4:.5 d4:1.5,"
fid.play("mp " + A_OPEN + " | " + A_CLOSED, at=s.bar(5))
rec.play("mp " + B_OPEN_T + " | " + B_CLOSED_T, at=s.bar(13))
# Under the recorder the fiddle only drones on two open strings.
fid.play("p [d4,a4]:6_ | [d4,a4]:3 | [a3,a4]:3 | [d4,a4]:6_ | [d4,a4]:3 | [e4,a4]:1.5 [d4,a4]:1.5", at=s.bar(13), shape="swell")
# The dark middle: the bowed harp alone.
bow.play("mf d4:1.5 a3:1.5 | c4:1~ d4:.5 e4:1.5 | f4:1~ e4:.5 d4:1~ c4:.5 | d4:1.5 a3:1.5, | "
         "d4:1.5 f4:1.5 | e4:1~ d4:.5 c4:1.5 | d4:1~ e4:.5 f4:.5~ e4:.5~ c4:.5 | d4:3", at=s.bar(25))
# Together: the fiddle's tune with the recorder an octave above, then the second strain with the fiddle leading.
fid.play("mf " + A_OPEN + " | " + A_CLOSED, at=s.bar(33))
rec.play("mp " + A_OPEN + " | " + A_CLOSED, at=s.bar(33), shift=12)
fid.play("mf " + B_OPEN_T + " | " + B_CLOSED_T, at=s.bar(41))
rec.play("p a5:6_ | g5:3 a5:3 | a5:6_ | g5:3 e5:1.5 d5:1.5", at=s.bar(41), shape="swell")

if __name__ == "__main__":
    main(s)
