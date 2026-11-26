#!/usr/bin/env python3
"""ecg_signals.py - make ECG test signals (needs numpy; scipy only for design_fir / the optional real-ECG download).
Used by make_vectors.py (test vectors) and by the PC application (signal sources).  All signals are 250 Hz, signed 16-bit 'counts' (1 mV = 1000 counts)."""
import numpy as np

FS = 250


def design_fir(fs=FS, f1=5.0, f2=15.0, n=31, q=12):
    """How the 31 FIR coefficients in ecg_model.FIR were made (windowed-sinc band-pass, zero DC gain, gain 1 at 10 Hz)."""
    m = (n - 1) // 2; k = np.arange(n) - m
    lp = lambda fc: 2 * fc / fs * np.sinc(2 * fc / fs * k)
    h = (lp(f2) - lp(f1)) * np.hamming(n); h -= h.mean()
    w = 2 * np.pi * 10 / fs
    h /= abs(sum(h[i] * np.exp(-1j * w * i) for i in range(n)))
    return [int(v) for v in np.round(h * (1 << q))]


def synth_ecg(seconds, hr=72.0, seed=1, noise_mv=0.02, wander_mv=0.15, mains_mv=0.04, mains_hz=50.0, hr_var=0.04, fs=FS):
    """Synthetic ECG: P, Q, R, S, T waves as Gaussians + baseline wander + 50 Hz mains + white noise.
    Returns (samples as int list, list of true R-peak sample indices)."""
    rng = np.random.default_rng(seed)
    n = int(seconds * fs); t = np.arange(n) / fs
    x = np.zeros(n); beats = []; tb = 0.45
    while tb < seconds - 0.4:
        beats.append(tb)
        tb += max(0.45, 60.0 / hr * (1 + hr_var * rng.standard_normal()))
    waves = [(-0.20, 0.12, 0.025), (-0.035, -0.12, 0.010), (0.0, 1.0, 0.012), (0.035, -0.22, 0.012), (0.28, 0.30, 0.050)]
    for tb in beats:
        for c, a, w in waves:
            x += a * np.exp(-0.5 * ((t - (tb + c)) / w) ** 2)
    x += wander_mv * np.sin(2 * np.pi * 0.33 * t + 1.0) + mains_mv * np.sin(2 * np.pi * mains_hz * t)
    x += noise_mv * rng.standard_normal(n)
    return [int(v) for v in np.clip(np.round(x * 1000), -32768, 32767)], [int(round(b * fs)) for b in beats]


def real_ecg(start_s=0.0, seconds=30.0, fs=FS):
    """A piece of a REAL ECG: MIT-BIH Arrhythmia Database record 208 (PhysioNet, ODC-By licence), resampled from 360 Hz to 250 Hz.
    Needs scipy + pooch + internet the first time (scipy.datasets.electrocardiogram). The pack already contains ready-made CSV files."""
    from scipy.datasets import electrocardiogram
    from scipy.signal import resample_poly
    e = electrocardiogram()                                    # 360 Hz, in mV
    y = resample_poly(e, 25, 36)                               # -> 250 Hz
    a = int(start_s * fs); b = a + int(seconds * fs)
    seg = y[a:b] - np.median(y[a:b])
    return [int(v) for v in np.clip(np.round(seg * 1000), -32768, 32767)]


def detections_vs_truth(beat_flags, truth, lo=5, hi=70):
    """Compare detector output with the true R-peak positions. A detection 'belongs' to a true beat when it comes lo..hi samples after the R peak
    (the filter and the integrator delay the signal by about 30 samples). Returns (true_pos, false_pos, missed)."""
    det = [i for i, b in enumerate(beat_flags) if b]
    used = set(); tp = 0
    for r in truth:
        hit = [d for d in det if r + lo <= d <= r + hi and d not in used]
        if hit: tp += 1; used.add(hit[0])
    return tp, len(det) - len(used), len(truth) - tp


if __name__ == '__main__':
    print(design_fir())
