"""dashboard.py - RV-Beat live dashboard: streams an ECG recording to the board, shows the filtered ECG, the integrator, the detected beats and the heart rate.

   python3 pc/dashboard.py --port fake                              (pretend board, works anywhere)
   python3 pc/dashboard.py --port iss --source real                 (the REAL firmware on the RISC-V simulator)
   python3 pc/dashboard.py --port COM5 --source sweep --speed 1     (the FPGA board; /dev/ttyUSB1 on Linux)
   python3 pc/dashboard.py --port iss --seconds 12 --speed 0 --save dashboard.png     (no window: compute as fast as possible, save the picture)
Needs:  pip install numpy matplotlib pyserial
"""
import argparse, os, sys, time
from collections import deque
HERE = os.path.dirname(os.path.abspath(__file__)); sys.path.insert(0, HERE)
import ecg_source, link

FS = 250                    # samples per second
WINDOW = 4 * FS             # the plots show the last 4 seconds
REFRESH_EVERY = 25          # redraw the picture every 25 samples (10 pictures per second)

def main():
    ap = argparse.ArgumentParser(description='RV-Beat live dashboard')
    ap.add_argument('--port', default='fake', help="'fake', 'iss' or a serial port such as COM5 or /dev/ttyUSB1")
    ap.add_argument('--source', default='synthetic', help="'synthetic', 'sweep', 'real' or the path of a csv file")
    ap.add_argument('--seconds', type=float, default=30, help='how many seconds of the recording to stream')
    ap.add_argument('--speed', type=float, default=1.0, help='1 = real time (250 samples/s), 4 = four times faster, 0 = as fast as possible')
    ap.add_argument('--save', help='save the final picture to this png file and do not open a window')
    args = ap.parse_args()

    import matplotlib
    if args.save: matplotlib.use('Agg')
    import matplotlib.pyplot as plt

    samples = ecg_source.load(args.source)[: int(args.seconds * FS)]
    board = link.BoardLink(args.port); board.reset()

    # ---------------- the picture (GIVEN) ----------------
    fig = plt.figure(figsize=(12, 6.2)); fig.canvas.manager.set_window_title('RV-Beat - RISC-V SoC with hardware beat detector') if not args.save else None
    gs = fig.add_gridspec(2, 3, width_ratios=[2.2, 2.2, 1.2], hspace=0.35, wspace=0.25)
    ax1 = fig.add_subplot(gs[0, :2]); ax2 = fig.add_subplot(gs[1, :2]); axt = fig.add_subplot(gs[:, 2]); axt.axis('off')
    t = [i / FS for i in range(-WINDOW + 1, 1)]                      # time axis of the window (seconds, 0 = now)
    raw_buf   = deque([0] * WINDOW, maxlen=WINDOW)                   # raw ECG (what the PC sent)
    filt_buf  = deque([0] * WINDOW, maxlen=WINDOW)                   # filtered ECG (what the HARDWARE FIR returned)
    integ_buf = deque([0] * WINDOW, maxlen=WINDOW)                   # integrator output (hardware)
    beat_ages = []                                                   # for every beat: how many samples ago it was found
    (line_raw,)   = ax1.plot(t, list(raw_buf),  color='0.75', lw=1.0, label='raw ECG (sent by the PC)')
    (line_filt,)  = ax1.plot(t, list(filt_buf), color='tab:blue', lw=1.4, label='filtered by the hardware FIR')
    (line_integ,) = ax2.plot(t, list(integ_buf), color='tab:green', lw=1.4, label='integrator output')
    ax1.set_title('ECG'); ax2.set_title('Moving-window integrator (the peak detector looks for the humps)'); ax2.set_xlabel('seconds')
    ax1.legend(loc='upper left', fontsize=8); ax1.set_ylabel('counts'); ax2.set_ylabel('counts')
    txt_bpm    = axt.text(0.5, 0.80, '--', ha='center', va='center', fontsize=56, fontweight='bold', color='tab:red')
    axt.text(0.5, 0.64, 'beats per minute', ha='center', fontsize=11)
    txt_status = axt.text(0.5, 0.48, '', ha='center', va='center', fontsize=12)
    txt_info   = axt.text(0.5, 0.22, '', ha='center', va='center', fontsize=10, family='monospace')
    beat_lines1, beat_lines2 = [], []
    if not args.save: plt.ion(); plt.show(block=False)

    n_beats = 0; bpm = 0; mismatches = 0; t0 = time.time()
    for i, x in enumerate(samples):
        p = board.process(x)                                         # send one sample, get the 7-byte answer (GIVEN)

        # TODO 1: update the buffers
        #   Append x to raw_buf, p.filt to filt_buf and p.integ to integ_buf.   If p.beat: n_beats += 1 and beat_ages.append(0).
        #   Every beat gets one sample older with every new sample: beat_ages = [a + 1 for a in beat_ages] (do it BEFORE appending the new beat),
        #   and beats older than WINDOW samples are dropped.   bpm = p.bpm;  if p.mismatch: mismatches += 1.

        if i % REFRESH_EVERY == 0 or i == len(samples) - 1:
            # TODO 2: redraw the picture
            #   line_raw.set_ydata(list(raw_buf)), line_filt.set_ydata(...), line_integ.set_ydata(...);  rescale both axes (ax.relim(); ax.autoscale_view(scalex=False)).
            #   Remove the old beat markers (for ln in beat_lines1 + beat_lines2: ln.remove()) and draw a new red vertical line  ax.axvline(-age / FS, color='tab:red', alpha=0.6)
            #   in BOTH plots for every age in beat_ages.   txt_bpm.set_text(str(bpm) if bpm else '--').
            #   txt_status: 'hardware = software  OK' (green) when mismatches == 0, else 'MISMATCH!' (red).   txt_info: samples, beats, mismatches.
            if not args.save: plt.pause(0.001)

        # TODO 3: pace the stream
        #   In real time one sample must leave every 1/250 s.  With --speed S (S > 0) the sample i is due at  t0 + i / (FS * S)  seconds:
        #   if that moment has not come yet, time.sleep() for the difference.  With --speed 0 do not wait at all.

    summary = board.finish(); board.close()
    # TODO 4: final summary
    #   Add to txt_info (or a new text) the numbers from the summary dict: software cycles per sample (summary['sw']), hardware cycles per sample (summary['hw']),
    #   and the speed-up summary['sw'] / summary['hw'] with one decimal.  Print the summary also on the console.
    if args.save: fig.savefig(args.save, dpi=110, bbox_inches='tight'); print('saved', args.save)
    else:
        plt.ioff(); print('done - close the window to quit'); plt.show()

if __name__ == '__main__':
    main()
