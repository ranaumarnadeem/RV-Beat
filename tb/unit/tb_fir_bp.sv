`timescale 1ns/1ps
// =====================================================================================================================
// tb_fir_bp  -  unit testbench for fir_bp.        Run:  bash tools/run_unit.sh fir_bp
//   Test 1: 3000 golden samples (tb/vectors/x.hex -> y1.hex, made by tools/ecg_model.py).
//   Test 2: directed tests of your own (impulse response, saturation, reset in the middle of a calculation, speed).
//   Prints "fir_bp: PASS", "fir_bp: FAIL ..." or "fir_bp: INCOMPLETE TESTBENCH".
// =====================================================================================================================
module tb_fir_bp;
  `include "fir_coeffs.svh"                                      // gives you the function fir_coeff(k)
  localparam int N = 3000;
  logic clk = 0, rst_n = 0;
  always #5 clk = ~clk;                                          // 100 MHz simulation clock
  logic               in_valid = 0;
  logic signed [15:0] in_data  = 0;
  wire                out_valid;
  wire  signed [15:0] out_data;
  fir_bp dut (.clk(clk), .rst_n(rst_n), .in_valid(in_valid), .in_data(in_data), .out_valid(out_valid), .out_data(out_data));

  logic [15:0] xv [0:N-1];                                       // golden input samples
  logic [15:0] yv [0:N-1];                                       // golden expected outputs
  integer i, j, s, errors = 0, checks = 0, nvalid = 0, nv0, lat = 0;
  logic signed [15:0] got;
  bit got_ok;
  always @(posedge clk) if (out_valid) nvalid <= nvalid + 1;     // counts every out_valid pulse (finds spurious ones)

  // ---------------------------------------------- helpers (given) ----------------------------------------------
  task automatic do_reset;                                       // 2 clocks of reset
    begin rst_n = 0; repeat (2) @(negedge clk); rst_n = 1; @(negedge clk); end
  endtask
  task automatic send_sample(input logic signed [15:0] x, input int gap);   // ONE sample, wait for out_valid (max 100 clocks), then 'gap' idle clocks
    int t;
    begin
      in_data = x; in_valid = 1; @(negedge clk); in_valid = 0;
      t = 0; while (!out_valid && t < 100) begin @(negedge clk); t = t + 1; end
      got_ok = out_valid; got = out_data; lat = t + 1;
      repeat (gap) @(negedge clk);
    end
  endtask
  task automatic check(input integer tag, input logic signed [15:0] expected);   // compares 'got' with 'expected'
    begin
      checks = checks + 1;
      if (!got_ok) begin errors = errors + 1; if (errors < 10) $display("FAIL check %0d: out_valid never came", tag); end
      else if (got !== expected) begin errors = errors + 1; if (errors < 10) $display("FAIL check %0d: got %0d, expected %0d", tag, got, expected); end
    end
  endtask
  // ----------------------------------------------------------------------------------------------------------------
  initial begin
    $readmemh("tb/vectors/x.hex", xv);
    $readmemh("tb/vectors/y1.hex", yv);
    repeat (4) @(negedge clk); rst_n = 1; repeat (2) @(negedge clk);

    // TODO 1: Test 1 - the golden vectors
    //   For every sample i = 0 .. N-1:   send_sample(xv[i], 3);   check(i, yv[i]);
    //   Read the two helper tasks above first. 'xv' holds the golden inputs, 'yv' the expected outputs.

    // TODO 2: Test 2 - directed tests
    //   Write at least THREE directed tests of your own. Use do_reset to start each from an empty history. Ideas:
    //    a) impulse response: send 4096, then 40 zeros: the outputs must be fir_coeff(0), fir_coeff(1) ... fir_coeff(30), then 0.
    //    b) saturation: worst-case input - x[n-k] = +32767 where fir_coeff(k) >= 0, else -32768 (send the OLDEST sample first, i.e. k = 30 first):
    //       the 31st output must be +32767. The opposite signs must give -32768.
    //    c) reset in the middle of a calculation: start a sample, reset after 10 clocks, wait 60 clocks: no out_valid may appear (use nvalid),
    //       and the next zero sample must give 0 (the history is gone).
    //    d) speed: out_valid must come within 40 clocks of in_valid (the variable 'lat' is set by send_sample).

    if (errors == 0 && checks >= N) $display("fir_bp: PASS (%0d checks)", checks);
    else if (checks < N)            $display("fir_bp: INCOMPLETE TESTBENCH (%0d checks done, the golden test alone needs %0d)", checks, N);
    else                            $display("fir_bp: FAIL (%0d errors)", errors);
    $finish;
  end
endmodule
