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
    errors = 0; checks = 0; rr_list = []
    try: board = link.BoardLink(args.port); board.reset()
    except Exception as e: print('selftest: FAIL (no board on port %s: %s)' % (args.port, e)); return 1

    def problem(text):                                              # count one error, print only the first 5
        nonlocal errors; errors += 1
        if errors <= 5: print('  ' + text)

    def expected_bpm(i):                                            # the heart rate the firmware must report after sample i
        if ref['beat'][i] and ref['rr'][i] > 0: rr_list.append(ref['rr'][i])
        return ecg_model.bpm_from_rr(rr_list)

    want = [link.Packet(ref['filt'][i], min(ref['mw'][i], 65535), ref['beat'][i], 0, expected_bpm(i)) for i in range(n)]

    def send(count, name):                                          # send the first 'count' samples and compare every answer packet
        nonlocal checks
        for i in range(count):
            checks += 1; got = board.process(xs[i])
            if got != want[i]: problem('%s, sample %d: received %s, expected %s' % (name, i, got, want[i]))

    try:
        # Test 1 - golden samples
        send(n, 'test 1')
        # Test 2 - summary line, then reset: the first samples must give the same packets again
        s = board.finish(); checks += 1
        if s['n'] != n or s['mism'] != 0: problem('summary: received n=%d mism=%d, expected n=%d mism=0' % (s['n'], s['mism'], n))
        board.reset(); send(min(n, 100), 'test 2 (after reset)')
    except Exception as e:                                          # timeout, bad header, cable pulled out: no point in going on
        errors += 1; print('  stopped at check %d: %s: %s' % (checks, type(e).__name__, e))

    board.close()
    if errors: print('selftest: FAIL (%d errors)' % errors); return 1
    print('selftest: PASS (%d checks)' % checks); return 0

if __name__ == '__main__':
    sys.exit(main())
