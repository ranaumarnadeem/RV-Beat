#!/usr/bin/env python3
"""soc_report.py <log> [seconds] - prints a short summary of a run of tb_soc_beat (cycle counts, speed-up)."""
import re, sys
log = open(sys.argv[1]).read()
m = re.search(r'BOARD: END n=(\d+) beats=(\d+) bpm=(\d+) sw=(\d+) hw=(\d+) mism=(\d+)', log)
if m:
    n, beats, bpm, sw, hw, mism = map(int, m.groups())
    print('board summary: n=%d beats=%d bpm=%d  software %d cycles/sample, hardware %d cycles/sample, hardware/software mismatches %d' % (n, beats, bpm, sw, hw, mism))
    if hw: print('speed-up of the hardware pipeline: %.1fx   (at 25 MHz and 250 samples/s the CPU is busy %.2f %% of the time in software, %.3f %% with the hardware path)'
                 % (sw / hw, 100.0 * sw * 250 / 25e6, 100.0 * hw * 250 / 25e6))
if len(sys.argv) > 2: print('simulation time: %s s' % sys.argv[2])
