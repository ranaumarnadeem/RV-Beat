# My part of RV-Beat  (one page)

Name / ID: Rana Umar Nadeem / 465669    Task: S2 FIR band-pass filter - verification    Hours spent: 3

1. **What I built**:
   The unit testbench `tb/unit/tb_fir_bp.sv` for S1's FIR band-pass filter (`rtl/yours/fir_bp.sv`). It first checks all
   3000 golden samples (`tb/vectors/x.hex` -> `y1.hex`), then runs directed tests for what the ECG data never exercises: speed (answer within
   40 clocks), exactly one `out_valid` pulse per sample, the impulse response tap by tap, positive and negative saturation, and a reset in
   the middle of a calculation.

2. **How I know it works** :
   - On S1's module: `fir_bp: PASS (3047 checks)`
     (`sh tools/run_unit.sh fir_bp`)
   - Against 4 broken copies of S1's module (no negative saturation, `>>` instead of `>>>`, only 30 taps, answer 20 clocks too late):
     `RESULT: 4 of 4 broken copies caught` - each one prints `fir_bp: FAIL`.
   - The golden test alone caught only 2 of the 4: the saturation test and the speed test are what catch the other two.

3. **The hardest bug / problem and how I found it** (3 - 5 sentences):
   The test scripts (`tools/run_unit.sh`, `tools/status.sh` and the GitHub check) only read `rtl/yours/` and `tb/unit/`, but S1's module
   first arrived in a per-student folder. So the green check on S1's pull request had never compiled her module at all: it passed because it never ran.
   I noticed it because the PR added `rtl/SafaShahzad/fir_bp.sv` while `run_unit.sh` compiles `rtl/yours/fir_bp.sv` (still the empty skeleton).
   We moved her module to `rtl/yours/fir_bp.sv` and my testbench to `tb/unit/tb_fir_bp.sv`, so the scripts, the GitHub check and the SoC build use them.
   The second lesson: a testbench can pass on good data and still be weak - the ECG recording never saturates and the golden test never
   looks at timing, so two broken designs passed until I added directed tests for them.

4. **One thing I would do differently next time:**
   Make the broken copies first and aim each directed test at one of them, so the mutation result shows at once which test is still missing.

5. **What my partner / the next person needs to know about my file** (interfaces, assumptions, known limits):
   - Run it from the project root (it reads `tb/vectors/*.hex` by relative path). DUT ports exactly as in `docs/SPEC.md`; reset is `rst_n` (active low).
   - Failure messages name the check: 0 - 2999 = golden sample number, 10000 + j = impulse output j, 20000 / 20001 = positive / negative
     saturation, 30000 / 30001 = reset test; speed and pulse-count failures say so by name.
   - Assumptions: one sample at a time, the next sample 3 clocks after the answer (`send_sample(x, 3)`); answer within 40 clocks.
     S1's module answers after 32 clocks.
   - For S9 (`beat_pipe`): S1's `fir_bp` passes every test above. This is a unit test only - the stage-to-stage timing is checked in `beat_pipe`.
