# My part of RV-Beat

Name: Muhammad Qasim Ali
CMS ID: 469380
Group: 3
Task: S10 - Pipeline Verification
Hours spent: 4 hours

## 1. What I built

I developed tb/unit/tb_beat_pipe.sv to verify the complete
ECG beat-detection pipeline. It compares filt, integ, beat
and rr against the golden model. I also implemented clear
and reset replay tests, timeout detection and monitoring
for unexpected output-valid pulses.

## 2. How I know it works

I tested the completed pipeline using Icarus Verilog on Ubuntu.

Command: sh tools/run_unit.sh beat_pipe

Result: beat_pipe: PASS (3600 checks)

Local mutation testing:

| Introduced fault | Errors detected |
|---|---:|
| Disconnected clear signal | 67 |
| Filtered output off by one | 3600 |
| Incorrect integrator connection | 3557 |
| Two-clock out_valid pulse | 3600 |

All four deliberate faults were detected. After restoring
the original hardware, all 3600 checks passed again.

## 3. The hardest bug / problem and how I found it

The main difficulty was testing the pipeline while some
hardware stages were incomplete. Initial failures could
not reliably distinguish hardware problems from testbench
problems. I used separate Git worktrees and smoke tests
to establish a working hardware baseline. Once all five
hardware modules passed their smoke tests, my testbench
passed all 3600 checks.

## 4. One thing I would do differently next time

I would add a directed test that sends consecutive samples
exactly 64 clock cycles apart to verify operation at the
minimum permitted sample spacing.

## 5. What my partner / the next person needs to know

The testbench uses the existing pipeline interface and
requires all four processing stages to be implemented.
It performs 3000 golden checks, 300 clear replay checks
and 300 reset replay checks. It uses a 100-clock timeout
and monitors unexpected output-valid pulses.

Exact minimum sample spacing and strict pipeline latency
are not currently verified. The four mutation results
are from local experiments, not the instructor's official
mutation assessment.
