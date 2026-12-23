# My part of RV-Beat  (one page)

Name / ID: Muhammad Ahsan Shahzad / 456261    Task: S17 Software test + board test    Hours spent (honest): 3

1. **What I built**
   fw/host_test.c tests S15's C detector (sw_pipeline.c) on the PC: it runs all 3000 golden samples through sw_step() and checks filt, integ, beat and rr against the golden model, plus six directed tests (reset in the middle, FIR saturation, first beat has rr = 0, FIR impulse response, beats exactly 50 samples apart, 24-bit limit of the square). pc/selftest.py is the acceptance test of a whole board from the PC: it checks every 7-byte answer packet, the summary line, and that a reset gives identical results.

2. **How I know it works**
   ```
   host_test with S15's sw_pipeline.c:   host_test: PASS (13247 checks)
   selftest --port fake:                 selftest: PASS (701 checks)
   selftest --port iss (team firmware):  selftest: PASS (701 checks), sw=411 hw=51 mism=0
   ```
   (Real-board test not used this term: simulation only.)

3. **The hardest problem and how I solved it**
   To run selftest on the RISC-V simulator I needed the compiled firmware (imem.hex, dmem.hex), which is not in git. WSL would not install on my laptop ("forbidden"), so I could not use the Linux toolchain from the manual. I installed the xPack RISC-V GCC and make for Windows instead and built with  make -C fw PREFIX=riscv-none-elf- , which gave "ISA check OK: 613 instructions".

4. **One thing I would do differently next time**
   Set up all the tools (compiler, make, Python libraries) in the first week, not on the day I needed them. Ensure that an FPGA is arranged beforehand so that requisition is not an issue.

5. **What the next person needs to know about my files**
   Run host_test from the project root with  make -C fw host_test  (or gcc directly on Windows). selftest.py needs S18's link.py; for --port iss the firmware must be built first (make -C fw). The golden data never pushes integ above 65535, so selftest cannot test the 65535 limit of the packet. Never commit the .hex files or host_test.exe.

Sources: project manual, docs/SPEC.md, tools/ecg_model.py. I used an AI assistant (Claude) to help write the test code; I have checked I can explain every line.