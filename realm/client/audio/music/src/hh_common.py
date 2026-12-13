"""Shared pieces of the Horde & Hearth soundtrack (the hh_*.py pieces in this folder, played by the consort).

THE HEARTH MOTIF is the one theme the set keeps coming back to, in D: a rising fourth (the call to the hearth), the
Phrygian E flat that leans on it, and a fall back to the dominant.  a4 d5 eb5 d5 | c5 bb4 a4
  title  the violin sings it over the lament ground, the bowed harp answers
  tower  the organ's two voices chase each other on it     edge   the violin tries it, far off, and breaks off
  boss   the fourth bent to a tritone                       death  it falls instead of rising; the hearth answers
"""
import re
import sys
from fractions import Fraction

from consort import Score  # noqa: F401  (the pieces import it from here)


def brise(low, a, b, c, unit=".5"):
    """A broken chord in the lute style, up and back: low a b c b a, each `unit` beats."""
    return " ".join("%s:%s" % (n, unit) for n in (low, a, b, c, b, a))


_NOTE_TOKEN = re.compile(r"^(\[[^\]]+\]|[a-g][#b]?\d|r)(?::([0-9./]+))?([~'_^!,]*)$")


def droned(text, note):
    """The drone string of a bowed harp: it sounds under the tune whenever the bow moves, so it takes the tune's
    bowing (a slur is one bow) and none of its notes. Every note of `text` becomes `note`."""
    out, dur, tied = [], Fraction(1), False
    for tok in text.split():
        m = _NOTE_TOKEN.match(tok)
        if not m:
            if tok not in ("|", "tr", "mo", "lm", "sl") and not tok.startswith("g:"):
                out.append(tok)  # loudness marks and hairpins
            continue
        if m.group(2):
            dur = Fraction(m.group(2)) if "/" in m.group(2) else Fraction(str(float(m.group(2))))
        if m.group(1) == "r":
            out.append(["r", dur])
        elif tied:
            out[-1][1] += dur
        else:
            out.append([note, dur])
        tied = "~" in m.group(3) and m.group(1) != "r"
    return " ".join(t if isinstance(t, str) else "%s:%d/%d" % (t[0], t[1].numerator, t[1].denominator) for t in out)


def main(score):
    """Renders the piece to the folder given on the command line (default out/); --clashes lists semitone rubs."""
    if "--clashes" in sys.argv:
        for row in score.clashes():
            print("bar %3d beat %.2f  %-22s %-22s %.2f beats" % row)
        return
    args = [a for a in sys.argv[1:] if not a.startswith("--")]
    score.write(args[0] if args else "out")
