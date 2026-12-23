`timescale 1ns/1ps
// =====================================================================================================================
// tb_beat_periph  -  unit testbench for beat_periph, seen from the processor's data bus.        Run:  bash tools/run_unit.sh beat_periph
//   Test 1: 3000 golden samples written to SAMPLE, STATUS polled, FILT / INTEG / RR / BEATS read back and compared.
//   Test 2: clear, unknown addresses, other regions.
//   NOTE: uses the four stage modules + beat_pipe from rtl/yours/ - they must work first (or use the reference files of the instructor).
//
//   S12 (verifier) - what this testbench checks, all taken from docs/SPEC.md section 3 and the beat_periph header:
//   Test 1  golden run (3000 samples). Per sample:
//           - STATUS read right after the SAMPLE write is 0       (done and beat_flag are cleared when a new sample starts)
//           - while done = 0, FILT and INTEG still show the PREVIOUS sample (they hold the latest FINISHED sample)
//           - done comes within 200 polls; then beat_flag, FILT (sign-extended), INTEG (zero-extended),
//             RR (new value on a beat, unchanged otherwise) and BEATS (count) are all compared with the golden vectors
//   Test 2  a) addresses that are not registers, and addresses of other regions, read 0
//           b) SAMPLE and CTRL are write-only: they read 0
//           c) writes that must NOT clear: CTRL with wdata = 0, wdata = 2, wstrb = 0, wstrb = 4'b1110 - nothing changes
//           d) writes that must NOT start the pipeline: to read-only registers, to an unknown register, to another region
//           e) CTRL with wdata = 1 clears STATUS, FILT, INTEG, RR and BEATS
//           f) SAMPLE with wstrb = 0 or wstrb = 4'b1110 does not start the pipeline (STATUS stays 0 for 100 clocks)
//           g) after the clear, the first 300 golden samples again give exactly the golden answers (the pipeline really was cleared,
//              the first beat has rr = 0 again, BEATS counts from 0)
//           h) clear in the middle of a calculation: no done may appear afterwards, all registers stay 0
//           i) SAMPLE with only wstrb = 4'b0001 DOES start the pipeline, and only wdata[15:0] is used as the sample
//           j) rst_n clears every register
// =====================================================================================================================
module tb_beat_periph;
  localparam int N = 3000;
  localparam logic [31:0] A_SAMPLE = 32'h5000_0000, A_STATUS = 32'h5000_0004, A_FILT = 32'h5000_0008, A_INTEG = 32'h5000_000C,
                          A_RR     = 32'h5000_0010, A_BEATS  = 32'h5000_0014, A_CTRL = 32'h5000_0018;
  localparam int MAX_POLLS = 200;
  logic clk = 0, rst_n = 0;
  always #5 clk = ~clk;
  logic [31:0] addr = 0, wdata = 0;
  logic [3:0]  wstrb = 0;
  logic        re = 0;
  wire  [31:0] rdata;
  beat_periph dut (.clk(clk), .rst_n(rst_n), .addr(addr), .wdata(wdata), .wstrb(wstrb), .re(re), .rdata(rdata));

  logic [15:0] xv [0:N-1];  logic [15:0] y1v [0:N-1];  logic [23:0] mwv [0:N-1];  logic [3:0] beatv [0:N-1];  logic [15:0] rrv [0:N-1];
  integer i, t, errors = 0, checks = 0, nbeats = 0, golden_beats = 0;
  logic [31:0] v;

  // ---------------------------------------------- helpers (given): one clock per bus access, like the processor ----------------------------------------------
  task automatic bus_write(input [31:0] a, input [31:0] d);
    begin @(negedge clk); addr = a; wdata = d; wstrb = 4'hF; @(negedge clk); wstrb = 4'h0; addr = 0; end
  endtask
  task automatic bus_read(input [31:0] a, output [31:0] d);      // the data is read while the address is applied (combinational read)
    begin @(negedge clk); addr = a; re = 1; #1; d = rdata; @(negedge clk); re = 0; addr = 0; end
  endtask
  task automatic expect32(input integer tag, input [31:0] got, input [31:0] expected);
    begin checks = checks + 1; if (got !== expected) begin errors = errors + 1; if (errors < 10) $display("FAIL check %0d: read %0h, expected %0h", tag, got, expected); end end
  endtask

  // ---------------------------------------------- my helpers (S12) ----------------------------------------------
  // like bus_write, but with a chosen byte-strobe pattern (bus_write always uses 4'hF)
  task automatic bus_write_strb(input [31:0] a, input [31:0] d, input [3:0] s);
    begin @(negedge clk); addr = a; wdata = d; wstrb = s; @(negedge clk); wstrb = 4'h0; addr = 0; wdata = 0; end
  endtask
  // like expect32, but the message says which register / test failed (much easier to debug than a number)
  task automatic chk(input [8*40-1:0] what, input integer idx, input [31:0] got, input [31:0] expected);
    begin
      checks = checks + 1;
      if (got !== expected) begin
        errors = errors + 1;
        if (errors <= 10) $display("FAIL %0s (sample/step %0d): read %08h, expected %08h", what, idx, got, expected);
      end
    end
  endtask
  // read a register and compare it in one go
  task automatic rd_chk(input [8*40-1:0] what, input integer idx, input [31:0] a, input [31:0] expected);
    logic [31:0] d;
    begin bus_read(a, d); chk(what, idx, d, expected); end
  endtask
  // all five readable registers must have these values
  task automatic chk_all(input [8*24-1:0] what, input integer idx, input [31:0] st, input [31:0] f, input [31:0] ig, input [31:0] r, input [31:0] b);
    begin
      rd_chk({what, " STATUS"}, idx, A_STATUS, st); rd_chk({what, " FILT"},  idx, A_FILT,  f);  rd_chk({what, " INTEG"}, idx, A_INTEG, ig);
      rd_chk({what, " RR"},     idx, A_RR,     r);  rd_chk({what, " BEATS"}, idx, A_BEATS, b);
    end
  endtask
  // read all five readable registers (to compare before / after a write that must change nothing)
  task automatic snap(output [31:0] st, output [31:0] f, output [31:0] ig, output [31:0] r, output [31:0] b);
    begin bus_read(A_STATUS, st); bus_read(A_FILT, f); bus_read(A_INTEG, ig); bus_read(A_RR, r); bus_read(A_BEATS, b); end
  endtask
  task automatic do_reset;
    begin @(negedge clk); rst_n = 0; addr = 0; wdata = 0; wstrb = 0; re = 0; repeat (3) @(negedge clk); rst_n = 1; repeat (2) @(negedge clk); end
  endtask
  function automatic [31:0] sext16(input [15:0] x); sext16 = {{16{x[15]}}, x}; endfunction

  // Send samples first .. first+count-1 of the golden vectors and check every register after each one.
  // nbeats and last_rr carry the expected BEATS and RR; they must be 0 after a reset or clear.
  logic [31:0] last_rr, prev_filt, prev_integ;
  // dense = 1: instead of the normal polling, read EVERY clock, alternating FILT (or INTEG) and STATUS. This finds a design that
  // shows the new FILT / INTEG a few clocks before done (the normal 2-clock-per-read polling can step over such a short window).
  task automatic golden_run(input integer first, input integer count, input [31:0] upper, input dense);
    integer s, polls;
    logic [31:0] st, df, di, watch, expv;
    logic changed, early;
    begin
      for (s = first; s < first + count; s = s + 1) begin
        bus_write(A_SAMPLE, {upper[15:0], xv[s]});                // upper half must be ignored, only wdata[15:0] is the sample
        // STATUS must be 0 right after the write: done and beat_flag clear when a new sample starts
        bus_read(A_STATUS, st);
        chk("STATUS after SAMPLE", s, st, 32'd0);
        // poll until done; while the calculation runs, FILT / INTEG must still be the previous (finished) sample.
        // FILT and INTEG are read FIRST and STATUS after them: only if done is still 0 at the later STATUS read were the
        // two values certainly read before the sample finished (my first version read STATUS first: a race, see my note).
        polls = 1;
        if (dense) begin
          // samples s%4 = 0,1 watch FILT, s%4 = 2,3 watch INTEG; odd samples start one clock later, so both clock phases are covered
          watch = (s % 4 < 2) ? A_FILT : A_INTEG;  expv = (s % 4 < 2) ? prev_filt : prev_integ;
          if (s % 2) @(negedge clk);
          changed = 0; early = 0;
          while (st[0] !== 1'b1 && polls < 2 * MAX_POLLS) begin
            @(negedge clk); addr = watch;    re = 1; #1; if (rdata !== expv) changed = 1;
            @(negedge clk); addr = A_STATUS; re = 1; #1; st = rdata; polls = polls + 1;
            if (changed && st[0] !== 1'b1) early = 1;               // the value changed, and done came only LATER
          end
          @(negedge clk); addr = 0; re = 0;
          chk("FILT/INTEG new before done", s, {31'b0, early}, 32'd0);
        end
        while (st[0] !== 1'b1 && polls < MAX_POLLS) begin
          bus_read(A_FILT, df); bus_read(A_INTEG, di); bus_read(A_STATUS, st); polls = polls + 1;
          if (st[0] !== 1'b1) begin
            chk("FILT while busy",  s, df, prev_filt);
            chk("INTEG while busy", s, di, prev_integ);
          end
        end
        if (st[0] !== 1'b1) begin
          errors = errors + 1; checks = checks + 1;
          $display("FAIL sample %0d: done never came (gave up after %0d polls)", s, MAX_POLLS);
        end
        if (beatv[s][0]) begin nbeats = nbeats + 1; last_rr = {16'b0, rrv[s]}; end
        chk("STATUS beat_flag", s, {31'b0, st[1]}, {31'b0, beatv[s][0]});
        chk("STATUS upper bits", s, {st[31:2], 2'b00}, 32'd0);
        prev_filt  = sext16(y1v[s]);
        prev_integ = {8'b0, mwv[s]};
        rd_chk("FILT",  s, A_FILT,  prev_filt);
        rd_chk("INTEG", s, A_INTEG, prev_integ);
        rd_chk("RR",    s, A_RR,    last_rr);                    // new value on a beat, unchanged otherwise
        rd_chk("BEATS", s, A_BEATS, nbeats);
      end
    end
  endtask
  task automatic expect_zero_state(input [8*24-1:0] what, input integer idx);
    begin chk_all(what, idx, 0, 0, 0, 0, 0); nbeats = 0; last_rr = 0; prev_filt = 0; prev_integ = 0; end
  endtask

  // watchdog: a hung design must give FAIL, never a silent stop
  initial begin #100_000_000; $display("beat_periph: FAIL (watchdog: the simulation did not finish)"); $finish; end

  logic [31:0] s0, s1, s2, s3, s4;   // register snapshot
  logic [31:0] other [0:8];
  // ----------------------------------------------------------------------------------------------------------------
  initial begin
    $readmemh("tb/vectors/x.hex", xv);  $readmemh("tb/vectors/y1.hex", y1v);  $readmemh("tb/vectors/mw.hex", mwv);
    $readmemh("tb/vectors/beat.hex", beatv);  $readmemh("tb/vectors/rr.hex", rrv);
    repeat (4) @(negedge clk); rst_n = 1; repeat (2) @(negedge clk);

    // ======== after reset everything reads 0 ========
    expect_zero_state("after reset", 0);

    // ======== TODO 1: Test 1 - the golden vectors ========
    golden_run(0, N, 32'h0, 0);
    golden_beats = nbeats;
    $display("  test 1 (golden, %0d samples, %0d beats): %0d errors so far", N, nbeats, errors);

    // ======== TODO 2: Test 2 ========
    // The registers now hold non-zero values (done = 1, BEATS = 19, ...), so a wrong decode would show up as a non-zero read.
    // a) not-a-register addresses and other regions read 0. The low bits point at real registers on purpose; the region
    //    addresses differ from 0x5 in exactly one of the four top bits, so every bit of the region decode is tested.
    rd_chk("unknown 0x5000_001C", 0, 32'h5000_001C, 0);
    rd_chk("unknown 0x5000_0020", 0, 32'h5000_0020, 0);
    other[0] = 32'h2000_0008; other[1] = 32'h4000_0014;  other[2] = 32'h7000_0014;  other[3] = 32'h1000_0014;
    other[4] = 32'hD000_0014; other[5] = 32'h0000_0004;  other[6] = 32'h4000_0004;  other[7] = 32'hD000_0008;  other[8] = 32'hF000_000C;
    for (t = 0; t < 9; t = t + 1) rd_chk("other region", t, other[t], 0);
    // b) SAMPLE and CTRL are write-only
    rd_chk("read SAMPLE", 0, A_SAMPLE, 0);
    rd_chk("read CTRL",   0, A_CTRL,   0);

    // c) writes that must NOT clear anything (manual TODO 2d: do this before the real clear)
    snap(s0, s1, s2, s3, s4);
    chk("snapshot done = 1", 0, s0 & 32'h1, 32'h1);
    chk("snapshot BEATS",    0, s4, nbeats);
    bus_write(A_CTRL, 32'h0);                  chk_all("CTRL wdata=0",      0, s0, s1, s2, s3, s4);
    bus_write(A_CTRL, 32'h2);                  chk_all("CTRL wdata=2",      0, s0, s1, s2, s3, s4);
    bus_write(A_CTRL, 32'hFFFF_FFFE);          chk_all("CTRL wdata=..FE",   0, s0, s1, s2, s3, s4);
    bus_write_strb(A_CTRL, 32'h1, 4'b0000);    chk_all("CTRL wstrb=0",      0, s0, s1, s2, s3, s4);
    bus_write_strb(A_CTRL, 32'h1, 4'b1110);    chk_all("CTRL wstrb=1110",   0, s0, s1, s2, s3, s4);
    // d) writes that must NOT start the pipeline (a start would clear done at once) and must not change a register
    bus_write(A_STATUS, 32'hFFFF_FFFF);        chk_all("write STATUS",      0, s0, s1, s2, s3, s4);
    bus_write(A_BEATS,  32'h0);                chk_all("write BEATS",       0, s0, s1, s2, s3, s4);
    bus_write(A_FILT,   32'h1234);             chk_all("write FILT",        0, s0, s1, s2, s3, s4);
    bus_write(32'h5000_001C, 32'h1);           chk_all("write 0x5000_001C", 0, s0, s1, s2, s3, s4);
    bus_write(32'h4000_0000, 32'h1234);        chk_all("write other SAMPLE",0, s0, s1, s2, s3, s4);   // 0x4 instead of 0x5
    bus_write(32'h4000_0018, 32'h1);           chk_all("write other CTRL",  0, s0, s1, s2, s3, s4);

    // e) CTRL with wdata = 1 clears everything
    bus_write(A_CTRL, 32'h1);
    expect_zero_state("after CTRL=1", 0);

    // f) SAMPLE with wstrb = 0 or 4'b1110 must not start the pipeline: STATUS stays 0 for 100 clocks
    bus_write_strb(A_SAMPLE, {16'h0, xv[0]}, 4'b0000);
    for (t = 0; t < 50; t = t + 1) rd_chk("SAMPLE wstrb=0", t, A_STATUS, 0);   // 50 reads x 2 clocks = 100 clocks
    bus_write_strb(A_SAMPLE, {16'h0, xv[0]}, 4'b1110);
    for (t = 0; t < 50; t = t + 1) rd_chk("SAMPLE wstrb=1110", t, A_STATUS, 0);
    expect_zero_state("no start", 0);

    // g) after the clear the pipeline starts from scratch: the first 300 golden samples again (3 beats, the first with rr = 0)
    golden_run(0, 300, 32'hBEEF, 0);              // also: the upper half of wdata (0xBEEF) must be ignored
    chk("BEATS after replay", 0, nbeats, 3);

    // h) clear in the middle of a calculation: no done may come afterwards, everything stays 0
    bus_write(A_SAMPLE, {16'h0, xv[300]});
    repeat (5) @(negedge clk);                 // the pipeline is now busy
    bus_write(A_CTRL, 32'h1);
    for (t = 0; t < 50; t = t + 1) rd_chk("after clear mid-calc", t, A_STATUS, 0);
    expect_zero_state("clear mid-calc", 0);

    // i) only wstrb[0] is needed to start: sample 0 again with wstrb = 4'b0001 must give the golden answer of sample 0
    bus_write_strb(A_SAMPLE, {16'hFFFF, xv[0]}, 4'b0001);
    t = 0; v = 0;
    while (v[0] !== 1'b1 && t < MAX_POLLS) begin bus_read(A_STATUS, v); t = t + 1; end
    chk("wstrb=0001 done", 0, {31'b0, v[0]}, 1);
    rd_chk("wstrb=0001 FILT",  0, A_FILT,  sext16(y1v[0]));
    rd_chk("wstrb=0001 INTEG", 0, A_INTEG, {8'b0, mwv[0]});
    prev_filt = sext16(y1v[0]); prev_integ = {8'b0, mwv[0]};   // sample 0 is now the latest finished sample

    // j) rst_n clears every register (run some samples first so that there is something to clear)
    golden_run(1, 99, 32'h0, 0);                  // continue from sample 1: the expected values stay the golden ones
    do_reset;
    expect_zero_state("after rst_n", 0);

    // k) read every clock: FILT and INTEG must not change before done (they hold the latest FINISHED sample)
    golden_run(0, 300, 32'h0, 1);

    // l) a long RR: RR is 16 bit UNSIGNED, zero-extended. The golden data never has rr >= 32768, so make one:
    //    after the 300 samples above (3 beats), 33000 samples of 0 (no beat in silence), then the golden samples 300.. again
    //    until the next beat: its rr must be > 32767 (bit 15 = 1) and bits 31..16 of RR must be 0.
    for (t = 0; t < 33000; t = t + 1) begin bus_write(A_SAMPLE, 32'h0); repeat (64) @(negedge clk); end
    rd_chk("no beat in silence", 0, A_BEATS, nbeats);
    begin : long_rr
      integer s, polls; logic [31:0] st, r;
      for (s = 300; s < 700; s = s + 1) begin
        bus_write(A_SAMPLE, {16'h0, xv[s]});
        st = 0; polls = 0;
        while (st[0] !== 1'b1 && polls < MAX_POLLS) begin bus_read(A_STATUS, st); polls = polls + 1; end
        if (st[1] === 1'b1) begin
          bus_read(A_RR, r);
          chk("long RR bit 15 set",     s, {31'b0, r[15]}, 32'd1);
          chk("long RR zero-extended",  s, {r[31:16], 16'h0}, 32'd0);
          rd_chk("long RR BEATS",       s, A_BEATS, nbeats + 1);
          disable long_rr;
        end
      end
      chk("long RR: a beat came", 0, 0, 1);       // only reached if no beat was found
    end

    if (errors == 0 && checks >= N) $display("beat_periph: PASS (%0d checks, %0d beats)", checks, golden_beats);
    else if (checks < N)            $display("beat_periph: INCOMPLETE TESTBENCH (%0d checks done, the golden test alone needs %0d)", checks, N);
    else                            $display("beat_periph: FAIL (%0d errors)", errors);
    $finish;
  end
endmodule
