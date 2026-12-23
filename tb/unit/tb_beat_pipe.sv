
`timescale 1ns/1ps
// =====================================================================================================================
// tb_beat_pipe - unit testbench for beat_pipe (the four stages connected).
// Run: bash tools/run_unit.sh beat_pipe
// Test 1: 3000 golden samples.
// Test 2: Clear and replay 300 samples.
// Test 3: Reset and replay 300 samples.
// Additional verification: Output-valid pulse and idle monitoring.
// =====================================================================================================================
module tb_beat_pipe;
  localparam int N = 3000;

  logic clk = 0, rst_n = 0;
  always #5 clk = ~clk;

  logic               in_valid = 0, clear = 0;
  logic signed [15:0] in_data = 0;
  wire                out_valid, beat;
  wire signed  [15:0] filt;
  wire         [23:0] integ;
  wire         [15:0] rr;

  beat_pipe dut (
    .clk(clk),
    .rst_n(rst_n),
    .clear(clear),
    .in_valid(in_valid),
    .in_data(in_data),
    .out_valid(out_valid),
    .filt(filt),
    .integ(integ),
    .beat(beat),
    .rr(rr)
  );

  // Golden test vectors
  logic [15:0] xv    [0:N-1];
  logic [15:0] y1v   [0:N-1];
  logic [23:0] mwv   [0:N-1];
  logic [3:0]  beatv [0:N-1];
  logic [15:0] rrv   [0:N-1];

  integer i, j, errors = 0, checks = 0;

  logic signed [15:0] g_filt;
  logic [23:0] g_integ;
  logic g_beat;
  logic [15:0] g_rr;
  bit got_ok;

  // Send one sample and capture all four outputs.
  // Timeout if out_valid does not arrive within 100 clocks.
  task automatic send_sample(input logic signed [15:0] x);
    int t;
    begin
      in_data = x;
      in_valid = 1;
      @(negedge clk);
      in_valid = 0;

      t = 0;
      while (out_valid !== 1'b1 && t < 100) begin
        @(negedge clk);
        t = t + 1;
      end

      got_ok = (out_valid === 1'b1);
      g_filt = filt;
      g_integ = integ;
      g_beat = beat;
      g_rr = rr;

      // Ensure at least 64 clocks between input samples.
      // Also check that out_valid does not remain high
      // or generate additional pulses during idle.
      repeat (64) begin
        @(negedge clk);

        if (out_valid !== 1'b0) begin
          errors = errors + 1;

          if (errors < 10)
            $display("FAIL check %0d: unexpected out_valid during idle", checks);
        end
      end
    end
  endtask

  // Compare actual outputs against expected outputs.
  task automatic check(
    input integer tag,
    input logic signed [15:0] e_filt,
    input logic [23:0] e_integ,
    input logic e_beat,
    input logic [15:0] e_rr
  );
    begin
      checks = checks + 1;

      if (!got_ok) begin
        errors = errors + 1;
        if (errors < 10)
          $display("FAIL check %0d: out_valid never came", tag);
      end

      else if (g_filt !== e_filt ||
               g_integ !== e_integ ||
               g_beat !== e_beat ||
               g_rr !== e_rr) begin
        errors = errors + 1;

        if (errors < 10)
          $display("FAIL check %0d: got filt=%0d integ=%0d beat=%0d rr=%0d, expected filt=%0d integ=%0d beat=%0d rr=%0d",
                   tag, g_filt, g_integ, g_beat, g_rr,
                   e_filt, e_integ, e_beat, e_rr);
      end
    end
  endtask

  initial begin

    // Load input samples and expected outputs.
    $readmemh("tb/vectors/x.hex", xv);
    $readmemh("tb/vectors/y1.hex", y1v);
    $readmemh("tb/vectors/mw.hex", mwv);
    $readmemh("tb/vectors/beat.hex", beatv);
    $readmemh("tb/vectors/rr.hex", rrv);

    // Initial hardware reset.
    repeat (4) @(negedge clk);
    rst_n = 1;
    repeat (2) @(negedge clk);

    // --------------------------------------------------
    // Test 1: Golden vectors (3000 samples)
    // --------------------------------------------------
    for (i = 0; i < N; i = i + 1) begin
      send_sample(xv[i]);
      check(i, y1v[i], mwv[i], beatv[i][0], rrv[i]);
    end

    // --------------------------------------------------
    // Test 2: Clear and replay (300 samples)
    // Verify that clear removes previous pipeline history.
    // --------------------------------------------------
    clear = 1;
    @(negedge clk);
    clear = 0;

    for (i = 0; i < 300; i = i + 1) begin
      send_sample(xv[i]);
      check(N + i, y1v[i], mwv[i], beatv[i][0], rrv[i]);
    end

    // --------------------------------------------------
    // Test 3: Reset and replay (300 samples)
    // Verify that reset restores the initial pipeline state.
    // --------------------------------------------------
    rst_n = 0;
    repeat (2) @(negedge clk);
    rst_n = 1;

    for (i = 0; i < 300; i = i + 1) begin
      send_sample(xv[i]);
      check(N + 300 + i, y1v[i], mwv[i], beatv[i][0], rrv[i]);
    end

    // Final test result.
    if (errors == 0 && checks >= N)
      $display("beat_pipe: PASS (%0d checks)", checks);
    else if (checks < N)
      $display("beat_pipe: INCOMPLETE TESTBENCH (%0d checks done, the golden test alone needs %0d)", checks, N);
    else
      $display("beat_pipe: FAIL (%0d errors)", errors);

    $finish;
  end
endmodule
