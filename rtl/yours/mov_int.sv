`include "rvd_defs.svh"
// =====================================================================================================================
// mov_int  -  moving-window integrator: the average of the last 32 inputs.
//   Input : in_valid + in_data (unsigned 24-bit).
//   Output: out_valid + out_data (unsigned 24-bit), ONE clock after in_valid.
//   Maths (exactly as tools/ecg_model.py):   out_data = (sum of the latest 32 inputs, INCLUDING the one that just arrived) >> 5
//   Before the first 32 inputs have arrived the missing ones count as 0. The window only moves when in_valid = 1. Reset clears it.
//   Hint: keep a running sum:   sum_next = sum + new_input - oldest_input     with a 32-entry circular buffer.
// =====================================================================================================================
// ---- PORTS ARE FIXED: do not rename, reorder, resize or add ports. Fill in every TODO. ----
module mov_int (
  input  logic        clk,
  input  logic        rst_n,
  input  logic        in_valid,
  input  logic [23:0] in_data,
  output logic        out_valid,
  output logic [23:0] out_data
);
  logic [23:0] win [0:31];                   // the last 32 inputs (circular buffer)
  logic [4:0]  idx;                          // where the oldest input is (and where the new one goes)
  logic [28:0] sum, sum_n;                   // running sum (32 values of 24 bits need 29 bits)
  integer i;
  always_comb begin
    // TODO 1: running sum
    //   sum_n = sum + the new input - the oldest input (win[idx]).   Widen with {5'b0, ...} so nothing overflows.
    sum_n = sum + {5'b0, in_data} - {5'b0, win[idx]};
  end
  always_ff @(posedge clk) begin
    out_valid <= 1'b0;
    if (!rst_n) begin
      idx <= 5'd0; sum <= 29'd0; out_data <= 24'd0;
      for (i = 0; i < 32; i = i + 1) win[i] <= 24'd0;
    end else if (in_valid) begin
      // TODO 2: update the window
      //   Store the new input in win[idx];  idx <= idx + 1;  sum <= sum_n;
      win[idx] <= in_data;
      idx      <= idx + 5'd1;
      sum      <= sum_n;
      // TODO 3: the output
      //   out_data <= sum_n >> 5  (that is bits [28:5]);  out_valid <= 1;
      out_data  <= sum_n[28:5];
      out_valid <= 1'b1;
    end
  end
endmodule