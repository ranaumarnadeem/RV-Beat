// uart_rx - UART receiver, 8N1.  'valid' is high for one clock when a byte has arrived on 'data'. GIVEN.
module uart_rx #(parameter int CLKS_PER_BIT = 217) (
  input  logic       clk,
  input  logic       rst_n,
  input  logic       rx,
  output logic       valid,
  output logic [7:0] data
);
  typedef enum logic [1:0] {IDLE, START, DATA, STOP} state_t;
  state_t      state;
  logic        rx_s1, rx_s2;                // two flip-flops: brings the asynchronous pin into the clock domain
  logic [15:0] cnt;
  logic [2:0]  nbit;
  logic [7:0]  shreg;
  always_ff @(posedge clk) begin
    rx_s1 <= rx; rx_s2 <= rx_s1;
    valid <= 1'b0;
    if (!rst_n) begin
      state <= IDLE; cnt <= 16'd0; nbit <= 3'd0; shreg <= 8'd0; data <= 8'd0; rx_s1 <= 1'b1; rx_s2 <= 1'b1;
    end else begin
      case (state)
        IDLE:  if (!rx_s2) begin state <= START; cnt <= (CLKS_PER_BIT / 2); end
        START: if (cnt == 16'd0) begin
                 if (!rx_s2) begin state <= DATA; cnt <= CLKS_PER_BIT - 1; nbit <= 3'd0; end
                 else state <= IDLE;                       // glitch, not a real start bit
               end else cnt <= cnt - 16'd1;
        DATA:  if (cnt == 16'd0) begin
                 shreg <= {rx_s2, shreg[7:1]};             // LSB first
                 cnt <= CLKS_PER_BIT - 1;
                 if (nbit == 3'd7) state <= STOP; else nbit <= nbit + 3'd1;
               end else cnt <= cnt - 16'd1;
        STOP:  if (cnt == 16'd0) begin
                 if (rx_s2) begin data <= shreg; valid <= 1'b1; end
                 state <= IDLE;
               end else cnt <= cnt - 16'd1;
      endcase
    end
  end
endmodule
