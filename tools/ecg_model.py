#!/usr/bin/env python3
"""
ecg_model.py  -  RV-Beat GOLDEN MODEL  (the executable specification of the beat detector)

Every hardware module (SystemVerilog) and the software version (C) must give EXACTLY the same numbers as this file,
bit for bit.  Only the Python standard library is needed.

Pipeline for ONE new ECG sample x[n]  (250 samples per second, signed 16-bit):

   x --> [1 FIR band-pass 31 taps] --> y --> [2 derivative + square] --> sq --> [3 moving average of 32] --> mw --> [4 peak detector] --> beat, rr

Try it:   python3 tools/ecg_model.py fir 12      (first 12 inputs and outputs of the FIR stage)
          python3 tools/ecg_model.py peak 400    (stages: fir deriv mov peak pipe)
"""
import sys, os

FS         = 250          # samples per second
NTAPS      = 31
FIR_SHIFT  = 12           # coefficients are Q12: real value = integer / 4096
REFRACT    = 50           # samples (= 200 ms) during which no second beat is accepted
SPK_INIT   = 200          # initial "signal peak" estimate
NPK_INIT   = 0            # initial "noise peak" estimate

# 31 band-pass coefficients (5 - 15 Hz at 250 Hz, Hamming window, zero DC gain, gain 1.0 at 10 Hz), Q12 integers.
# (designed by tools/ecg_signals.py: design_fir();  the same numbers are in rtl/include/fir_coeffs.svh and fw/fir_taps.h)
FIR = [-97, -104, -117, -136, -157, -175, -181, -168, -129, -62, 28, 133, 239, 329, 390, 412,
       390, 329, 239, 133, 28, -62, -129, -168, -181, -175, -157, -136, -117, -104, -97]


def sat16(v):
    """limit to the signed 16-bit range"""
    return 32767 if v > 32767 else (-32768 if v < -32768 else v)


class Pipeline:
    """The complete beat detector, one call of step() per ECG sample."""

    def __init__(self, refract=REFRACT, spk_init=SPK_INIT, npk_init=NPK_INIT):
        self.refract, self.spk_init, self.npk_init = refract, spk_init, npk_init
        self.reset()

    def reset(self):
        self.hist = [0] * NTAPS            # hist[k] = x[n-k]
        self.yh   = [0] * 4                # yh[0] = y[n-1] ... yh[3] = y[n-4]
        self.win  = [0] * 32               # the last 32 values of sq (circular)
        self.idx  = 0
        self.sum  = 0
        self.prev1 = 0                     # mw[n-1]
        self.prev2 = 0                     # mw[n-2]
        self.spk  = self.spk_init
        self.npk  = self.npk_init
        self.since = 65535                 # samples since the last beat (65535 = "no beat yet")

    # ---- the four stages, each usable alone (the unit tests use the same arithmetic) ----
    def fir(self, x):
        self.hist = [x] + self.hist[:-1]
        acc = sum(c * v for c, v in zip(FIR, self.hist))
        return sat16(acc >> FIR_SHIFT)                         # >> on a negative Python int is an arithmetic shift

    def deriv_sq(self, y):
        d = (2 * y + self.yh[0] - self.yh[2] - 2 * self.yh[3]) >> 3
        self.yh = [y] + self.yh[:3]
        return min(d * d, 0xFFFFFF)

    def mov_int(self, sq):
        self.sum += sq - self.win[self.idx]
        self.win[self.idx] = sq
        self.idx = (self.idx + 1) & 31
        return self.sum >> 5

    def peak_det(self, mw):
        since_n = 65535 if self.since == 65535 else self.since + 1
        thr = self.npk + ((self.spk - self.npk) >> 2)
        beat, rr = 0, 0
        is_peak = (self.prev1 > self.prev2) and (self.prev1 >= mw)
        if is_peak:
            if self.prev1 > thr and since_n >= self.refract:
                beat = 1
                rr = 0 if since_n == 65535 else since_n
                self.spk += (self.prev1 - self.spk) >> 3
                self.since = 0
            else:
                self.npk += (self.prev1 - self.npk) >> 3
                self.since = since_n
        else:
            self.since = since_n
        self.prev2, self.prev1 = self.prev1, mw
        return beat, rr

    def step(self, x):
        y  = self.fir(x)
        sq = self.deriv_sq(y)
        mw = self.mov_int(sq)
        beat, rr = self.peak_det(mw)
        return dict(filt=y, sq=sq, mw=mw, beat=beat, rr=rr)


def run(xs, **kw):
    """Run the whole pipeline over a list of samples. Returns dict of lists: filt, sq, mw, beat, rr."""
    p = Pipeline(**kw)
    out = dict(filt=[], sq=[], mw=[], beat=[], rr=[])
    for x in xs:
        r = p.step(x)
        for k in out: out[k].append(r[k])
    return out


def bpm_from_rr(rr_list):
    """Heart rate in beats per minute from the last (up to) 4 RR intervals (in samples) - same arithmetic as the firmware."""
    last = rr_list[-4:]
    if not last: return 0
    avg = sum(last) // len(last)
    return min(255, 15000 // avg) if avg else 0


def read_hex(path, width_bits=16, signed=False):
    vals = []
    for line in open(path):
        line = line.strip()
        if not line: continue
        v = int(line, 16)
        if signed and v >= 1 << (width_bits - 1): v -= 1 << width_bits
        vals.append(v)
    return vals


if __name__ == '__main__':
    here = os.path.dirname(os.path.abspath(__file__))
    vec = os.path.join(here, '..', 'tb', 'vectors')
    stage = sys.argv[1] if len(sys.argv) > 1 else 'pipe'
    n = int(sys.argv[2]) if len(sys.argv) > 2 else 20
    xs = read_hex(os.path.join(vec, 'x.hex'), 16, True)
    r = run(xs)
    if stage == 'fir':
        print(' n      x[n]  ->  y[n] (fir_bp output)');  rows = [(i, xs[i], r['filt'][i]) for i in range(n)]
    elif stage == 'deriv':
        print(' n      y[n]  ->  sq[n] (deriv_sq output)'); rows = [(i, r['filt'][i], r['sq'][i]) for i in range(n)]
    elif stage == 'mov':
        print(' n     sq[n]  ->  mw[n] (mov_int output)');  rows = [(i, r['sq'][i], r['mw'][i]) for i in range(n)]
    elif stage == 'peak':
        print(' n     mw[n]  ->  beat  rr (peak_det output)'); rows = [(i, r['mw'][i], '%d    %d' % (r['beat'][i], r['rr'][i])) for i in range(n)]
    else:
        print(' n      x[n]  ->  filt   integ   beat  rr');   rows = [(i, xs[i], '%6d %7d   %d   %d' % (r['filt'][i], r['mw'][i], r['beat'][i], r['rr'][i])) for i in range(n)]
    for row in rows: print('%4d %9s  ->  %s' % (row[0], row[1], row[2]))
