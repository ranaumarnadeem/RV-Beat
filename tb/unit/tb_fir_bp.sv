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
  integer maxlat = 0;                                            // slowest answer seen in Test 1 (clocks)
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

    // ===== Test 1: the 3000 golden vectors (checks 0 .. 2999) =====
    // Every input sample from x.hex must give exactly the number in y1.hex (made by the golden model).
    for (i = 0; i < N; i = i + 1) begin
      send_sample(xv[i], 3);
      check(i, yv[i]);
      if (lat > maxlat) maxlat = lat;                            // remember the slowest answer for the speed test
    end

    // ===== Test 2a: speed - every answer within 40 clocks of in_valid (catches a too-slow design) =====
    checks = checks + 1;
    if (maxlat > 40) begin errors = errors + 1; $display("FAIL speed: slowest answer took %0d clocks (limit 40)", maxlat); end

    // ===== Test 2b: exactly ONE out_valid pulse per sample (catches out_valid held high or extra pulses) =====
    checks = checks + 1;
    if (nvalid != N) begin errors = errors + 1; $display("FAIL pulses: %0d out_valid pulses for %0d samples", nvalid, N); end

    // ===== Test 2c: impulse response (checks 10000 .. 10040) =====
    // Empty history, then 4096 followed by 40 zeros. 4096 * fir_coeff(k) >>> 12 = fir_coeff(k), so output number j must be
    // fir_coeff(j) for j = 0..30 (the impulse walking through all 31 taps), then 0 once it has left the filter.
    // Checks every tap on its own: a missing tap, a wrong coefficient or a logical shift (negative coefficients) shows here.
    do_reset;
    send_sample(16'sd4096, 3);
    check(10000, fir_coeff(0));
    for (j = 1; j <= 40; j = j + 1) begin
      send_sample(16'sd0, 3);
      check(10000 + j, (j <= 30) ? fir_coeff(j) : 16'sd0);
    end

    // ===== Test 2d: saturation (checks 20000, 20001) =====
    // Worst case: every tap gets the largest value with the SAME sign as its coefficient, so all 31 products add up.
    // The OLDEST sample is sent first: the first sample sent ends up at tap 30, the last one at tap 0.
    // The sum is about 5302 * 32767 >>> 12 = 42400, too big for 16 bits: the 31st output must be clipped to +32767.
    do_reset;
    for (j = 30; j >= 0; j = j - 1) send_sample((fir_coeff(j) >= 0) ? 16'sh7FFF : 16'sh8000, 3);   // 7FFF = +32767, 8000 = -32768
    check(20000, 16'sh7FFF);
    // Opposite signs: the sum is about -42400 and must be clipped to -32768 (catches a design without negative saturation).
    do_reset;
    for (j = 30; j >= 0; j = j - 1) send_sample((fir_coeff(j) >= 0) ? 16'sh8000 : 16'sh7FFF, 3);
    check(20001, 16'sh8000);

    // ===== Test 2e: reset in the middle of a calculation (checks 30000, 30001) =====
    // Start a calculation, reset after 10 clocks: the calculation must be abandoned (no out_valid at all) ...
    do_reset;
    nv0 = nvalid;
    in_data = 16'sd1000; in_valid = 1; @(negedge clk); in_valid = 0;
    repeat (10) @(negedge clk);
    rst_n = 0; repeat (2) @(negedge clk); rst_n = 1;
    repeat (60) @(negedge clk);
    checks = checks + 1;
    if (nvalid != nv0) begin errors = errors + 1; $display("FAIL check 30000: out_valid came after a reset in the middle of a calculation"); end
    // ... and the history must be empty: a zero sample now gives 0 (the 1000 is gone; if not, it would give about -26).
    send_sample(16'sd0, 3);
    check(30001, 16'sd0);

    if (errors == 0 && checks >= N) $display("fir_bp: PASS (%0d checks)", checks);
    else if (checks < N)            $display("fir_bp: INCOMPLETE TESTBENCH (%0d checks done, the golden test alone needs %0d)", checks, N);
    else                            $display("fir_bp: FAIL (%0d errors)", errors);
    $finish;
  end
endmodule
