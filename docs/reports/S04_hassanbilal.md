# My part of RV-Beat  (one page)

Name / ID: Muhammad Hassan Bilal / S4    Task: S4 Derivative + square - verification    Hours spent (honest): 3

1. **What I built** (2 - 3 sentences, in your own words):
I wrote `tb/unit/tb_deriv_sq.sv`, the unit testbench for `deriv_sq`, which computes `d = (2*y[n] + y[n-1] - y[n-3] - 2*y[n-4]) >>> 3` and then `min(d*d, 16777215)`. It first runs the 3000 golden samples from `tb/vectors` and compares every output. Then it runs directed tests (saturation and its boundary, negative rounding, the impulse response, history moving only on `in_valid`, reset clearing the history, `out_valid` never appearing on its own) and 500 random samples checked against a small reference model inside the testbench.

2. **How I know it works** (which test, which result - paste the PASS line):
Against my own reference `deriv_sq` (written from SPEC.md, kept outside the repo in /tmp):
`deriv_sq: PASS (3538 checks)`
I then planted bugs in that reference to check that the testbench catches them:
- logical shift (`>>` instead of `>>>`): `deriv_sq: FAIL (1595 errors)`
- wrong tap (`h3` instead of `h4`): `deriv_sq: FAIL (2648 errors)`

Against S3's real `deriv_sq.sv` (merged from main), run with `sh tools/run_unit.sh deriv_sq`:
`deriv_sq: PASS (3538 checks)`
and the designers' smoke test `sh tools/run_smoke.sh deriv_sq`:
`deriv_sq smoke test: PASS (the first 100 samples match the golden model)`

3. **The hardest bug / problem and how I found it** (3 - 5 sentences):
My testbench cannot be trusted until I have seen it pass, but S3's module was not ready yet. I wrote my own small reference module straight from the formula in SPEC.md and ran the testbench against it to get a PASS. To prove the testbench really checks something, I then broke the reference on purpose (wrong shift type, wrong tap) and confirmed that it printed FAIL each time. I also had to understand that the arithmetic shift rounds down, so an input of -1 gives d = -1 and the output 1, not 0.

4. **One thing I would do differently next time:**
I would agree the interface and the exact timing of `out_valid` with the designer on day 1, and I would write the directed tests before the golden-vector test.

5. **What my partner / the next person needs to know about my file** (interfaces, assumptions, known limits):
- Run it from the project root: `sh tools/run_unit.sh deriv_sq` (it reads `tb/vectors/y1.hex` and `sq.hex` by relative path).
- It expects `out_valid` within 100 clocks of `in_valid`, and no `out_valid` while `in_valid` is 0.
- It assumes the spec formula: arithmetic shift (rounds down) and output clamped to 24'hFFFFFF.
- It writes `w.vcd` for GTKWave; do not commit that file.
- Limit: it tests only `deriv_sq` on its own, not the whole pipeline.

## Waveform figures (simulation of S3's real `deriv_sq.sv`)
- `docs/reports/S04_figures/s04_impulse.png`: a single input of 8 followed by zeros gives 4, 1, 0, 1, 4, 0, 0. This shows the five derivative taps (2, 1, 0, -1, -2) and the squaring.
- `docs/reports/S04_figures/s04_saturation.png`: inputs of +32767 and -32768 give d*d above 24 bits, so the output is clamped to 16777215 (24'hFFFFFF). The 16769025 after the +32767 sample is correct: the history still holds 32767, so d = 4095 and 4095 squared is 16769025.
- `docs/reports/S04_figures/s04_golden.png`: the first 20 real ECG samples from `tb/vectors/y1.hex` and the derivative-squared output. The output is largest where the signal changes fastest.
- The figures were drawn by a script from the simulated signal values, recorded every clock cycle.
