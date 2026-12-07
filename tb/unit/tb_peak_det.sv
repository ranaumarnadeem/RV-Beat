`timescale 1ns/1ps
// =====================================================================================================================
// tb_peak_det  -  unit testbench for peak_det.        Run:  bash tools/run_unit.sh peak_det
//   Test 1: 3000 golden samples (tb/vectors/mw.hex -> beat.hex and rr.hex).   Test 2: directed tests of your own.
// =====================================================================================================================
module tb_peak_det;
  localparam int N = 3000;
  logic clk = 0, rst_n = 0;
  always #5 clk = ~clk;
  logic        in_valid = 0;
  logic [23:0] in_data  = 0;
  wire         out_valid, beat;
  wire  [15:0] rr;
  peak_det dut (.clk(clk), .rst_n(rst_n), .in_valid(in_valid), .in_data(in_data), .out_valid(out_valid), .beat(beat), .rr(rr));

  logic [23:0] mwv   [0:N-1];                                    // golden inputs
  logic [3:0]  beatv [0:N-1];                                    // golden expected 'beat'
  logic [15:0] rrv   [0:N-1];                                    // golden expected 'rr'
  integer i, j, errors = 0, checks = 0;
  integer sn = 0, nb = 0, bsn [0:15], brr [0:15];                // directed tests: sample counter, number of beats seen, where and with which rr
  logic got_beat; logic [15:0] got_rr;
  bit got_ok;

  // ---------------------------------------------- helpers (given) ----------------------------------------------
  task automatic do_reset;
    begin rst_n = 0; repeat (2) @(negedge clk); rst_n = 1; @(negedge clk); sn = 0; nb = 0; end
  endtask
  task automatic send_sample(input logic [23:0] v);              // ONE sample, wait for out_valid; remembers every beat it sees (sn, nb, bsn, brr)
    int t;
    begin
      in_data = v; in_valid = 1; @(negedge clk); in_valid = 0;
      t = 0; while (!out_valid && t < 100) begin @(negedge clk); t = t + 1; end
      got_ok = out_valid; got_beat = beat; got_rr = rr;
      if (out_valid && beat && nb < 16) begin bsn[nb] = sn; brr[nb] = rr; nb = nb + 1; end
      sn = sn + 1;
      repeat (3) @(negedge clk);
    end
  endtask
  task automatic check(input integer tag, input logic exp_beat, input logic [15:0] exp_rr);   // compares beat and rr of the last sample
    begin
      checks = checks + 1;
      if (!got_ok) begin errors = errors + 1; if (errors < 10) $display("FAIL check %0d: out_valid never came", tag); end
      else if (got_beat !== exp_beat || got_rr !== exp_rr) begin
        errors = errors + 1; if (errors < 10) $display("FAIL check %0d: got beat=%0d rr=%0d, expected beat=%0d rr=%0d", tag, got_beat, got_rr, exp_beat, exp_rr);
      end
    end
  endtask
  task automatic quiet(input int n);   int k; begin for (k = 0; k < n; k = k + 1) send_sample(24'd0); end endtask
  task automatic peak(input int h);    begin send_sample(h / 2); send_sample(h); send_sample(h / 2); end endtask   // a clean triangle: ONE local peak of height h
  task automatic expect_beats(input integer tag, input integer n);   // after a directed sequence: how many beats were seen?
    begin checks = checks + 1; if (nb != n) begin errors = errors + 1; $display("FAIL check %0d: %0d beats seen, expected %0d", tag, nb, n); end end
  endtask
  task automatic expect_rr(input integer tag, input integer k, input integer v);   // the rr of the k-th beat seen (counting from 0)
    begin checks = checks + 1; if (nb <= k || brr[k] != v) begin errors = errors + 1; $display("FAIL check %0d: beat %0d has rr=%0d, expected %0d", tag, k, (nb > k) ? brr[k] : -1, v); end end
  endtask
  // ----------------------------------------------------------------------------------------------------------------
  initial begin
    $readmemh("tb/vectors/mw.hex", mwv);
    $readmemh("tb/vectors/beat.hex", beatv);
    $readmemh("tb/vectors/rr.hex", rrv);
    repeat (4) @(negedge clk); rst_n = 1; repeat (2) @(negedge clk);

    // TODO 1: Test 1 - the golden vectors
    for (i = 0; i < N; i = i + 1) begin
      send_sample(mwv[i]);
      check(i, beatv[i][0], rrv[i]);
    end
    // TODO 2: Test 2 - directed tests
    //   Write at least THREE directed tests of your own. Use do_reset first. peak(h) sends a clean triangle (one local peak of height h),
    //   quiet(n) sends n zeros. After a directed sequence use expect_beats(tag, n) and expect_rr(tag, k, value). Ideas:
    //    a) two clean peaks of 1000, 100 samples apart:  2 beats, the first has rr = 0 (no previous beat), the second rr = 100.
    //    b) refractory period: peaks 30 samples apart: the second is NOT a beat (too soon), a third peak 100 after the first IS a beat with rr = 100.
    //    c) a small bump (peak of 30 after real beats; the threshold is above 75) must not be a beat.
    //    d) after do_reset the first beat has rr = 0 again.
    //    e) boundary: peaks exactly 50 samples apart (= REFRACT) ARE both beats, the second with rr = 50.

    // a) two clean peaks of 1000, 100 samples apart
    //    peak() is detected on its 3rd sample, so peak + quiet(D-3) + peak puts the two detections D samples apart
    do_reset;
    peak(1000);           check(9001, 1, 16'd0);      // first beat after reset -> rr = 0
    quiet(97);
    peak(1000);           check(9002, 1, 16'd100);
    expect_beats(9003, 2);
    expect_rr(9004, 0, 0);
    expect_rr(9005, 1, 100);

    // b) refractory: a peak 30 samples after a beat is rejected, a peak 100 after the first beat is accepted
    do_reset;
    peak(1000);
    quiet(27);
    peak(1000);           check(9011, 0, 16'd0);      // too soon -> goes to npk, not a beat
    quiet(67);
    peak(1000);           check(9012, 1, 16'd100);    // rr still counted from the first beat
    expect_beats(9013, 2);
    expect_rr(9014, 1, 100);

    // c) a small bump (30) after real beats stays under the threshold (~96), the next real beat still gets the right rr
    do_reset;
    peak(1000);
    quiet(97);
    peak(1000);
    quiet(97);
    peak(30);             check(9021, 0, 16'd0);      // noise bump, not a beat
    quiet(97);
    peak(1000);           check(9022, 1, 16'd200);    // the bump did not reset the counter
    expect_beats(9023, 3);
    expect_rr(9024, 2, 200);

    // d) reset in the middle of a run: the first beat afterwards reports rr = 0 again
    do_reset;
    peak(1000);
    quiet(57);
    do_reset;
    peak(1000);           check(9031, 1, 16'd0);
    expect_beats(9032, 1);
    expect_rr(9033, 0, 0);

    // e) refractory boundary: exactly REFRACT = 50 apart is a beat, 49 apart is not
    do_reset;
    peak(1000);
    quiet(47);
    peak(1000);           check(9041, 1, 16'd50);
    expect_beats(9042, 2);
    expect_rr(9043, 1, 50);
    do_reset;
    peak(1000);
    quiet(46);
    peak(1000);           check(9044, 0, 16'd0);      // 49 samples apart -> too soon
    expect_beats(9045, 1);

    if (errors == 0 && checks >= N) $display("peak_det: PASS (%0d checks)", checks);
    else if (checks < N)            $display("peak_det: INCOMPLETE TESTBENCH (%0d checks done, the golden test alone needs %0d)", checks, N);
    else                            $display("peak_det: FAIL (%0d errors)", errors);
    $finish;
  end
endmodule
