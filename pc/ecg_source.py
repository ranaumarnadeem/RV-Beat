"""ecg_source.py - where the ECG samples come from.  GIVEN: you do not need to change this file.
An ECG recording is a list of integers ('counts', 1000 counts = 1 mV) at 250 samples per second."""
import os, sys
HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, os.path.join(HERE, '..', 'tools'))
import ecg_model

FS = 250
NAMED = {                                                   # short names for the recordings in pc/data
    'synthetic': 'ecg_synthetic_72bpm_60s.csv',             # 60 s synthetic ECG, 72 beats per minute
    'sweep':     'ecg_synthetic_sweep_55_to_110bpm_60s.csv',# 60 s synthetic ECG, heart rate rising from 55 to 110 and falling again
    'real':      'ecg_mitbih208_real_30s.csv',              # 30 s of a REAL ECG (MIT-BIH record 208)
}

def load(name):
    """name = 'synthetic' | 'sweep' | 'real' | path of a csv file (one integer per line, header line allowed). Returns a list of ints."""
    path = os.path.join(HERE, 'data', NAMED[name]) if name in NAMED else name
    vals = []
    for line in open(path):
        line = line.strip()
        try: vals.append(int(line))
        except ValueError: pass                              # header line
    return vals

def golden(n=None):
    """The golden test samples of the unit tests (tb/vectors/x.hex): returns (samples, expected results dict)."""
    vec = os.path.join(HERE, '..', 'tb', 'vectors')
    xs = ecg_model.read_hex(os.path.join(vec, 'x.hex'), 16, True)
    xs = xs[:n] if n else xs
    return xs, ecg_model.run(xs)
