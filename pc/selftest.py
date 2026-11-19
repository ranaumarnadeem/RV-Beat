"""selftest.py - acceptance test of a board (or of the fake board / the simulator), seen from the PC.
It sends the golden test samples (tb/vectors/x.hex) and checks EVERY answer packet against the golden results of tools/ecg_model.py.

   python3 pc/selftest.py --port fake            the pretend board
   python3 pc/selftest.py --port iss             the real firmware on the RISC-V simulator
   python3 pc/selftest.py --port COM5 --n 1000   the real FPGA board (use /dev/ttyUSB1 on Linux)
Prints 'selftest: PASS' or 'selftest: FAIL ...' and returns exit code 0 / 1 - so scripts can use it."""
import argparse, os, sys
HERE = os.path.dirname(os.path.abspath(__file__)); sys.path.insert(0, HERE)
import ecg_source, link
sys.path.insert(0, os.path.join(HERE, '..', 'tools'))
import ecg_model

def main():
    ap = argparse.ArgumentParser(description='RV-Beat board self-test')
    ap.add_argument('--port', default='fake'); ap.add_argument('--n', type=int, default=600, help='number of golden samples to send (max 3000)')
    args = ap.parse_args()
    xs, ref = ecg_source.golden(args.n); n = len(xs)
    board = link.BoardLink(args.port); board.reset()
    errors = 0; checks = 0; rr_list = []

    def expected_bpm(i):                                            # the heart rate the firmware must report after sample i
        if ref['beat'][i] and ref['rr'][i] > 0: rr_list.append(ref['rr'][i])
        return ecg_model.bpm_from_rr(rr_list)

    # TODO 1: Test 1 - golden samples
    #   For every sample i: p = board.process(xs[i]).  Compare: p.filt == ref['filt'][i];  p.integ == min(ref['mw'][i], 65535);  p.beat == ref['beat'][i];
    #   p.mismatch == 0;  p.bpm == expected_bpm(i)  (call expected_bpm(i) exactly once per sample).  Count every sample in 'checks',
    #   every wrong one in 'errors', and print the first 5 problems (sample number, what was received, what was expected).
    #   If board.process raises an exception (timeout / bad header) count an error, print it and stop the loop.

    # TODO 2: Test 2 - summary line and reset
    #   s = board.finish()  ->  s['n'] must equal n and s['mism'] must be 0.   Then board.reset() and send the first 100 samples AGAIN:
    #   the packets must be identical to the first run (use ref['filt'], ref['beat'] of those samples). Count errors as above.

    board.close()
    if errors == 0 and checks >= n: print('selftest: PASS (%d checks)' % checks); return 0
    if checks < n:                  print('selftest: INCOMPLETE (%d checks, expected at least %d)' % (checks, n)); return 1
    print('selftest: FAIL (%d errors)' % errors); return 1

if __name__ == '__main__':
    sys.exit(main())
