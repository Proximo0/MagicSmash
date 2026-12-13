#!/usr/bin/env python3
"""Measures the shipped soundtrack (../hh_*.ogg): every file is there, at its loudness, under the peak ceiling,
long enough, and a looping track has no step where its end meets its start. Needs ffmpeg, numpy and scipy; not the
instrument recordings. Prints failures, then one line: MUSIC_CHECK ok|FAIL ...   (--table lists every file)"""
import os
import subprocess
import sys
import tempfile

import numpy as np

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, HERE)
from consort import mix, wav  # noqa: E402

# file: (target LUFS, shortest length in seconds, loops)
TRACKS = {"hh_title": (-16.0, 60.0, True), "hh_town": (-16.0, 60.0, True), "hh_field": (-16.0, 60.0, True),
          "hh_wood": (-16.0, 60.0, True), "hh_marsh": (-16.0, 60.0, True), "hh_peaks": (-16.0, 60.0, True),
          "hh_tower": (-16.0, 60.0, True), "hh_edge": (-16.0, 60.0, True), "hh_boss": (-15.0, 45.0, True),
          "hh_death": (-16.0, 6.0, False)}
PEAK_DB = -1.0     # nothing may come nearer to full scale than this once decoded
LUFS_SLACK = 0.5


def decoded(path):
    with tempfile.TemporaryDirectory() as tmp:
        out = os.path.join(tmp, "d.wav")
        subprocess.run(["ffmpeg", "-v", "error", "-y", "-i", path, "-c:a", "pcm_f32le", out], check=True)
        return wav.read(out)


def main():
    bad, rows, total = [], [], 0
    for name, (target, least, loop) in TRACKS.items():
        path = os.path.join(HERE, "..", name + ".ogg")
        if not os.path.exists(path):
            bad.append("%s.ogg is missing" % name)
            continue
        total += os.path.getsize(path)
        x, sr = decoded(path)
        x = x.astype(np.float64)
        secs = len(x) / sr
        loud = mix.lufs(np.concatenate([x, x]) if loop else x)
        peak = 20 * np.log10(np.abs(x).max() + 1e-12)
        steps = np.abs(np.diff(x, axis=0)).max(axis=1)
        seam, usual = float(np.abs(x[0] - x[-1]).max()), float(np.percentile(steps, 99.9))
        rows.append("%-9s %6.1f s  %6.1f LUFS  peak %5.1f dB  %5.0f kB%s" % (name, secs, loud, peak, os.path.getsize(path) / 1024,
                                                                             "  seam %.3f (steps inside reach %.3f)" % (seam, usual) if loop else ""))
        if sr != 44100 or x.shape[1] != 2:
            bad.append("%s is not 44.1 kHz stereo" % name)
        if abs(loud - target) > LUFS_SLACK:
            bad.append("%s is at %.1f LUFS, not %.1f" % (name, loud, target))
        if peak > PEAK_DB:
            bad.append("%s peaks at %.1f dB" % (name, peak))
        if secs < least:
            bad.append("%s is only %.1f s long" % (name, secs))
        if loop and seam > 2.0 * usual:
            bad.append("%s steps %.3f where it loops (steps inside reach %.3f)" % (name, seam, usual))
    if "--table" in sys.argv:
        print("\n".join(rows))
    for line in bad:
        print(line)
    print("MUSIC_CHECK %s tracks=%d problems=%d mb=%.1f" % ("FAIL" if bad else "ok", len(rows), len(bad), total / 1e6))
    return 1 if bad else 0


if __name__ == "__main__":
    sys.exit(main())
