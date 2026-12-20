# My part of RV-Beat - S20

**Name / ID:** Hamza Yaqoob / student ID to fill in. **Task:** S20 FPGA top, constraints, Vivado and board bring-up. **Student hours:** to be recorded by Hamza.

1. **What I built**

   Completed `fpga/fpga_top.sv` for the requested **Nexys A7-100T**, **xc7a100tcsg324-1**: supplied 100-to-25 MHz MMCM, asynchronous reset assertion and two-clock synchronous release, team SoC, LED bus and decimal BPM display. The wrapper exposes all eight anodes, with unused digits disabled. `fpga/nexys_a7_100t.xdc` constrains all 36 pins using Digilent's map; `fpga/build.tcl` builds and checks timing for this device.

2. **How I know it works**

   Vivado/XSim **2018.2**, actual S15/S16 firmware (550 instructions, ISA check passed; no prebuilt firmware):

   ```text
   fpga_top: PASS (30 UART samples; zero errors)
   s20_board: PASS (786458 checks)
   beat_periph: PASS (60436 checks, 19 beats)
   mov_int: PASS (12299 checks)
   S20 validation: PASS
   ```

   S20 checks the 40 ns clock period, reset before lock, asynchronous assertion, exactly two-edge release, simulated lock loss/recovery, LEDs and eight-anode display scanning at BPM 0, 7, 72 and 255. S12 checks the actual peripheral/pipeline with 3,000 golden samples and corner cases. Its result above was measured with the separate S12 submission applied locally; `-IncludeS12` enables that check after applying it.

   **Routed implementation:** all timing constraints met at **25 MHz**; **WNS +11.955 ns**, **WHS +0.037 ns**, TNS/THS 0, zero failing endpoints and zero unconstrained internal endpoints. Resources: **3,635 LUTs (5.73%)**, **1,836 registers (1.45%)**, **7 DSPs (2.92%)**, no block RAM. DRC: **0 errors**, **28 DSP pipelining advisory warnings** in existing team modules; no critical warnings. Bitstream: `fpga/build/rvbeat.bit` (**3,825,893 bytes**). Full timing/utilization/clock/I/O/DRC reports and routed checkpoint are in `fpga/build/`.

3. **The hardest integration issue and how it was found**

   The starter pack targets a Basys 3 with 236 pins; the requested Nexys uses CSG324 and eight display anodes. Confirming the board and checking Digilent's XDC avoided carrying over incorrect pin assignments. Vivado 2018.2 also exposed a `.Xil` directory issue when the working directory changed after reading constraints; the build now changes directory first. Simulated lock transitions are driven away from clock edges for deterministic reset checks.

4. **One thing to do earlier next time**

   Confirm the exact board and pin map, then run wrapper checks before the longer physical build.

5. **Handoff and known limits**

   Run `.\fpga\validate.ps1 -BuildBitstream`; see `fpga/README_S20.md`. The original Basys XDC is preserved and unused. Team RTL/firmware and their interfaces are unchanged; only the board wrapper has `an[7:0]`. **Physical board programming and USB serial/visible-display acceptance remain untested.**

   S12's testbench/note/historical mutation report from the supplied zip are published separately on `s12-peripheral-verification` with no PR. The S20 branch retains S6's unchanged `tb_mov_int.sv` from `origin/sanan-integrator-verification` (`f2c03d2`), as authorized for missing submissions. These are their authors' work. Main base: `605945c`; local branch: `s20-fpga-top`.

**Sources/tools:** project specification and supplied helpers; [Digilent master XDC](https://github.com/Digilent/digilent-xdc/blob/master/Nexys-A7-100T-Master.xdc); team submissions; Codex assistance for implementation and validation. Personal ID/hours remain for the student to fill accurately.
