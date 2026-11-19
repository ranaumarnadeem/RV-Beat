#!/usr/bin/env python3
"""smoke_check.py <module> <printout> - compares the printout of tb/smoke/smoke_<module>.sv with the golden model (tools/ecg_model.py)."""
import os, sys
here = os.path.dirname(os.path.abspath(__file__)); sys.path.insert(0, here)
import ecg_model as m
mod, log = sys.argv[1], sys.argv[2]
xs = m.read_hex(os.path.join(here, '..', 'tb', 'vectors', 'x.hex'), 16, True)
r = m.run(xs)
gold = {   # per module: (names of the printed values, golden values per sample)
  'fir_bp':    (['out_data'],                     lambda i: [r['filt'][i]]),
  'deriv_sq':  (['out_data'],                     lambda i: [r['sq'][i]]),
  'mov_int':   (['out_data'],                     lambda i: [r['mw'][i]]),
  'peak_det':  (['beat', 'rr'],                   lambda i: [r['beat'][i], r['rr'][i]]),
  'beat_pipe': (['filt', 'integ', 'beat', 'rr'],  lambda i: [r['filt'][i], r['mw'][i], r['beat'][i], r['rr'][i]]),
}[mod]
names, fn = gold
rows = {}
for line in open(log):
    p = line.split()
    if len(p) >= 2 and p[0] == 'S': rows[int(p[1])] = p[2:]
if not rows: print('%s smoke test: NO OUTPUT - does the testbench compile and run? (see the messages above)' % mod); sys.exit(1)
bad = 0; shown = 0
for i in sorted(rows):
    want = [str(v) for v in fn(i)]; got = rows[i]
    if got != want:
        bad += 1
        if shown < 3:
            shown += 1
            if got and got[0] == 'TIMEOUT': print('  sample %d: out_valid never came (within 100 clocks)' % i)
            else: print('  sample %d: your %s = %s,  golden = %s' % (i, ', '.join(names), ' '.join(got), ' '.join(want)))
if bad: print('%s smoke test: FAIL (%d of %d samples differ; first problems shown above)' % (mod, bad, len(rows))); sys.exit(1)
print('%s smoke test: PASS (the first %d samples match the golden model)' % (mod, len(rows)))
