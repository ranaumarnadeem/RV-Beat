// uart_tx - UART transmitter, 8N1.  Pulse 'start' for one clock (while busy = 0) with the byte on 'data'. GIVEN.
module uart_tx #(parameter int CLKS_PER_BIT = 217) (
  input  logic       clk,
  input  logic       rst_n,
  input  logic       start,
  input  logic [7:0] data,
  output logic       busy,
  output logic       tx
);
  logic [15:0] cnt;
  logic [3:0]  nbit;
  logic [9:0]  shreg;                       // {stop, data[7:0], start}
  always_ff @(posedge clk) begin
    if (!rst_n) begin
      busy <= 1'b0; tx <= 1'b1; cnt <= 16'd0; nbit <= 4'd0; shreg <= 10'h3FF;
    end else if (!busy) begin
      tx <= 1'b1;
      if (start) begin
        shreg <= {1'b1, data, 1'b0}; busy <= 1'b1; cnt <= CLKS_PER_BIT - 1; nbit <= 4'd0; tx <= 1'b0;
      end
    end else begin
      if (cnt == 16'd0) begin
        cnt <= CLKS_PER_BIT - 1;
        if (nbit == 4'd9) begin busy <= 1'b0; end
        else begin nbit <= nbit + 4'd1; tx <= shreg[nbit + 4'd1]; end
      end else cnt <= cnt - 16'd1;
    end
  end
endmodule
