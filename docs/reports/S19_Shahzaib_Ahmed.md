# RV-Beat · Group 3 student handoff

**Shahzaib Ahmed · S19 · PC live dashboard**

**Personal hours** — Not recorded.

### 1. What the dashboard does

The desktop monitor sends a 250 Hz ECG recording through the project's board interface. It aligns the raw ECG, FIR output, integrator and detected beats, then shows the board's BPM, mismatch count and cycle summary. A session can be paused, stopped, saved as an image, or exported as CSV and JSON.

### 2. Verification

The 13 automated tests passed. The full-recording check compared 75,000 samples from three recordings using the board simulator and RISC-V simulator. It checked the raw sample, filter output, integrator, beat flag, mismatch flag and BPM for every row.

```text
ACCEPTANCE MATRIX: PASS (all 6 runs, every sample checked)
```

The desktop control test also exercised the buttons, selectors, shortcuts, CSV picker and exports. The 60-second synthetic sweep produced 78 beats and ended at 89 BPM with zero mismatches.

### 3. Integration problem

Stopping a run can leave received packets waiting for the GUI thread. If the window exports too early, its row count can disagree with the board's final summary. The worker owns the serial connection, and the dashboard consumes its queued packets and summary before writing the final export. The partial-session test compares the exported count with the board count after stopping.

### 4. Reflection

The most useful check was comparing the packets the board sent with the displayed sample count and the rows in the export. A plausible-looking ECG alone would have missed a lost packet at shutdown. For the next lab session, I would repeat the pause, stop and export check over physical UART and compare that board's cycle counts with the simulator results.

### 5. Handoff to S18 and S20

Use `pc/dashboard.py` to run the application. Its layout and plots live in `pc/dashboard_view.py`. Start with `--port fake`, then `--port iss`, then the board's serial port. The local adapter supports the supplied unfinished S18 link. ISS reference firmware is identified in the GUI and export. Physical FPGA verification is pending.

Implementation and documentation were prepared with AI assistance.
