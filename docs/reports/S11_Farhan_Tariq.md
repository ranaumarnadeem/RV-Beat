# My part of RV-Beat  (one page)

Name / ID: Farhan Tariq / 480608    Task: S11 Memory-mapped peripheral - design (`rtl/yours/beat_periph.sv`)    Hours spent: 8 h

1. **What I built**
   `beat_periph` is the memory-mapped interface through which the RISC-V core accesses the hardware beat detector. A store to `SAMPLE` is decoded into a one-clock `in_valid` pulse for `beat_pipe`,
   and a store of 1 to `CTRL` into the one-clock `clear` pulse. Loads from `STATUS`, `FILT`, `INTEG`, `RR` and `BEATS` return the results of the most recently completed sample.
   The flags `done` and `beat_flag` implement the handshake that the firmware polls: a new sample clears them, and the `out_valid` pulse of the pipeline sets them.

2. **How I know it works**
   `beat_pipe` (S9) and `tb_beat_periph` (S12) were not yet available in the repository, so `sh tools/run_unit.sh beat_periph` could not be run. The module was therefore verified with stand-in models kept outside the repository:
   * A directed test against a stub of `beat_pipe` with exactly known timing: `beat_periph directed test: PASS (306 checks)`. It covers reset values, a negative `FILT`, partial byte writes, `CTRL` written with 0, a clear and a reset during a sample in flight, unused addresses, and a new sample arriving in the same clock as `out_valid`.
   * The 3000 golden samples of `tb/vectors` applied over the bus, using `fir_bp` (S1), `peak_det` (S7) and stand-ins for `deriv_sq`, `mov_int` and `beat_pipe` (all passing `run_smoke.sh`), followed by a clear and a replay of 300 samples: `beat_periph golden test: PASS (19802 checks)`.
   * The complete SoC with the given core and the reference firmware (`fw/prebuilt`): `END n=3000 beats=19 bpm=107 sw=436 hw=48 mism=0` and `RESULT: ALL PASS`.
   * Twelve single-fault variants of the module, including the four named on the task slide, were all detected by these tests. `verilator --lint-only -Wall` reports no warning for `beat_periph.sv`.

3. **The hardest bug / problem and how I found it**
   The skeleton selects a register by `addr[4:2]` alone, so the seven registers would repeat every 32 bytes (`0x5000_0024` would read back `STATUS`), whereas the specification requires every other address in the region to read 0. The decode therefore also requires `addr[27:5] = 0`. `addr[1:0]` is deliberately not decoded, so that `lb` and `lh` loads still work.
   A second problem is a tie: if a new `SAMPLE` write coincides with the `out_valid` of the previous sample, setting `done` would assign the old result to the new sample. The new sample is given priority, so `done` remains 0. The specification does not define this case.

4. **One thing I would do differently next time:**
   Agree with S12 at an early stage on the cases that the specification leaves open, such as the same-clock tie described above, so that the design and the testbench do not diverge.

5. **What my partner / the next person needs to know about my file**
   * S12: the register map is exactly section 3 of `docs/SPEC.md`. The addresses `0x5000_001C`, `0x5000_0020` and repeated addresses such as `0x5000_0024` read 0. A write takes effect only if `wstrb[0] = 1`; `CTRL` additionally requires `wdata[0] = 1`.
   * `rdata` depends on `addr` only. Reads have no side effects, so `re` is not used. `FILT` and `INTEG` remain readable until the next sample completes.
   * S13: `beat_periph` must receive `wstrb` and `re` only when `addr[31:28] = 5` (TODO 1 of `soc_top`). The core is single-cycle, so one store produces exactly one `in_valid` pulse.
   * Known limit: the specification requires at least 64 clocks between samples. A sample written while `fir_bp` is still busy is ignored; in simulation, two samples 10 clocks apart give one result and 40 clocks apart give two. The firmware avoids this by waiting for `done`.

**Hours:** kick-off, specification, slides and register map 2 h · design 1.5 h · own tests and full-system run 3 h · reviewing every line 1 h · this note 0.5 h · total 8 h (+ demo day)
