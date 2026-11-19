`timescale 1ns/1ps
// =====================================================================================================================
// tb_deriv_sq  -  unit testbench for deriv_sq.        Run:  bash tools/run_unit.sh deriv_sq
//   Test 1: 3000 golden samples (tb/vectors/y1.hex -> sq.hex).   Test 2: directed tests of your own.
// =====================================================================================================================
module tb_deriv_sq;
  localparam int N = 3000;
  logic clk = 0, rst_n = 0;
  always #5 clk = ~clk;
  logic               in_valid = 0;
  logic signed [15:0] in_data  = 0;
  wire                out_valid;
  wire  [23:0]        out_data;
  deriv_sq dut (.clk(clk), .rst_n(rst_n), .in_valid(in_valid), .in_data(in_data), .out_valid(out_valid), .out_data(out_data));

  logic [15:0] yv  [0:N-1];                                      // golden inputs  (the filtered samples)
  logic [23:0] sqv [0:N-1];                                      // golden expected outputs
  integer i, j, errors = 0, checks = 0;
  logic [23:0] got;
  bit got_ok;

  // ---------------------------------------------- helpers (given) ----------------------------------------------
  task automatic do_reset;
    begin rst_n = 0; repeat (2) @(negedge clk); rst_n = 1; @(negedge clk); end
  endtask
  task automatic send_sample(input logic signed [15:0] y, input int gap);   // ONE sample, wait for out_valid (max 100 clocks), then 'gap' idle clocks
    int t;
    begin
      in_data = y; in_valid = 1; @(negedge clk); in_valid = 0;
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
    $readmemh("tb/vectors/y1.hex", yv);
    $readmemh("tb/vectors/sq.hex", sqv);
    repeat (4) @(negedge clk); rst_n = 1; repeat (2) @(negedge clk);

    // TODO 1: Test 1 - the golden vectors
    //   For every sample i = 0 .. N-1:   send_sample(yv[i], 3);   check(i, sqv[i]);

    // TODO 2: Test 2 - directed tests
    //   Write at least THREE directed tests of your own. Use do_reset to start each from an empty history. Ideas:
    //    a) saturation: a first input of +32767 gives d = 8191, d*d is far above 24 bits: the output must be 24'hFFFFFF.
    //    b) negative numbers and rounding: a first input of -1 gives d = -1 (arithmetic shift rounds DOWN) so the output is 1 (not 0!).
    //    c) impulse response: input 8 followed by zeros must give 4, 1, 0, 1, 4, 0, 0  (checks every tap of the derivative).
    //    d) the history only moves with in_valid: send 100, wait 20 idle clocks, send 0: d = 100 >>> 3 = 12, output 144.

    if (errors == 0 && checks >= N) $display("deriv_sq: PASS (%0d checks)", checks);
    else if (checks < N)            $display("deriv_sq: INCOMPLETE TESTBENCH (%0d checks done, the golden test alone needs %0d)", checks, N);
    else                            $display("deriv_sq: FAIL (%0d errors)", errors);
    $finish;
  end
endmodule
