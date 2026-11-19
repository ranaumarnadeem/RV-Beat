`timescale 1ns/1ps
// =====================================================================================================================
// tb_beat_pipe  -  unit testbench for beat_pipe (the four stages connected).        Run:  bash tools/run_unit.sh beat_pipe
//   Test 1: 3000 golden samples (tb/vectors/x.hex -> y1.hex (filt), mw.hex (integ), beat.hex, rr.hex).   Test 2: directed tests of your own.
//   NOTE: this test uses the four stage modules in rtl/yours/ - they must work first (or use the reference files of the instructor).
// =====================================================================================================================
module tb_beat_pipe;
  localparam int N = 3000;
  logic clk = 0, rst_n = 0;
  always #5 clk = ~clk;
  logic               in_valid = 0, clear = 0;
  logic signed [15:0] in_data  = 0;
  wire                out_valid, beat;
  wire  signed [15:0] filt;
  wire  [23:0]        integ;
  wire  [15:0]        rr;
  beat_pipe dut (.clk(clk), .rst_n(rst_n), .clear(clear), .in_valid(in_valid), .in_data(in_data), .out_valid(out_valid),
                 .filt(filt), .integ(integ), .beat(beat), .rr(rr));

  logic [15:0] xv [0:N-1];                                       // golden input
  logic [15:0] y1v [0:N-1];                                      // golden expected filt
  logic [23:0] mwv [0:N-1];                                      // golden expected integ
  logic [3:0]  beatv [0:N-1];                                    // golden expected beat
  logic [15:0] rrv [0:N-1];                                      // golden expected rr
  integer i, j, errors = 0, checks = 0;
  logic signed [15:0] g_filt; logic [23:0] g_integ; logic g_beat; logic [15:0] g_rr;
  bit got_ok;

  // ---------------------------------------------- helpers (given) ----------------------------------------------
  task automatic send_sample(input logic signed [15:0] x);       // ONE sample, wait for out_valid (max 100 clocks), remember all four outputs
    int t;
    begin
      in_data = x; in_valid = 1; @(negedge clk); in_valid = 0;
      t = 0; while (!out_valid && t < 100) begin @(negedge clk); t = t + 1; end
      got_ok = out_valid; g_filt = filt; g_integ = integ; g_beat = beat; g_rr = rr;
      repeat (3) @(negedge clk);
    end
  endtask
  task automatic check(input integer tag, input logic signed [15:0] e_filt, input logic [23:0] e_integ, input logic e_beat, input logic [15:0] e_rr);
    begin
      checks = checks + 1;
      if (!got_ok) begin errors = errors + 1; if (errors < 10) $display("FAIL check %0d: out_valid never came", tag); end
      else if (g_filt !== e_filt || g_integ !== e_integ || g_beat !== e_beat || g_rr !== e_rr) begin
        errors = errors + 1;
        if (errors < 10) $display("FAIL check %0d: got filt=%0d integ=%0d beat=%0d rr=%0d, expected filt=%0d integ=%0d beat=%0d rr=%0d",
                                  tag, g_filt, g_integ, g_beat, g_rr, e_filt, e_integ, e_beat, e_rr);
      end
    end
  endtask
  // ----------------------------------------------------------------------------------------------------------------
  initial begin
    $readmemh("tb/vectors/x.hex", xv);   $readmemh("tb/vectors/y1.hex", y1v);   $readmemh("tb/vectors/mw.hex", mwv);
    $readmemh("tb/vectors/beat.hex", beatv);   $readmemh("tb/vectors/rr.hex", rrv);
    repeat (4) @(negedge clk); rst_n = 1; repeat (2) @(negedge clk);

    // TODO 1: Test 1 - the golden vectors
    //   For every sample i = 0 .. N-1:   send_sample(xv[i]);   check(i, y1v[i], mwv[i], beatv[i][0], rrv[i]);

    // TODO 2: Test 2 - directed tests
    //   Write at least TWO directed tests of your own. Ideas:
    //    a) 'clear': pulse clear for one clock (1 = in_valid is low at that time), then send the first 300 golden samples AGAIN: the outputs must be
    //       exactly the same as the first time (every stage must have forgotten everything).
    //    b) a reset (rst_n = 0 for 2 clocks) in the middle of a stream must do the same as clear.

    if (errors == 0 && checks >= N) $display("beat_pipe: PASS (%0d checks)", checks);
    else if (checks < N)            $display("beat_pipe: INCOMPLETE TESTBENCH (%0d checks done, the golden test alone needs %0d)", checks, N);
    else                            $display("beat_pipe: FAIL (%0d errors)", errors);
    $finish;
  end
endmodule
