`include "rvd_defs.svh"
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
//TODO 1: derivative and square
    //   d  = (2*y[n] + y[n-1] - y[n-3] - 2*y[n-4]) >>> 3     (y[n] is in_data; 32'(x) widens a signed value to 32 bits)
    //   sq = d * d
  d =
    (( $signed(in_data) <<< 1 ) +
      $signed(y1) -
      $signed(y3) -
      ( $signed(y4) <<< 1 )) >>> 3;
  sq = d * d;      
  end
  always_ff @(posedge clk) begin
    out_valid <= 1'b0;
    if (!rst_n) begin
      y1 <= 16'sd0; y2 <= 16'sd0; y3 <= 16'sd0; y4 <= 16'sd0; out_data <= 24'd0;
    end else if (in_valid) begin
// TODO 2: Output Logic
      if (sq > 32'sd16777215)
       out_data <= 24'hFFFFFF;
      else
       out_data <= sq[23:0];

    out_valid <= 1'b1; 
// TODO 3: move the history
      y4 <= y3;  y3 <= y2;  y2 <= y1;  y1 <= in_data;
    end
  end
endmodule
