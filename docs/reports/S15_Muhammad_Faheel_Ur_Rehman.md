# My part of RV-Beat

Name / ID: Muhammad Faheel Ur Rehman / 462019    Task: S15 The detector in C (`fw/sw_pipeline.c`)    Hours spent: 7 h (+ demo day x h)

1. **What I built**
   The software copy of the beat detector: `stage_fir`, `stage_deriv_sq`, `stage_mov_int` and `stage_peak` in `fw/sw_pipeline.c`.
   For every sample, `sw_step()` runs the 31-tap filter, the slope and square, the 32-sample average and the adaptive-threshold peak detector, and must match `tools/ecg_model.py` bit for bit.
   It uses only integer `* + - >> &`: no divide, no `long long`.

2. **How I know it works**
   * `make -C fw` -> `ISA check OK: 436 instructions, all supported by the core`
   * `make -C fw host_test` -> `host_test: PASS (12903 checks)` (with a filled-in checker; S17 writes the real one)
   * Own comparison with the golden model on all three recordings and stress inputs (about 197,000 samples) -> `PASS (787881 value checks, 0 mismatching samples)`. 15 copies of my file with one planted bug each all FAIL.
   * Real RISC-V code on `tools/rvsim.py`: `END n=3000 beats=19 bpm=107 sw=436 hw=48 mism=0`

3. **The hardest bug / problem and how I found it**
   `>> 3` and `/ 8` are not the same for negative numbers: `>>` rounds down (like Python), `/` rounds towards zero. Example: -9 >> 3 = -2 but -9 / 8 = -1.
   In my test data about 68,000 samples had a negative FIR sum where the two differ, so the shifts must stay shifts.
   For the same reason `spk`, `npk`, `thr` must be signed: a big bump inside the 200 ms refractory time can push `npk` above `spk`.
   I found these cases by planting bugs in a copy of my file and checking the comparison caught every one.

4. **One thing I would do differently next time:**
   About 150 of the ~435 cycles per sample only move the FIR history. A circular buffer (move an index, not the data) would save most of that.

5. **What my partner / the next person needs to know about my file**
   * Interface unchanged: `sw_reset()`, `sw_step(x, &out)`. `out.integ` is 24 bit (up to 16777215): main.c must clamp it to 65535 for the packet.
   * `out.rr` is 0 on the first beat, and after more than 65535 samples (4.4 min) with no beat. Only update bpm when `rr > 0`.
   * Call `sw_reset()` together with `BEAT_CTRL = 1`, otherwise software and hardware disagree. Cost: about 435 cycles per sample (hardware about 48).

**Hours:** kick-off 1 h · reading 1 h · TODO 1-4 2.5 h · testing 1.5 h · RISC-V build 0.5 h · this note 0.5 h · demo day x h · **total 7 h + demo day**

**Sources:** `docs/SPEC.md`, `tools/ecg_model.py`, the TODO comments in `fw/sw_pipeline.c`, the RV-Beat manual, slides and video.
AI assistant (Claude, by Anthropic): used to write a first version of the four stages and the extra test scripts (`s15_tests/`), and to explain them. I checked every line and can explain it.
