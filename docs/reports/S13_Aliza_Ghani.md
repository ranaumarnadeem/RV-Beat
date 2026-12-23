# My part of RV-Beat  (one page)

Name / ID: Aliza Ghani / 466817    Task: S13 SoC integration + integration captain (`rtl/yours/soc_top.sv`)    Hours spent: 2 h

1. **What I built**
   `soc_top` is the top level of the SoC: it connects the RISC-V core, the instruction and data memories, the UART, the ordinary peripherals (`soc_periph`) and our beat detector (`beat_periph`) on one data bus.
   I instantiated `beat_periph` (u_beat), gated the byte strobes and read enables so that each device only reacts to its own address range (addr[31:28] = 1 data memory, 5 beat detector, anything else soc_periph), and extended the read-data multiplexer so the processor gets the answer of the selected device.

2. **How I know it works**
   Full-system simulation with the reference firmware, the whole SoC running in Icarus Verilog while the testbench (S14) plays the PC:
   `PREBUILT=1 sh tools/run_soc.sh 300` -> `SOC TB: checked 300 samples: 300 match the golden model, 0 differ; beats 3` and `RESULT: ALL PASS`.
   The board summary reports software 436 cycles per sample, hardware 48 cycles per sample (9.1x faster) and 0 hardware/software mismatches.

3. **The hardest bug / problem and how I found it**
   My file compiled as soon as the three TODOs were done, but the first system run printed `INCOMPLETE TESTBENCH (only 0 of 300 samples were checked)`. I first suspected my wiring, then found that the checking part of `tb_soc_beat.sv` (S14) was still empty and that `beat_pipe` (S9) and `mov_int` (S5) were not merged yet, so nothing could be checked. After those parts were merged the same command printed ALL PASS without any change to my file.
   Setting up the tools (WSL, GitHub login with `gh auth login`, Icarus Verilog, a branch and a pull request) also took more time than the Verilog itself.

4. **One thing I would do differently next time:**
   Set up the tools and run `sh tools/status.sh` in the first days, and agree a date with my partner (S14) for running the system test together, so missing pieces show up earlier.

5. **What my partner / the next person needs to know about my file**
   * Ports and instance names are exactly as in `docs/SPEC.md` (u_core, u_imem, u_dmem, u_periph, u_beat, u_tx, u_rx).
   * dmem gets wstrb only when dmem_sel; beat_periph gets wstrb and re only when beat_sel; soc_periph only when neither is selected.
   * Read mux order: dmem first, then beat_periph, otherwise soc_periph. Reads are combinational (same clock).
   * S20: `CLKS_PER_BIT` goes to both UARTs, and `IMEM_INIT` / `DMEM_INIT` to the memories, so fpga_top can set the baud rate and firmware image.
