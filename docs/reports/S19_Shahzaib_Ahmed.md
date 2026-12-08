# My part of RV-Beat — Group 3, S19

**Name:** Shahzaib Ahmed

**Task:** PC live dashboard (`pc/dashboard.py`)

**Hours spent (honest):** [student to enter actual hours; project limit 12 h]

1. **What was built.** The dashboard streams 250 Hz signed ECG samples through
   the existing board interface and shows raw/filtered ECG, integrator output,
   red beat markers, firmware BPM, mismatch flags and final cycle counts. The
   enhanced GUI adds session settings, pause/resume/stop, a heart-rate trend,
   PNG capture and CSV/JSON export without requiring a background image.

2. **How it was checked.** `python -m unittest discover -s pc -p test_dashboard.py
   -v` completed 13 tests with `OK`, including all 3,000 golden samples in fake
   and ISS modes. The full-recording acceptance matrix printed
   `ACCEPTANCE MATRIX: PASS (all 6 runs, every sample checked)` for 75,000 samples.
   See `../S19_VALIDATION.txt`. Physical FPGA validation remains to be performed
   with the team; fake/ISS results are not presented as board measurements.

3. **Integration problem and resolution.** The base repository's S18 link still
   has TODO implementations, so the dashboard includes a local protocol adapter
   rather than modifying a teammate's file. It preserves the fixed seven-byte
   packet format and lock-step rule. ISS checks use unchanged supplied reference
   firmware when team images are absent, with that provenance shown explicitly.
   Worker-thread serial ownership and queued UI updates keep the controls
   responsive; stopping and errors always lead to port cleanup.

4. **Personal reflection.** [Student: add the hardest issue you personally
   investigated and one thing you would improve next time, in your own words.]

5. **Handoff.** S18 should finish `BoardLink` and run with `--transport team`.
   S17/S20 should repeat the demo on the FPGA using the actual serial port.
   Run instructions and limitations are in `../S19_DASHBOARD.md`. Detector
   logic, RTL, C firmware, and other students' source files are unchanged.

**Assistance disclosure:** This enhancement was prepared with AI coding
assistance. Review and understand the implementation before presenting it;
the hours and personal reflection above must reflect the student's own work.
