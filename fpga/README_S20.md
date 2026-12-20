# S20 - Nexys A7-100T FPGA handoff

Target: **Digilent Nexys A7-100T**, Artix-7 **xc7a100tcsg324-1**. This board was explicitly selected for S20; the starter pack describes a Basys 3.

## Files and board connections

- `fpga_top.sv`: 100 MHz input, supplied MMCM producing 25 MHz, asynchronous reset assertion and two-clock synchronous release, complete SoC and display wiring.
- `nexys_a7_100t.xdc`: all 36 top-level I/O pins, 10 ns input-clock constraint and external asynchronous I/O exceptions. Internal logic and synchronizer stages remain timed.
- `build.tcl`: builds for `xc7a100tcsg324-1`, using only the Nexys XDC; writes utilization, timing, clocks, I/O, DRC, a routed checkpoint and the bitstream. Negative setup/hold slack stops bitstream generation.
- `validate.ps1`: Windows firmware build and XSim checks for the FPGA top, board wiring and imported S6 testbench; optional `-BuildBitstream` runs Vivado afterward. `-IncludeS12` also runs S12 when its separate submission has been applied.
- `sim_models/tb_s20_board.sv`: reset, lock-loss/recovery, clock period and eight-anode display checks. Only add it and `xilinx_stubs.sv` to simulation, never synthesis.

| Port | Nexys pin(s) / behavior |
| --- | --- |
| `clk100` | E3, onboard 100 MHz oscillator |
| `btnC` | N17, active-high centre button; resets the SoC |
| `RsRx` | C4, USB bridge TX to FPGA input |
| `RsTx` | D4, FPGA output to USB bridge RX |
| `led[7:0]` | Firmware BPM, binary |
| `led[15]` | Firmware heartbeat indicator |
| `seg[6:0]`, `dp` | Active-low seven-segment cathodes; decimal point off |
| `an[7:0]` | Eight active-low anodes; BPM on right three digits, remaining digits blank |

Pins were checked against [Digilent's Nexys A7-100T master XDC](https://github.com/Digilent/digilent-xdc/blob/master/Nexys-A7-100T-Master.xdc). UART master-XDC names are from the USB bridge perspective: `UART_TXD_IN` maps to **RsRx**, `UART_RXD_OUT` to **RsTx**.

The wrapper's `an` port is **8 bits** for this board. All seven team modules keep their original ports. The supplied `tb/soc/tb_fpga_top.sv` connects only the lower four anodes; XSim can warn about that width, while `tb_s20_board` checks all eight. The original `basys3.xdc` remains the unmodified starter template; do not add it to the Nexys project.

## Reproduce on Windows

From the repository root in PowerShell:

```powershell
.\fpga\validate.ps1
.\fpga\validate.ps1 -BuildBitstream
```

Defaults match the tools found on this computer: Vivado 2018.2 under `C:\Xilinx\Vivado\2018.2\bin` and the RISC-V toolchain under `$env:USERPROFILE\.platformio\packages\toolchain-riscv\bin`. Override them when needed:

```powershell
.\fpga\validate.ps1 -VivadoBin 'C:\Xilinx\Vivado\2018.2\bin' -RiscvBin 'C:\path\to\riscv\bin' -BuildBitstream
```

The installed GCC 8 toolchain does not recognize `rv32i_zmmul`. The script uses `rv32im` and then **checks every emitted instruction** using the project's `tools/check_isa.py`; unsupported DIV/REM/MULH instructions fail validation. Firmware sources are unchanged. The build uses the actual S15/S16 team firmware, not `fw/prebuilt`.

With a current RISC-V toolchain on Linux, the supplied firmware command is still `make -C fw`. Once `fw/imem.hex` and `fw/dmem.hex` exist, build directly with:

```text
vivado -mode batch -source fpga/build.tcl
```

Generated firmware, simulation logs and FPGA outputs are ignored by Git. Results are under `fpga/build/`; the bitstream is `rvbeat.bit`. Open `rvbeat_routed.dcp` in Vivado to inspect the routed design.

## Team submissions and branch separation

Main at clone: `605945c`. All seven design modules were already implemented on main, so no other student's design was rewritten.

- **S12 (separate branch)**: `s12-peripheral-verification` contains `tb/unit/tb_beat_periph.sv`, `docs/reports/S12_AbdullahSajid.md` and `docs/reports/S12_mutation_report.txt`, imported from the supplied zip without source changes (Git normalizes text line endings). These files are excluded from the S20 PR. Its peripheral test passed during combined local validation; after applying S12, run `.\fpga\validate.ps1 -IncludeS12`. The supplied mutation report is historical, not a new mutation run.
- **S6**: `tb/unit/tb_mov_int.sv` was imported unchanged from `origin/sanan-integrator-verification` (`f2c03d2`), replacing the empty main-branch template. Only that file was restored from the branch, so newer main-branch work was retained.

## Board bring-up

The physical board has not been programmed or tested during this work. After reviewing the measured results in `docs/reports/S20_Hamza_Yaqoob.md`, connect and power the Nexys A7 through its programming/UART USB connector. From the repository root, the supplied `fpga/program.tcl` can load `fpga/build/rvbeat.bit` through Vivado Hardware Manager.

Press the **centre** button to reset. The display shows dashes until BPM is known. At **115200 baud, 8N1, no flow control**, send `0xE1` and expect `RESET` plus newline. Use `python pc/selftest.py --port COM5` with the actual COM port for board acceptance, then `python pc/dashboard.py --port COM5` for the demo. The PC link must send one sample and wait for its reply before sending the next.
