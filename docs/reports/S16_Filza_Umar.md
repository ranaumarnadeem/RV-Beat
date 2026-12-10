# My part of RV-Beat

Name / ID: Filza Umar / 4644    Task: S16 The firmware main loop (`fw/main.c`)    Hours spent (honest): 12 h

1. **What I built**
   The firmware main loop in `fw/main.c`. For every ECG sample the PC sends (`0xA6, lo, hi`) it runs the beat detector twice, once in software with S15's `sw_step()` and once in hardware through the `BEAT_SAMPLE` / `BEAT_STATUS` registers, and times both with the cycle counter.
   It then compares the two answers, updates the heart rate (average of the last 4 RR intervals, `bpm = 15000 / avg`, using `udiv()` because the core has no divide) and sends the 7-byte packet `0xA5, filt, integ, flags, bpm` back to the PC.

2. **How I know it works**
   After S15's `sw_pipeline.c` was merged into `main` (commit `cd5e8de`), I merged it into my branch and re-ran everything:
   * `make -C fw` -> `ISA check OK: 621 instructions, all supported by the core` (2484 bytes of code, well under 8 KB)
   * `python3 tools/rvsim.py 300` -> `0 wrong packets`, `END n=300 beats=3 bpm=255 sw=436 hw=48 mism=0`
   * `python3 tools/rvsim.py 1200` -> `0 wrong packets`, `END n=1200 beats=8 bpm=69 sw=435 hw=48 mism=0` (same line as the SPEC example)
   * `python3 tools/rvsim.py 3000` -> `0 wrong packets`, `END n=3000 beats=19 bpm=107 sw=436 hw=48 mism=0`
   * Before S15's file arrived, rvsim showed 297 wrong packets, all only because of the mismatch flag (bit1). With S15's detector the software and hardware now agree on every sample (`mism=0`).

3. **The hardest bug / problem and how I found it**
   Comparing the RR value every sample gave false mismatches: `BEAT_RR` keeps the RR of the *last* beat, but S15's `out.rr` is 0 on samples without a beat. I found it by reading SPEC §3 again: `BEAT_RR` is only updated on a beat. The fix is to compare `rr` only when there is a beat. A second trap was `bpm=255` after 300 samples: it looked like a bug, but the first two RRs are 59 and 56 samples (the detector is still learning), so 15000/57 = 263 is correctly clamped to 255. At 1200 samples it settles at 69.

4. **One thing I would do differently next time:**
   Agree on a shared test (for example a short `rvsim` run) with S15 on day 1, so the HW/SW compare could be checked earlier instead of waiting for their file.

5. **What my partner / the next person needs to know about my file**
   * Protocol: one sample in, exactly 7 bytes out (lock-step). `0xE0` prints the `END ...` line, `0xE1` resets software (`sw_reset()`) and hardware (`BEAT_CTRL = 1`) together.
   * `flags` bit0 = beat, bit1 = HW/SW mismatch (must stay 0). `integ` is clamped to 65535 in the packet. `bpm` is 0 until two beats are known, and only RR > 0 goes into the average (the first beat has RR 0).
   * Uses only `* + - >> &` and `udiv()`: no `/`, `%` or `long long`.
   * Still open: `sh tools/run_soc.sh 300` reports `INCOMPLETE TESTBENCH` because the SoC RTL (S1 to S13) and the checker (S14) are not finished yet; S13/S14 can use my firmware as soon as they are.

**Hours:** reading the spec and headers 2.5 h · writing the 4 TODOs 3 h · debugging the HW/SW compare 2 h · rvsim testing against the reference 2 h · integrating and re-testing with S15's file 1 h · this note 1.5 h · **total 12 h**

**Sources:** `docs/SPEC.md`, `fw/beat_regs.h`, `fw/sw_pipeline.h`, the TODO comments in `fw/main.c`, S15's note, the RV-Beat manual.
AI assistant (Claude, by Anthropic): used to explain the skeleton and help write and test the TODOs. I checked every line and can explain it.
