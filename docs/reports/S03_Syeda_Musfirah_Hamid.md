Name: Syeda Musfirah Hamid           ID: 410933 
Task: S3 Derivative + Square - design (rtl/yours/deriv_sq.sv)     Hours spent: 7 h

1. What I built
   I implemented the deriv_sq module, which forms the second stage of the ECG heartbeat detector. The module computes the five-point derivative of the filtered ECG signal, squares the result, limits it to a maximum 24-bit value (24'hFFFFFF), and generates an output one clock cycle after a valid input. I also implemented the four-sample history registers used by the derivative equation.

2. How I know it works
   The module was verified using the provided smoke test.

Command:
sh tools/run_smoke.sh deriv_sq
Results:
   deriv_sq smoke test: PASS
   (the first 100 samples match the golden model)
3. The hardest bug / problem and how I found it
The most difficult part was understanding how the history registers should be updated. Initially, I was unsure how the samples y[n-1], y[n-2], y[n-3], and y[n-4] related to the current input sample and whether the history should shift on every clock cycle or only when in_valid was asserted. This caused incorrect derivative calculations because the history no longer matched the intended ECG samples. After carefully reading the specification and tracing the derivative equation step by step, I realized that the history registers must only move when in_valid is high. After making this correction and rerunning the smoke test, the outputs matched the golden model and the test passed.
One thing I would do differently next time

Next time, I would spend more time planning the data flow before writing code. Drawing the movement of samples through the history registers on paper first would have helped me understand the algorithm faster and avoid confusion during implementation.

What my partner / the next person needs to know about my file

The module file is rtl/yours/deriv_sq.sv.
All ports remain unchanged from the specification.
The output is generated exactly one clock cycle after in_valid.
The history registers (y1–y4) update only when in_valid is asserted.
The derivative is calculated using the five-point formula given in the specification.
The squared result is saturated to 24'hFFFFFF when it exceeds the 24-bit limit.
The design passes the provided smoke test and is ready for verification using S4's testbench and later integration into beat_pipe by S9.

Hours: 
· specification reading and understanding the algorithm 1 h 
· implementation of derivative, squaring, saturation, and history logic 2 h 
· debugging and verification 1.5 h 
· WSL/Ubuntu setup and project environment configuration 2 h 
· GitHub submission and report writing 0.5 h 
· total 7 h 
