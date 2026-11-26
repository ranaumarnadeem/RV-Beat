`include "rvd_defs.svh"
// =====================================================================================================================
// deriv_sq  -  five-point derivative followed by squaring (emphasises the steep QRS complex).
//   Input : in_valid + in_data (signed 16-bit, the filtered sample y[n]).
//   Output: out_valid + out_data (unsigned 24-bit), ONE clock after in_valid.
//   Maths (exactly as tools/ecg_model.py):
//       d        = (2*y[n] + y[n-1] - y[n-3] - 2*y[n-4]) >>> 3          (arithmetic shift; y[n-k] = k samples earlier, 0 before the start)
//       out_data = min(d * d, 16777215)                                  (d*d is never negative; limit it to 24 bits)
//   The history only moves when in_valid = 1. Reset clears the history.
// =====================================================================================================================
// ---- PORTS ARE FIXED: do not rename, reorder, resize or add ports. Fill in every TODO. ----
module deriv_sq (
  input  logic               clk,
  input  logic               rst_n,
  input  logic               in_valid,
  input  logic signed [15:0] in_data,
  output logic               out_valid,
  output logic [23:0]        out_data
);
  logic signed [15:0] y1, y2, y3, y4;                        // y[n-1] ... y[n-4]
  logic signed [31:0] d, sq;
  always_comb begin
    // TODO 1: derivative and square
    //   d  = (2*y[n] + y[n-1] - y[n-3] - 2*y[n-4]) >>> 3     (y[n] is in_data; 32'(x) widens a signed value to 32 bits)
    //   sq = d * d
    d = 32'sd0; sq = 32'sd0;                         // placeholder: delete these two lines when you write TODO 1
  end
  always_ff @(posedge clk) begin
    out_valid <= 1'b0;
    if (!rst_n) begin
      y1 <= 16'sd0; y2 <= 16'sd0; y3 <= 16'sd0; y4 <= 16'sd0; out_data <= 24'd0;
    end else if (in_valid) begin
      // TODO 2: the output
      //   out_data <= sq limited to 16777215 (24 bits);  out_valid <= 1;
      // TODO 3: move the history
      //   y4 <= y3;  y3 <= y2;  y2 <= y1;  y1 <= in_data;
    end
  end
endmodule
