# My part of RV-Beat  (one page)

Name / ID: Abdullah Sajid / 462847    Task: S12 Memory-mapped peripheral - verification     Hours spent (honest): 4

1. What I built :
   I wrote the testbench for `beat_periph`. It pretends to be the processor: it writes ECG samples to the SAMPLE address, waits for done,
   and then reads back STATUS, FILT, INTEG, RR and BEATS and compares them with the golden vectors, for all 3000 samples.
   After that it goes through the corner cases from SPEC section 3: clearing with CTRL (and the writes that should *not* clear), the byte strobes,
   addresses that aren't registers, other regions, the write-only registers, a clear in the middle of a calculation, reset, and an RR bigger than 32767.

2. How I know it works :
   - Joint run with S11's module: `beat_periph: PASS (60436 checks, 19 beats)`
   - To test my own test, I made 26 copies of the peripheral with one bug each and ran my testbench on all of them. It caught 25 of 26
     (`trial/mutation_report.txt`).
   - The stage modules from week 1 weren't finished yet, so I ran everything with stand-in versions of fir_bp ... beat_pipe that pass the given smoke tests.
     These are only for testing and are not part of my hand-in.

3. The hardest bug / problem and how I found it (3 - 5 sentences):
   Funny enough, the first real bug was in my own testbench, not the design. I wanted to check that FILT and INTEG keep the old value while the pipeline
   is still busy, so I read STATUS, saw done = 0, and then read FILT and INTEG. On a correct design this failed, because by the time I read INTEG
   a few clocks had passed and the sample had already finished. I fixed it by reading FILT and INTEG first and STATUS last: if done is still 0 after
   them, I know they were read during the calculation. Later the broken copies showed that reading every 2 clocks can miss a short window, so I added
   a mode that reads every single clock.

4. One thing I would do differently next time:
   I would make the broken copies on the first day, before writing the tests. My first version missed bugs I hadn't even thought of, like FILT being read
   straight from the pipeline or RR being sign-extended, and the golden data alone never has an RR above 32767, so it can't catch that one.

5. What my partner / the next person needs to know about my file (interfaces, assumptions, known limits):
   - The one copy I don't catch shows the new INTEG one clock before done goes high. From the bus you can't really see that: you can read INTEG or
     STATUS in a clock, not both, and done is already 1 in the next clock. I could only catch it by assuming every sample takes exactly the same
     number of clocks, and the spec doesn't promise that, so I left it out.
   - It uses the same bus timing as the given helpers (one access per clock, inputs at negedge). A full run takes about 35 s, mostly because of
     the 33000 silent samples I need for the long-RR test.
   - Question for the instructor: SPEC says every other address in 0x5xxx_xxxx reads 0, but the template only decodes `addr[4:2]`, so
     0x5000_0024 would read the same as STATUS. S11 also checks `addr[27:5] == 0`, so it reads 0. I didn't test these mirror addresses, so my
     testbench works either way.
   - Think about it - what the processor could do that my testbench doesn't: two SAMPLE writes less than 64 clocks apart (outside the contract),
     byte or half-word loads (`lb`/`lh`) of a register, and a SAMPLE write in the exact clock the pipeline finishes.

Sources: SPEC.md, the manual and the comments in the template files. I used an AI assistant (Claude) to help me understand well and debug the testbench.
