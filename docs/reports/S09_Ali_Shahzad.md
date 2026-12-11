# My part of RV-Beat  (one page)

Name / ID: Ali Shahzad / 479722    Task: S9 Pipeline integration (`rtl/yours/beat_pipe.sv`) + latency diagram    Hours spent (honest): 4.5 h (2 h design, 2.5 h timing diagram) + fixed hours

1. **What I built**
   `beat_pipe` chains the four detector stages: `fir_bp -> deriv_sq -> mov_int -> peak_det` (instances `u_fir`, `u_der`, `u_mov`, `u_pk`). Each stage's `out_valid`/`out_data` drives the next stage's `in_valid`/`in_data`, and `peak_det`'s `out_valid` is the `out_valid` of the whole chain.
   The stages finish at different clocks, so `filt` is captured when `fir_bp` finishes and `integ` when `mov_int` finishes; both hold until the next sample. All four stages get `rst_n & ~clear`, so a one-clock `clear` resets the chain and zeroes `filt` and `integ`.

2. **How I know it works**
   * `sh tools/run_smoke.sh beat_pipe`: `beat_pipe smoke test: PASS (the first 400 samples match the golden model)`
   * Joint run with S10, `sh tools/run_unit.sh beat_pipe` with `tb_beat_pipe.sv` from branch `qasim-s10`: `beat_pipe: PASS (3600 checks)`
   * XSim (Vivado 2018.2) at 25 MHz, 96 golden samples 64 clocks apart:
     `GOLDEN 96 samples, 2 beats, 0 mismatches: PASS`
     `LATENCY clocks after in_valid: fir_bp 32  deriv_sq 33  mov_int 34  peak_det/out_valid 35  (fir_bp busy 31 clocks)`
     `DROP test, 2nd sample 10 clocks after the 1st: fir_bp produced 1 output(s) -> 2nd sample dropped`

   **Latency diagram:** Vivado 2018.2 XSim waveform screenshots, golden sample 91 (a beat, rr = 59):
   `docs/reports/S09_figures/beat_pipe_timing.png`: marker on `in_valid` at 233,300 ns, cursor on `out_valid` at 234,700 ns, Vivado ruler 1,400 ns = 35 clocks; the next sample enters 64 clocks later.
   `docs/reports/S09_figures/beat_pipe_stages.png`: `f_valid` 234,580 ns (+32), `d_valid` 234,620 ns (+33), `m_valid` 234,660 ns (+34), `out_valid` 234,700 ns (+35).
   `docs/reports/S09_figures/beat_pipe_timing_diagram.png`: timing diagram drawn from the same XSim waveform, with the stage latencies, the 31 busy clocks of `fir_bp` and the 29-clock idle margin marked.
   1. A sample needs 35 clocks from `in_valid` to `out_valid`: `fir_bp` 32 (1 clock to load the sample, then 31 MAC clocks; the last one also registers the result), then one clock each for `deriv_sq`, `mov_int` and `peak_det`.
   2. `fir_bp` has one multiplier and ignores `in_valid` while busy, so a sample sent within its 31 busy clocks is lost (the 10-clock test above drops it).
   3. 64 clocks between samples cover the 35-clock pipeline with 29 clocks of margin, enough for `beat_periph` and the firmware to read `filt`, `integ`, `beat`, `rr` before the next sample.
   4. At 250 samples/s and 25 MHz there are 25 000 000 / 250 = 100 000 clocks per sample.
   5. The pipeline works for 35 of them: busy 0.035 % of the time, idle 99.965 %.

3. **The hardest bug / problem and how I found it**
   The outputs of `beat_pipe` are valid at different times: `beat` and `rr` only in the `out_valid` clock (`peak_det` clears them every clock), `filt` and `integ` until the next sample. The first version of my timing testbench read `beat` a few clocks after `out_valid` and saw 0 at both beat samples, although the XSim waveform showed the beat pulse at +35. The waveform showed the read was simply too late; latching `beat`/`rr` on `out_valid` fixed it. The same timing is the reason `filt` and `integ` need their own capture registers inside `beat_pipe`.

4. **One thing I would do differently next time:**
   I should not have waited for the other stage owners (S1-S7) to upload their modules before starting. The task card says a missing stage can be replaced by the instructor's reference version, which plugs in unchanged, so I could have written and tested `beat_pipe` against the reference modules earlier and then swapped in the team's modules as they arrived.

5. **What my partner / the next person needs to know about my file**
   * S10: latency is fixed at 35 clocks; `filt` changes at +32 and `integ` at +34, both hold until the next sample; `beat`/`rr` are only valid while `out_valid = 1`.
   * S11: samples must be at least 64 clocks apart (wait for `done`). A sample sent while `fir_bp` is busy is dropped, not queued.
   * Ports and instance names are exactly as in `docs/SPEC.md`.
   * `rtl/yours/mov_int.sv` is **Sohaib's (S5) design, not mine**. He has no git access, so I pushed it on his behalf in the S9 pull request; `main` still has the empty template, and `beat_pipe` cannot pass on `main` without it. I did not change his code. It passes `sh tools/run_smoke.sh mov_int` and S6's testbench (`mov_int: PASS (12299 checks)`).
