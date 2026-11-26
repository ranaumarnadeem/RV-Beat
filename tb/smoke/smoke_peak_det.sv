`timescale 1ns/1ps
// smoke_peak_det - feeds the first 400 golden samples to peak_det and PRINTS the answers (one line per sample).  GIVEN.
// tools/run_smoke.sh peak_det  compares the printout with the golden model and shows the first difference.  This is NOT the full test (that is the
// verification student's testbench): it only tells you whether your module is roughly right.
module smoke_peak_det;
  localparam int N = 3000, K = 400;
  logic clk = 0, rst_n = 0;
  always #5 clk = ~clk;
  logic in_valid = 0; logic [23:0] in_data = 0;
  wire out_valid, beat; wire [15:0] rr;
  peak_det dut (.clk(clk), .rst_n(rst_n), .in_valid(in_valid), .in_data(in_data), .out_valid(out_valid), .beat(beat), .rr(rr));
  logic [23:0] inv [0:N-1];
  integer i, t;
  initial begin
    $readmemh("tb/vectors/mw.hex", inv);
    repeat (4) @(negedge clk); rst_n = 1; repeat (2) @(negedge clk);
    for (i = 0; i < K; i = i + 1) begin
      in_data = inv[i]; in_valid = 1; @(negedge clk); in_valid = 0;
      t = 0; while (!out_valid && t < 100) begin @(negedge clk); t = t + 1; end
      if (out_valid) $display("S %0d %0d %0d", i, beat, rr);
      else           $display("S %0d TIMEOUT", i);
      repeat (3) @(negedge clk);
    end
    $finish;
  end
endmodule
