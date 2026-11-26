`timescale 1ns/1ps
// =====================================================================================================================
// tb_mov_int  -  unit testbench for mov_int.        Run:  bash tools/run_unit.sh mov_int
//   Test 1: 3000 golden samples (tb/vectors/sq.hex -> mw.hex).   Test 2: directed tests of your own.
// =====================================================================================================================
module tb_mov_int;
  localparam int N = 3000;
  logic clk = 0, rst_n = 0;
  always #5 clk = ~clk;
  logic        in_valid = 0;
  logic [23:0] in_data  = 0;
  wire         out_valid;
  wire  [23:0] out_data;
  mov_int dut (.clk(clk), .rst_n(rst_n), .in_valid(in_valid), .in_data(in_data), .out_valid(out_valid), .out_data(out_data));

  logic [23:0] sqv [0:N-1];                                      // golden inputs
  logic [23:0] mwv [0:N-1];                                      // golden expected outputs
  integer i, j, errors = 0, checks = 0;
  logic [23:0] got;
  bit got_ok;

  // ---------------------------------------------- helpers (given) ----------------------------------------------
  task automatic do_reset;
    begin rst_n = 0; repeat (2) @(negedge clk); rst_n = 1; @(negedge clk); end
  endtask
  task automatic send_sample(input logic [23:0] v, input int gap);   // ONE sample, wait for out_valid (max 100 clocks), then 'gap' idle clocks
    int t;
    begin
      in_data = v; in_valid = 1; @(negedge clk); in_valid = 0;
      t = 0; while (!out_valid && t < 100) begin @(negedge clk); t = t + 1; end
      got_ok = out_valid; got = out_data;
      repeat (gap) @(negedge clk);
    end
  endtask
  task automatic check(input integer tag, input logic [23:0] expected);
    begin
      checks = checks + 1;
      if (!got_ok) begin errors = errors + 1; if (errors < 10) $display("FAIL check %0d: out_valid never came", tag); end
      else if (got !== expected) begin errors = errors + 1; if (errors < 10) $display("FAIL check %0d: got %0d, expected %0d", tag, got, expected); end
    end
  endtask
  // ----------------------------------------------------------------------------------------------------------------
  initial begin
    $readmemh("tb/vectors/sq.hex", sqv);
    $readmemh("tb/vectors/mw.hex", mwv);
    repeat (4) @(negedge clk); rst_n = 1; repeat (2) @(negedge clk);

    // TODO 1: Test 1 - the golden vectors
    //   For every sample i = 0 .. N-1:   send_sample(sqv[i], 3);   check(i, mwv[i]);

    // TODO 2: Test 2 - directed tests
    //   Write at least THREE directed tests of your own. Use do_reset to start each from an empty window. Ideas:
    //    a) constant input 1000 for 40 samples: output number n (n = 1..32) is (1000*n) >> 5, and from n = 32 on it stays 1000.
    //    b) largest input 24'hFFFFFF for 40 samples: the sum needs 29 bits; after 32 inputs the output must be 24'hFFFFFF (no overflow!).
    //    c) the window must forget: 32 inputs of 1000, then zeros: the first zero gives (31*1000)>>5 = 968, after 32 zeros the output is 0.
    //    d) after do_reset the old values must be gone.

    if (errors == 0 && checks >= N) $display("mov_int: PASS (%0d checks)", checks);
    else if (checks < N)            $display("mov_int: INCOMPLETE TESTBENCH (%0d checks done, the golden test alone needs %0d)", checks, N);
    else                            $display("mov_int: FAIL (%0d errors)", errors);
    $finish;
  end
endmodule
