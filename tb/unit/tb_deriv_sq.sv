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
    // my extra helpers
  task automatic check_idle(input int n);           // out_valid must stay 0 when nothing is sent
    begin
      repeat (n) begin
        @(negedge clk); checks = checks + 1;
        if (out_valid) begin errors = errors + 1; if (errors < 10) $display("FAIL idle: out_valid high without in_valid"); end
      end
    end
  endtask

  task automatic random_test(input int count, input int seed0);   // own reference model inside the testbench
    integer seed, hy0, hy1, hy2, hy3, hy4, d, k;
    longint dd;
    logic signed [15:0] y;
    logic [23:0] want;
    begin
      seed = seed0; hy0 = 0; hy1 = 0; hy2 = 0; hy3 = 0; hy4 = 0;
      do_reset;
      for (k = 0; k < count; k = k + 1) begin
        y = $random(seed);
        if (k % 3 == 0) y = y >>> 6;                // mix of small and large values
        hy4 = hy3; hy3 = hy2; hy2 = hy1; hy1 = hy0; hy0 = y;
        d  = (2*hy0 + hy1 - hy3 - 2*hy4) >>> 3;
        dd = d; dd = dd * dd;
        want = (dd > 16777215) ? 24'hFFFFFF : dd[23:0];
        send_sample(y, k % 4);
        check(20000 + k, want);
      end
    end
  endtask
  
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
    
        $dumpfile("w.vcd"); $dumpvars;                  // for GTKWave (do not commit w.vcd)

    // Test 1: golden vectors
    for (i = 0; i < N; i = i + 1) begin
      send_sample(yv[i], 3);
      check(i, sqv[i]);
    end

    // Test 2: directed tests
    // a) saturation: first input +32767 -> d = 8191 -> d*d > 24 bit -> FFFFFF
    do_reset; send_sample(16'sd32767, 3);  check(10001, 24'hFFFFFF);
    //    most negative input: d = -8192 -> also saturates
    do_reset; send_sample(-16'sd32768, 3); check(10002, 24'hFFFFFF);

    // b) negative numbers / rounding down: -1 -> d = -1 -> output 1 (not 0)
    do_reset; send_sample(-16'sd1, 3);     check(10003, 24'd1);

    // c) impulse response of the derivative: 8, 0, 0, ... -> 4,1,0,1,4,0,0
    do_reset;
    send_sample(16'sd8, 1); check(10010, 24'd4);
    send_sample(16'sd0, 1); check(10011, 24'd1);
    send_sample(16'sd0, 1); check(10012, 24'd0);
    send_sample(16'sd0, 1); check(10013, 24'd1);
    send_sample(16'sd0, 1); check(10014, 24'd4);
    send_sample(16'sd0, 1); check(10015, 24'd0);
    send_sample(16'sd0, 1); check(10016, 24'd0);

    // d) history moves only with in_valid, junk on in_data while idle must be ignored
    do_reset;
    send_sample(16'sd100, 0); check(10020, 24'd625);       // d = 200>>>3 = 25
    in_data = 16'sd5000; repeat (20) @(negedge clk);        // idle, in_valid = 0
    send_sample(16'sd0, 0);   check(10021, 24'd144);        // d = 100>>>3 = 12

    // e) saturation boundary (d = 4095 -> 16769025, d = 4096 -> saturate)
    do_reset; send_sample(16'sd16380, 3);  check(10030, 24'd16769025);
    do_reset; send_sample(16'sd16384, 3);  check(10031, 24'hFFFFFF);
    do_reset; send_sample(-16'sd16381, 3); check(10032, 24'hFFFFFF);   // -32762>>>3 = -4096 (rounds down)
    do_reset; send_sample(-16'sd16380, 3); check(10033, 24'd16769025); // -32760>>>3 = -4095

    // f) reset must clear the history
    do_reset; send_sample(16'sd1000, 1); send_sample(16'sd2000, 1); send_sample(16'sd3000, 1);
    do_reset;
    send_sample(16'sd8, 1); check(10040, 24'd4);
    send_sample(16'sd0, 1); check(10041, 24'd1);

    // g) out_valid must not appear by itself
    do_reset; check_idle(20);

    // h) random test against a reference model written in this testbench
    random_test(500, 32'h1234);

    if (errors == 0 && checks >= N) $display("deriv_sq: PASS (%0d checks)", checks);
    else if (checks < N)            $display("deriv_sq: INCOMPLETE TESTBENCH (%0d checks done, the golden test alone needs %0d)", checks, N);
    else                            $display("deriv_sq: FAIL (%0d errors)", errors);
    $finish;
  end
endmodule
