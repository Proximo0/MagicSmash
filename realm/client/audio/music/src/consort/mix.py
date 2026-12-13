"""The room the consort plays in and the finished recording: a stone hall's reverberation, loudness measured the
broadcast way (ITU-R BS.1770), a ceiling for the peaks, and a loop whose end runs into its start."""
import numpy as np
from scipy import ndimage, signal

from .samples import SR


def make_ir(seed=7, rt=(3.0, 2.4, 1.2), predelay=0.02, early=0.35, lowcut=120.0):
    """A hall's impulse response [n, 2]: a few early reflections off near walls, then a dense tail that dies at
    its own speed in each band (`rt`: seconds to fall 60 dB at 125 Hz, 1 kHz and 8 kHz). Unit energy a channel,
    so a send of 0.3 puts the hall about 10 dB under the player."""
    rng = np.random.default_rng([seed, 9173])
    n = int((max(rt) * 1.2 + predelay + 0.15) * SR)
    t = np.arange(n) / SR
    f = np.fft.rfftfreq(n, 1.0 / SR)
    edges = [0.0, 180.0, 360.0, 720.0, 1440.0, 2880.0, 5760.0, 11520.0, SR / 2.0 + 1.0]
    late = np.zeros((n, 2))
    for ch in range(2):
        spec = np.fft.rfft(rng.standard_normal(n))
        for lo, hi in zip(edges[:-1], edges[1:]):
            mid = np.sqrt(max(lo, 90.0) * min(hi, 16000.0))
            secs = float(np.interp(np.log2(mid), np.log2([125.0, 1000.0, 8000.0]), rt))
            band = np.fft.irfft(spec * ((f >= lo) & (f < hi)), n)
            late[:, ch] += band * np.exp(-6.9078 * t / secs)
    late *= (1.0 - np.exp(-t / 0.03))[:, None]
    late /= np.sqrt((late ** 2).sum(axis=0))[None, :]
    first = np.zeros((n, 2))
    for _ in range(12):
        d = rng.uniform(0.006, 0.08)
        a = rng.uniform(0.5, 1.0) * 0.02 / (d + 0.02) * rng.choice([-1.0, 1.0])
        side = rng.uniform(0.15, 0.85)
        first[int(d * SR), 0] += a * np.sqrt(1.0 - side)
        first[int(d * SR), 1] += a * np.sqrt(side)
    first = ndimage.uniform_filter1d(first, size=5, axis=0)
    first /= np.sqrt((first ** 2).sum(axis=0))[None, :] + 1e-12
    ir = late * np.sqrt(1.0 - early ** 2) + first * early
    ir = signal.sosfilt(signal.butter(2, lowcut, "highpass", fs=SR, output="sos"), ir, axis=0)
    ir /= np.sqrt((ir ** 2).sum(axis=0))[None, :]
    shift = int(predelay * SR)
    return np.concatenate([np.zeros((shift, 2)), ir])[:n].astype(np.float32)


def reverb(x, ir, loop):
    """`x` in the hall. For a loop the tail of the end is already sounding at the start (the hall never falls silent)."""
    src = np.concatenate([x, x]) if loop else np.concatenate([x, np.zeros((len(ir), 2), x.dtype)])
    out = np.stack([signal.fftconvolve(src[:, c], ir[:, c]) for c in range(2)], axis=1)
    return out[len(x):2 * len(x)] if loop else out[:len(src)]


def twice(fn, x, loop):
    """Runs a filter with memory over a loop as it will be heard: once round to warm up, then the kept pass."""
    if not loop:
        return fn(x)
    return fn(np.concatenate([x, x]))[len(x):]


def tone(x, bands, loop):
    """Tone controls: each band is ("hs" | "ls" | "peak", Hz, dB[, Q]): a high shelf, a low shelf or a bell.
    The close microphones of the sample libraries are brighter than a seat in the hall; a high shelf sets the
    player back to where a listener would sit."""
    y = x
    for band in bands:
        kind, f0, db = band[0], float(band[1]), float(band[2])
        q = float(band[3]) if len(band) > 3 else 0.7071
        a = 10 ** (db / 40.0)
        w = 2 * np.pi * f0 / SR
        cw, alpha = np.cos(w), np.sin(w) / (2 * q)
        if kind == "peak":
            b, den = [1 + alpha * a, -2 * cw, 1 - alpha * a], [1 + alpha / a, -2 * cw, 1 - alpha / a]
        else:
            sign = 1.0 if kind == "hs" else -1.0
            root = 2 * np.sqrt(a) * alpha
            b = [a * ((a + 1) + sign * (a - 1) * cw + root), -sign * 2 * a * ((a - 1) + sign * (a + 1) * cw), a * ((a + 1) + sign * (a - 1) * cw - root)]
            den = [(a + 1) - sign * (a - 1) * cw + root, sign * 2 * ((a - 1) - sign * (a + 1) * cw), (a + 1) - sign * (a - 1) * cw - root]
        coef_b, coef_a = np.array(b) / den[0], np.array(den) / den[0]
        y = twice(lambda v: signal.lfilter(coef_b, coef_a, v, axis=0), y, loop)
    return y


def _k_weight(x):
    out = x
    for f0, gain_db, q, shelf in ((1681.974450955533, 3.999843853973347, 0.7071752369554196, True), (38.13547087602444, 0.0, 0.5003270373238773, False)):
        k = np.tan(np.pi * f0 / SR)
        a0 = 1.0 + k / q + k * k
        if shelf:
            vh = 10 ** (gain_db / 20.0)
            vb = vh ** 0.4996667741545416
            b = [(vh + vb * k / q + k * k) / a0, 2.0 * (k * k - vh) / a0, (vh - vb * k / q + k * k) / a0]
        else:
            b = [1.0, -2.0, 1.0]
        out = signal.lfilter(b, [1.0, 2.0 * (k * k - 1.0) / a0, (1.0 - k / q + k * k) / a0], out, axis=0)
    return out


def lufs(x):
    """Integrated loudness of stereo `x` (BS.1770-4: K weighting, 400 ms blocks, the two gates)."""
    y = _k_weight(np.asarray(x, np.float64))
    block, hop = int(0.4 * SR), int(0.1 * SR)
    if len(y) < block:
        return -70.0
    csum = np.concatenate([np.zeros((1, 2)), np.cumsum(y ** 2, axis=0)])
    starts = np.arange(0, len(y) - block + 1, hop)
    power = ((csum[starts + block] - csum[starts]) / block).sum(axis=1)
    loud = -0.691 + 10 * np.log10(power + 1e-20)
    keep = power[loud > -70.0]
    if len(keep) == 0:
        return -70.0
    gate = -0.691 + 10 * np.log10(keep.mean()) - 10.0
    keep = power[(loud > -70.0) & (loud > gate)]
    return float(-0.691 + 10 * np.log10(keep.mean())) if len(keep) else -70.0


def limit(x, ceiling_db=-1.5, hold=0.03, loop=False):
    """Holds every peak under the ceiling: the gain dips just before a peak and comes back just after. In a loop
    a peak at the very start is seen coming from the end."""
    ceil = 10 ** (ceiling_db / 20.0)
    peak = np.abs(x).max(axis=1)
    need = np.minimum(1.0, ceil / np.maximum(peak, 1e-9))
    k = int(hold * SR) | 1
    edge = "wrap" if loop else "nearest"
    gain = ndimage.uniform_filter1d(ndimage.minimum_filter1d(need, size=2 * k + 1, mode=edge), size=k, mode=edge)
    return x * gain[:, None]


def master(x, target=-16.0, ceiling_db=-1.5, loop=True, dark=None):
    """The finished recording: rumble under 28 Hz removed, an optional gentle cut of the top (`dark`: the corner in
    Hz), brought to the target loudness, peaks held under the ceiling. Returns (audio, facts)."""
    sos = signal.butter(2, 28.0, "highpass", fs=SR, output="sos")
    y = twice(lambda v: signal.sosfilt(sos, v, axis=0), np.asarray(x, np.float64), loop)
    if dark:
        shelf = signal.butter(1, dark, "lowpass", fs=SR, output="sos")
        y = 0.55 * y + 0.45 * twice(lambda v: signal.sosfilt(shelf, v, axis=0), y, loop)
    before = lufs(np.concatenate([y, y]) if loop else y)
    y = y * 10 ** ((target - before) / 20.0)
    raw_peak = float(np.abs(y).max())
    y = limit(y, ceiling_db, loop=loop)
    after = lufs(np.concatenate([y, y]) if loop else y)
    facts = {"lufs": round(after, 2), "peak_db": round(float(20 * np.log10(np.abs(y).max() + 1e-12)), 2),
             "limited_db": round(float(20 * np.log10(max(raw_peak / 10 ** (ceiling_db / 20.0), 1.0))), 2)}
    return y.astype(np.float32), facts
