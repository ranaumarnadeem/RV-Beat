# RV-Beat

**An ECG heartbeat monitor on an FPGA, with a beat detector built in hardware next to a RISC-V processor.**

A PC streams an ECG recording to the board over USB. For every sample, the firmware runs the same beat detector twice: once in C on the processor and once in our Verilog peripheral. It checks that both answers match, counts the clock cycles each one took, and sends the result back to a live dashboard.

![RV-Beat dashboard](docs/figures/s19_dashboard.png)

## Results

| | |
|---|---|
| Software detector | about 436 clock cycles per sample |
| Hardware detector | 48 clock cycles per sample, **about 9 times faster** |
| Hardware vs software | 0 mismatches over 3000 samples |
| FPGA (Nexys A7-100T, 25 MHz) | 3,635 LUTs (5.7%), 1,836 registers, 7 DSPs, timing met |

The firmware measures the cycles itself. The included RISC-V simulator (3000 samples) and the full Verilog simulation (300 samples) give the same counts. The FPGA numbers come from the routed Vivado build in the [FPGA report](docs/reports/S20_Hamza_Yaqoob.md).

## Try it (no board needed)

On Ubuntu, or Windows with WSL:

```sh
git clone https://github.com/ranaumarnadeem/cao-g3.git
cd cao-g3
sh setup.sh       # installs Icarus Verilog, the RISC-V compiler and the Python packages
make demo         # opens the live dashboard with a simulated board
```

| Command | What it does |
|---|---|
| `make demo PORT=iss` | dashboard with the real firmware on the RISC-V simulator |
| `make demo SOURCE=real` | plays a real ECG recording instead of the synthetic one |
| `make test` | runs the module, firmware and PC tests |
| `make test-full` | also simulates the whole system and the FPGA top level |
| `make unit M=fir_bp` | runs one testbench |

To run only the dashboard on Windows without WSL, install Python 3.10 or newer, run `python -m pip install -r pc/requirements-dashboard.txt`, then open `START_DASHBOARD.bat`.

## How it works

![System diagram](docs/figures/system_diagram.png)

The detector follows the Pan-Tompkins method, at 250 samples per second and in integer maths only:

| Stage | Module | What it does |
|---|---|---|
| 1 | [`fir_bp`](rtl/yours/fir_bp.sv) | 31-tap band-pass filter, 5 to 15 Hz: removes drift, muscle noise and mains hum |
| 2 | [`deriv_sq`](rtl/yours/deriv_sq.sv) | slope, then square: makes the steep heartbeat spike stand out |
| 3 | [`mov_int`](rtl/yours/mov_int.sv) | average of the last 32 values: turns each beat into one smooth hump |
| 4 | [`peak_det`](rtl/yours/peak_det.sv) | adaptive threshold: finds the beats and the time between them |

[`beat_pipe`](rtl/yours/beat_pipe.sv) chains the stages, [`beat_periph`](rtl/yours/beat_periph.sv) gives the processor registers to control them, and [`soc_top`](rtl/yours/soc_top.sv) connects everything. The memory map, serial protocol and exact arithmetic are in [docs/SPEC.md](docs/SPEC.md).

Hardware, firmware and testbenches are all checked against one Python reference model, [`tools/ecg_model.py`](tools/ecg_model.py).

## Folders

| Folder | Contents |
|---|---|
| `rtl/yours/` | the seven hardware modules we designed |
| `rtl/given/` | the RISC-V core (RV32I + MUL), memories and UART, supplied by the course |
| `tb/` | testbenches and reference data |
| `fw/` | firmware in C |
| `pc/` | dashboard, serial link, simulated board and ECG recordings |
| `fpga/` | board top level, pin constraints and Vivado scripts |
| `tools/` | reference model, RISC-V simulator and test scripts, supplied by the course |
| `docs/` | specification, figures, student reports and the [student guide](docs/STUDENT_GUIDE.md) |

## Running it on a board

The FPGA build targets the **Digilent Nexys A7-100T**. `make fpga` builds the bitstream with Vivado. Pins, programming and the Windows build script are in [fpga/README_S20.md](fpga/README_S20.md).

To test a programmed board, use its serial port (`COM5`, or `/dev/ttyUSB1` on Linux):

```sh
python3 pc/selftest.py --port COM5
```

It sends a reference ECG, checks every answer against the Python model, then resets the board and checks again. The last line is `PASS` or `FAIL`. With `--port iss` it tests the real firmware on the simulator instead, no board needed.

## Known limits

- This repository has no recorded test on a physical board yet. The hardware results come from simulation and the Vivado build.
- The starter kit was written for a Basys 3, and the specification and system diagram still name that board. `fpga/basys3.xdc` is an unfilled template.
- The detector can miss abnormal, wide beats. One is visible about 28 seconds into the real recording.
- This is a teaching project, **not a medical device**.

## Team

Built by 20 students (Group 3) for Computer Architecture and Organization at NUST SEECS.

| Part | Design | Verification |
|---|---|---|
| Band-pass filter | Safa Shahzad | Rana Umar Nadeem |
| Derivative and square | Syeda Musfirah Hamid | Muhammad Hassan Bilal |
| Moving integrator | Muhammad Sohaib Aslam | Muhammad Sanan Khan |
| Peak detector | Shawaiz Haider | Muhammad Ali Hassan |
| Pipeline | Ali Shahzad | Muhammad Qasim Ali |
| Memory-mapped peripheral | Farhan Tariq | Muhammad Abdullah Sajid |
| Full system (SoC) | Aliza Ghani | Abdullah Latif |
| Firmware | Muhammad Faheel Ur Rehman, Filza Umar | Muhammad Ahsan Shahzad |
| PC serial link | Ishfaq Ali | |
| PC dashboard | Shahzaib Ahmed | |
| FPGA top level and build | Hamza Yaqoob | |

## Credits

The real ECG recording is an excerpt of record 208 of the [MIT-BIH Arrhythmia Database](https://physionet.org/content/mitdb/) (PhysioNet), used under the Open Data Commons Attribution License. Citations are in [pc/data/DATA_LICENSE.txt](pc/data/DATA_LICENSE.txt).
