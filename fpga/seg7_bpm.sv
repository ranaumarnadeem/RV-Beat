// seg7_bpm - shows the heart rate (0..255) in decimal on the right three digits of the Basys 3 seven-segment display ("---" while it is 0).  GIVEN.
// The four digits share the segment lines, so they are lit one after the other, very fast (the eye sees all of them). Segments and digit selects are active low.
module seg7_bpm (
  input  logic       clk,
  input  logic [7:0] bpm,
  output logic [6:0] seg,       // seg[0] = a ... seg[6] = g
  output logic       dp,
  output logic [3:0] an
);
  logic [15:0] refresh = 16'd0;
  always_ff @(posedge clk) refresh <= refresh + 16'd1;
  wire [1:0] sel = refresh[15:14];                        // which digit is lit now
  wire [3:0] hundreds = bpm / 100;
  wire [3:0] tens     = (bpm % 100) / 10;
  wire [3:0] ones     = bpm % 10;
  logic [3:0] digit; logic blank;
  always_comb begin
    an = 4'b1111; digit = 4'd0; blank = 1'b0;
    case (sel)
      2'd0: begin an = 4'b1110; digit = ones; end
      2'd1: begin an = 4'b1101; digit = tens;     blank = (bpm < 10); end
      2'd2: begin an = 4'b1011; digit = hundreds; blank = (bpm < 100); end
      default: begin an = 4'b0111; blank = 1'b1; end
    endcase
  end
  always_comb begin
    if (bpm == 8'd0 && sel != 2'd3) seg = 7'b0111111;     // "-"
    else if (blank)                 seg = 7'b1111111;
    else case (digit)
      4'd0: seg = 7'b1000000;  4'd1: seg = 7'b1111001;  4'd2: seg = 7'b0100100;  4'd3: seg = 7'b0110000;  4'd4: seg = 7'b0011001;
      4'd5: seg = 7'b0010010;  4'd6: seg = 7'b0000010;  4'd7: seg = 7'b1111000;  4'd8: seg = 7'b0000000;  default: seg = 7'b0010000;
    endcase
  end
  assign dp = 1'b1;                                       // decimal point off
endmodule
