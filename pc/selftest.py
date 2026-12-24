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
    try:
        board = link.BoardLink(args.port); board.reset()
    except Exception as e:                                          # wrong port, no cable, board not programmed
        print('selftest: FAIL (no board on port %s: %s)' % (args.port, e)); return 1
    errors = 0; checks = 0; rr_list = []

    def expected_bpm(i):                                            # the heart rate the firmware must report after sample i
        if ref['beat'][i] and ref['rr'][i] > 0: rr_list.append(ref['rr'][i])
        return ecg_model.bpm_from_rr(rr_list)

    def report(msg):                                                # print only the first 5 wrong packets (the reason for stopping is always printed)
        if errors <= 5: print('  ' + msg)

    # ---- Test 1: golden samples - check EVERY answer packet ----
    first = []                                                      # packets of the first 100 samples, for test 2
    for i in range(n):
        want_bpm = expected_bpm(i)                                  # exactly once per sample (it remembers the RR intervals)
        try:
            p = board.process(xs[i])
        except Exception as e:                                      # timeout or bad header: the board is not answering properly
            missing = n - i                                         # this sample and all later ones got no answer:
            checks += missing; errors += missing                    # count each of them as a failed check, then stop
            print('  sample %d: no valid packet (%s: %s) - stopping, %d samples unanswered' % (i, type(e).__name__, e, missing)); break
        want = (ref['filt'][i], min(ref['mw'][i], 65535), ref['beat'][i], 0, want_bpm)
        got  = (p.filt, p.integ, p.beat, p.mismatch, p.bpm)
        checks += 1
        if got != want:
            errors += 1; report('sample %d: got (filt, integ, beat, mismatch, bpm) = %s, expected %s' % (i, got, want))
        if i < 100: first.append(got)

    # ---- Test 2: the summary line, then reset and replay the first 100 samples ----
    try:
        s = board.finish(); checks += 1
        print('  board summary:', ' '.join('%s=%s' % kv for kv in s.items()))
        if s.get('n') != n or s.get('mism') != 0:
            errors += 1; report('summary: n=%s (expected %d), mism=%s (expected 0)' % (s.get('n'), n, s.get('mism')))
        board.reset()
        for i in range(len(first)):
            p = board.process(xs[i]); checks += 1
            got = (p.filt, p.integ, p.beat, p.mismatch, p.bpm)
            if got != first[i]:
                errors += 1; report('after reset, sample %d: got %s, first run gave %s' % (i, got, first[i]))
    except Exception as e:
        checks += 1; errors += 1; print('  test 2: %s: %s' % (type(e).__name__, e))

    board.close()
    if errors == 0 and checks >= n: print('selftest: PASS (%d checks)' % checks); return 0
    if checks < n:                  print('selftest: INCOMPLETE (%d checks, expected at least %d)' % (checks, n)); return 1
    print('selftest: FAIL (%d errors)' % errors); return 1

if __name__ == '__main__':
    sys.exit(main())
