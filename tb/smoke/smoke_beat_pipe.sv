`timescale 1ns/1ps
// smoke_beat_pipe - feeds the first 400 golden samples to beat_pipe and PRINTS the answers (one line per sample).  GIVEN.
// tools/run_smoke.sh beat_pipe  compares the printout with the golden model and shows the first difference.  This is NOT the full test (that is the
// verification student's testbench): it only tells you whether your module is roughly right.
module smoke_beat_pipe;
  localparam int N = 3000, K = 400;
  logic clk = 0, rst_n = 0;
  always #5 clk = ~clk;
  logic in_valid = 0, clear = 0; logic signed [15:0] in_data = 0;
  wire out_valid, beat; wire signed [15:0] filt; wire [23:0] integ; wire [15:0] rr;
  beat_pipe dut (.clk(clk), .rst_n(rst_n), .clear(clear), .in_valid(in_valid), .in_data(in_data), .out_valid(out_valid), .filt(filt), .integ(integ), .beat(beat), .rr(rr));
  logic [15:0] inv [0:N-1];
  integer i, t;
  initial begin
    $readmemh("tb/vectors/x.hex", inv);
    repeat (4) @(negedge clk); rst_n = 1; repeat (2) @(negedge clk);
    for (i = 0; i < K; i = i + 1) begin
      in_data = inv[i]; in_valid = 1; @(negedge clk); in_valid = 0;
      t = 0; while (!out_valid && t < 100) begin @(negedge clk); t = t + 1; end
      if (out_valid) $display("S %0d %0d %0d %0d %0d", i, filt, integ, beat, rr);
      else           $display("S %0d TIMEOUT", i);
      repeat (3) @(negedge clk);
    end
    $finish;
  end
endmodule
