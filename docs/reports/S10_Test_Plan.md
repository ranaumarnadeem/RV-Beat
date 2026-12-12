# RV-Beat - Verification Test Plan

Muhammad Qasim Ali | CMS ID: 469380
Group 3 | S10 - Pipeline Verification

## Page 1 - Individual Processing Stages

### S2 - FIR Filter (tb_fir_bp.sv)

| Test | What it verifies | Realistic bug caught | Result |
|---|---|---|---|
| 3000 golden vectors | Correct filtered outputs | Incorrect FIR coefficients | PASS |
| Speed | Completion within 40 clocks | Excessive processing latency | PASS |
| Valid pulse count | One output per input | Extra or stretched valid pulses | PASS |
| Impulse response | Coefficient order and filter history | Reversed taps or wrong indexing | PASS |
| Positive saturation | Clamp to +32767 | Arithmetic overflow | PASS |
| Negative saturation | Clamp to -32768 | Incorrect signed saturation | PASS |
| Reset during calculation | Abort pending work and clear history | Stale output after reset | PASS |

Overall: PASS (3047 checks).

### S4 - Derivative and Square (tb_deriv_sq.sv)

| Test | What it verifies | Realistic bug caught | Result |
|---|---|---|---|
| 3000 golden vectors | Derivative and squared values | Incorrect derivative equation | PASS |
| Positive and negative extremes | 24-bit saturation | Overflow or signedness error | PASS |
| Negative rounding | Arithmetic shift of negative values | Logical shift or wrong rounding | PASS |
| Impulse response | Correct derivative taps | Incorrect history indexing | PASS |
| Idle input changes | History advances only on valid input | Ungated history updates | PASS |
| Saturation boundaries | Correct clipping threshold | Off-by-one saturation | PASS |
| Reset | Previous samples are discarded | Uncleared history registers | PASS |
| Idle monitoring | No unsolicited valid output | Spurious out_valid | PASS |
| 500 random samples | Agreement with reference arithmetic | Data-dependent arithmetic errors | PASS |

Overall: PASS (3538 checks).

### S6 - Moving Integrator (tb_mov_int.sv)

| Test | What it verifies | Realistic bug caught | Result |
|---|---|---|---|
| 3000 golden vectors | Correct moving average | Incorrect accumulation | PASS |
| Clock-edge and valid checks | Synchronous output behavior | Combinational output or wrong valid timing | PASS |
| Constant input | 32-sample ramp and steady average | Incorrect window size or divisor | PASS |
| Maximum input | Full-width accumulator | Accumulator narrower than 29 bits | PASS |
| Eviction | Removal of oldest sample | Wrong circular buffer index | PASS |
| Idle gap | Invalid cycles preserve history | Window advances without valid input | PASS |
| Midstream reset | Clears populated window | Retained accumulator or buffer | PASS |

Overall: PASS (12299 checks).

## Page 2 - Detection, Integration and Peripheral

### S8 - Peak Detector (tb_peak_det.sv)

| Test | What it verifies | Realistic bug caught | Result |
|---|---|---|---|
| 3000 golden vectors | Beat and RR outputs | Incorrect detection algorithm | PASS |
| Peaks 100 samples apart | Beat detection and RR measurement | Incorrect interval counter | PASS |
| Peaks 30 samples apart | Refractory period | Premature second beat | PASS |
| Small noise bump | Rejects insignificant peaks | Incorrect detection threshold | PASS |
| First beat after reset | First RR equals zero | Stale beat history | PASS |
| 50-sample boundary | Accepts beat at exactly 50 samples | Greater-than instead of greater-or-equal | PASS |
| 49-sample boundary | Rejects premature beat | Off-by-one refractory period | PASS |

Overall: PASS (3021 checks).

### S10 - Complete Pipeline (tb_beat_pipe.sv)

| Test | What it verifies | Realistic bug caught | Result |
|---|---|---|---|
| 3000 golden vectors | filt, integ, beat and rr | Wrong wiring or captured data | PASS |
| Clear and replay (300) | Clear resets pipeline history | Disconnected clear signal | PASS |
| Reset and replay (300) | Reset restores initial behavior | Stale internal state | PASS |
| 100-clock timeout | Output eventually becomes valid | Missing valid connection | PASS |
| 64-clock idle monitoring | No extra valid pulses | Stretched out_valid | PASS |

Overall: PASS (3600 checks).

Local mutation testing:
- Disconnected clear: FAIL (67 errors).
- Filtered output off by one: FAIL (3600 errors).
- Incorrect integrator connection: FAIL (3557 errors).
- Two-clock out_valid pulse: FAIL (3600 errors).

All four deliberate mutations were detected. Original hardware
was restored and the testbench passed again.

### S12 - Beat Peripheral (tb_beat_periph.sv)

| Planned test | What it verifies | Realistic bug caught | Result |
|---|---|---|---|
| Golden bus transactions | Correct status and register values | Wrong register mapping | Pending |
| STATUS polling timeout | Completion within 200 polls | Done flag never asserted | Pending |
| FILT sign extension | Correct negative filter values | Zero extension | Pending |
| CTRL = 1 | Clears status and beat count | Incomplete clear logic | Pending |
| CTRL = 0 | Preserves existing state | Unconditional clear | Pending |
| Unknown register/address region | Returns zero | Incorrect address decoding | Pending |
| Zero write strobe | Does not start processing | Ignored byte enables | Pending |

Overall: INCOMPLETE TESTBENCH (0 checks).
The available file contains TODOs rather than completed tests.

### Three Remaining Coverage Gaps

1. RR counter overflow: send peaks more than 65535 valid
   samples apart. Verify that the interval saturates instead
   of wrapping around.

2. Derivative latency: check the required cycle timing of
   out_valid, rather than only waiting for a valid result.
   This would catch an unnecessary output delay.

3. Minimum pipeline spacing: send consecutive samples exactly
   64 clocks apart. This would detect lost samples or corrupted
   outputs caused by insufficient recovery time.

### Verification Summary

Five of six unit testbenches passed, with 25505 total checks.
All five processing hardware modules passed their smoke tests.
S12 remains pending.

Tests were run using Icarus Verilog on Ubuntu, with the
integrated S9 branch at commit 975f3b5 and the S6 and S10
testbenches copied into a separate testing worktree.

Individual test results are inferred from the successful
overall unit runs. The mutation results are local experiments,
not the instructor's official mutation assessment.

