# RV-Beat - Group 3 student guide

The rules and commands the team worked with during the course. For what the project is and how to run it, see the [README](../README.md).

**RV-Beat** is an ECG heartbeat monitor built on an FPGA: a PC streams an ECG recording over a USB cable, a RISC-V processor receives it, a **hardware beat detector
(that your team writes)** finds the heartbeats, the firmware (also written by your team) reports the heart rate, and a PC dashboard plots everything live.
20 students build it together in 4 weeks, each with a budget of **at most 12 hours**. Read the **Student Manual** (given by your instructor) for the
timeline and for your personal task card. This file is the quick reference the team used.

## 1. First 15 minutes
```
git clone https://github.com/ranaumarnadeem/cao-g3.git
cd cao-g3
sh tools/check_setup.sh          # shows which tools are missing and how to install them
sh tools/status.sh               # runs every test; at the beginning most lines say FAIL / INCOMPLETE - that is normal
```
Windows users: use WSL (Ubuntu) - everything here is tested on Linux. Run every command from the **project root** (the folder with `README.md`).

## 2. Folder map
```
cao-g3/
  README.md                    what the project is and how to run it
  setup.sh, Makefile           one-step install (Ubuntu / WSL) and shortcuts for the commands below
  docs/STUDENT_GUIDE.md        this file
  docs/SPEC.md                 THE reference sheet: memory map, registers, serial protocol, the algorithm, the fixed ports of all modules
  docs/reports/TEMPLATE.md     the 1-page note every student hands in
  rtl/
    given/                     the processor and the ordinary peripherals (core, memories, UART ...). Finished and tested: do NOT edit
    include/                   fir_coeffs.svh (the 31 filter coefficients), rvd_defs.svh. Do NOT edit
    yours/                     THE 7 MODULES THE STUDENTS WRITE  (S1,S3,S5,S7,S9,S11,S13 - one file each, with TODO comments)
  tb/
    unit/                      the 6 unit testbenches (S2,S4,S6,S8,S10,S12 write them - TODO comments)
    smoke/                     tiny checks for DESIGNERS: "does my module match the golden model on the first samples?"  (given)
    soc/                       tb_soc_beat.sv (S14 writes the checking part) and tb_fpga_top.sv (given): the whole system in simulation
    vectors/                   the golden test data (x.hex = input, y1/sq/mw/beat/rr.hex = expected results) made by tools/ecg_model.py
  fw/                          firmware in C: sw_pipeline.c (S15), main.c (S16), host_test.c (S17); Makefile, startup, linker script given
    prebuilt/                  a ready-made reference firmware image: use ONLY to unblock yourself (PREBUILT=1), never hand it in as your own work
  pc/                          PC software in Python: link.py (S18), dashboard.py (S19), selftest.py (S17); ecg_source.py, fake_board.py given; data/ = ECG recordings
  fpga/                        fpga_top.sv + basys3.xdc (S20); clk_gen.sv, seg7_bpm.sv, build.tcl, program.tcl, sim_models/ given
  tools/                       scripts and the golden model (ecg_model.py)
```

## 3. The commands you will use
| What | Command (from the project root) |
|------|--------------------------------|
| *Designer:* does my module match the golden model? | `sh tools/run_smoke.sh fir_bp`   (also: deriv_sq, mov_int, peak_det, beat_pipe) |
| *Designer / Verifier:* module + testbench together | `sh tools/run_unit.sh fir_bp`   (also deriv_sq, mov_int, peak_det, beat_pipe, beat_periph) |
| Look at the golden numbers of a stage | `python3 tools/ecg_model.py fir 20`   (also deriv, mov, peak, pipe) |
| Everything at a glance | `sh tools/status.sh`     (`sh tools/status.sh rtl tb full` adds the slow system tests) |
| Build the firmware | `make -C fw`           (test only the C pipeline on the PC: `make -C fw host_test`) |
| Whole SoC in simulation with firmware | `sh tools/run_soc.sh 300`   (add `PREBUILT=1` in front to use the reference firmware) |
| FPGA top level in simulation | `sh tools/run_top.sh` |
| PC software without a board | `python3 pc/dashboard.py --port fake`   or   `--port iss` (the real firmware on a RISC-V simulator) |
| PC acceptance test of a board | `python3 pc/selftest.py --port COM5`   (`/dev/ttyUSB1` on Linux; `fake` and `iss` also work) |
| Look at waveforms | add `$dumpfile("w.vcd"); $dumpvars;` to your testbench, run it, open `w.vcd` in `gtkwave` |

**PC dashboard (S19), no board needed** ([screenshot](figures/s19_dashboard.png)):
```
python -m pip install -r pc/requirements-dashboard.txt          # once; needs Python 3.10 or newer
python pc/dashboard.py --port fake --source sweep --seconds 60
```
On Windows you can also double-click `START_DASHBOARD.bat` after the install.

## 4. Rules of the game
1. **Ports are fixed.** Never rename, reorder, resize or add a port of any module (they are listed in `docs/SPEC.md`). Everybody's work must plug together without discussion.
2. **Edit only your own file(s).** If you find a bug in somebody else's part, tell them (and the instructor) - do not "fix" it silently.
3. **Designers and verifiers work blind:** the designer writes the module from the specification, the verifier writes the testbench from the specification. Only when both are ready do you
   run them together. Disagreements are settled by the specification and the golden model (`tools/ecg_model.py`) - a bug can be on either side.
4. **Every test must pass honestly.** A testbench that prints PASS without checking anything is worthless - the instructor will run mutants (modules with hidden bugs) against your testbench.
5. **Time budget: at most 12 hours in total.** If you are stuck for more than 45 minutes, ask. Tell your partner / the instructor early if you will miss your deadline: the instructor has a fallback for every module.
6. **Hand-in:** your file(s) + the 1-page note `docs/reports/TEMPLATE.md` (copy it to `docs/reports/Sxx_yourname.md`) at the deadline on your task card.
7. AI tools: you may use them to understand things; you must be able to explain every line you hand in. Verification students: a test you cannot explain does not count.

**How to hand in (pull request)** - example for S12:
```
git switch main
git pull
git switch -c s12-yourname                          # your own branch: task number + name
# write your file, run its test (section 3) until it says PASS, then:
git add tb/unit/tb_beat_periph.sv docs/reports/S12_yourname.md      # only your own files, not "git add ."
git commit -m "S12: peripheral testbench"
git push -u origin s12-yourname
```
Then open the repo on GitHub, click **Compare & pull request** (base: `main`), fill in the template and paste your PASS line.
Commit with an email that is on your GitHub account (`git config user.email`), otherwise the work is not counted as yours in Contributors.

## 5. Who writes what
| ID | Name | Task | You write | Days |
|----|------|------|-----------|------|
| S1 | Safa Shahzad | FIR band-pass filter - design | `rtl/yours/fir_bp.sv` | 1 - 7 |
| S2 | Rana Umar Nadeem | FIR band-pass filter - verification | `tb/unit/tb_fir_bp.sv` | 1 - 7 |
| S3 | Syeda Musfirah Hamid | Derivative + square - design, then lint check | `rtl/yours/deriv_sq.sv`, lint note | 1 - 5, 15 - 17 |
| S4 | Muhammad Hassan Bilal | Derivative + square - verification, then waveform figures | `tb/unit/tb_deriv_sq.sv`, figures | 1 - 5, 11 - 14 |
| S5 | Muhammad Sohaib Aslam | Moving integrator - design, then prior-art search (papers) | `rtl/yours/mov_int.sv`, literature note | 1 - 5, 8 - 12 |
| S6 | Muhammad Sanan Khan | Moving integrator - verification, then prior-art search (patents) | `tb/unit/tb_mov_int.sv`, patent note | 1 - 5, 8 - 12 |
| S7 | Shawaiz Haider | Peak detector - design | `rtl/yours/peak_det.sv` | 1 - 7 |
| S8 | Muhammad Ali Hassan | Peak detector - verification | `tb/unit/tb_peak_det.sv` | 1 - 7 |
| S9 | Ali Shahzad | Pipeline integration, then latency diagram | `rtl/yours/beat_pipe.sv`, diagram | 8 - 14 |
| S10 | Muhammad Qasim Ali | Pipeline verification, then test plan | `tb/unit/tb_beat_pipe.sv`, test plan | 8 - 16 |
| S11 | Farhan Tariq | Memory-mapped peripheral - design | `rtl/yours/beat_periph.sv` | 8 - 12 |
| S12 | Muhammad Abdullah Sajid | Memory-mapped peripheral - verification | `tb/unit/tb_beat_periph.sv` | 8 - 12 |
| S13 | Aliza Ghani | SoC integration + integration captain | `rtl/yours/soc_top.sv`, release package | 15 - 21 |
| S14 | Abdullah Latif | Full-system verification | `tb/soc/tb_soc_beat.sv` | 15 - 21 |
| S15 | Muhammad Faheel Ur Rehman | The detector in C | `fw/sw_pipeline.c` | 2 - 12 |
| S16 | Filza Umar | Firmware main loop | `fw/main.c` | 10 - 17 |
| S17 | Muhammad Ahsan Shahzad | Software + board test | `fw/host_test.c`, `pc/selftest.py` | 11 - 13, 18 - 21 |
| S18 | Ishfaq Ali | PC serial link, then demo script | `pc/link.py`, demo script | 2 - 10, 22 - 27 |
| S19 | Shahzaib Ahmed | PC live dashboard | `pc/dashboard.py` | 10 - 19 |
| S20 | Hamza Yaqoob | FPGA top level, constraints, Vivado, board bring-up | `fpga/fpga_top.sv`, `fpga/basys3.xdc`, reports | 3 - 9, 15 - 23 |

## 6. If something goes wrong
* `iverilog: command not found` -> install it (see `sh tools/check_setup.sh`).
* `INCOMPLETE TESTBENCH` -> the testbench has TODOs left; the golden test alone needs 3000 checks.
* `COMPILE ERROR` -> read the first message: it names the file and line. A missing `;` or `end` is the usual reason.
* `out_valid never came` -> your module never raises `out_valid`: check `rst_n`, `in_valid` and your state machine.
* Output is `x` (unknown) in the printout -> a register is never reset or never assigned: look at the reset branch.
* Everything passes in simulation but the board does nothing -> that is the FPGA student's department: check `RsRx/RsTx` pin names, the reset button and `timing.rpt`.
