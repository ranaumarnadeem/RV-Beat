// soc_periph - the "ordinary" peripherals of the SoC: UART registers (with an 8-byte receive FIFO), cycle timer, LEDs.  GIVEN.
//   0x2000_0000 UART_TX     write: send the byte in wdata[7:0]
//   0x2000_0004 UART_RX     read : oldest received byte (reading removes it from the FIFO)
//   0x2000_0008 UART_STATUS read : bit0 = 1 when the transmitter is ready for a new byte, bit1 = 1 when a received byte is waiting
//   0x3000_0000 TIMER       read : free-running clock cycle counter (starts at 0 after reset); a write sets it back to 0
//   0x4000_0000 LEDS        write/read: the 16 LEDs
// It answers for every address that is not data memory (soc_top must make sure it is only 'selected' for its own regions).
module soc_periph (
  input  logic        clk,
  input  logic        rst_n,
  input  logic [31:0] addr,
  input  logic [31:0] wdata,
  input  logic [3:0]  wstrb,
  input  logic        re,
  output logic [31:0] rdata,
  output logic        tx_start,
  output logic [7:0]  tx_data,
  input  logic        tx_busy,
  input  logic        rx_valid,
  input  logic [7:0]  rx_data,
  output logic [15:0] leds
);
  wire [3:0] region = addr[31:28];
  wire [1:0] r      = addr[3:2];
  logic [7:0] fifo [0:7];
  logic [2:0] wr_ptr, rd_ptr;
  logic [3:0] count;
  logic [31:0] cycles;
  logic [15:0] leds_r;
  wire rx_pop  = (region == 4'h2) && (r == 2'd1) && re && (count != 4'd0);
  wire rx_push = rx_valid && (count != 4'd8);
  assign tx_start = (region == 4'h2) && (r == 2'd0) && wstrb[0];
  assign tx_data  = wdata[7:0];
  assign leds     = leds_r;
  always_comb begin
    rdata = 32'b0;
    case (region)
      4'h2: case (r)
              2'd1:    rdata = {24'b0, fifo[rd_ptr]};
              2'd2:    rdata = {30'b0, (count != 4'd0), ~tx_busy};
              default: rdata = 32'b0;
            endcase
      4'h3: rdata = cycles;
      4'h4: rdata = {16'b0, leds_r};
      default: rdata = 32'b0;
    endcase
  end
  always_ff @(posedge clk) begin
    if (!rst_n) begin
      wr_ptr <= 3'd0; rd_ptr <= 3'd0; count <= 4'd0; cycles <= 32'd0; leds_r <= 16'd0;
    end else begin
      cycles <= cycles + 32'd1;
      if (rx_push) begin fifo[wr_ptr] <= rx_data; wr_ptr <= wr_ptr + 3'd1; end
      if (rx_pop)  rd_ptr <= rd_ptr + 3'd1;
      count <= count + {3'b0, rx_push} - {3'b0, rx_pop};
      if ((region == 4'h3) && wstrb[0]) cycles <= 32'd0;
      if ((region == 4'h4) && wstrb[0]) leds_r[7:0]  <= wdata[7:0];
      if ((region == 4'h4) && wstrb[1]) leds_r[15:8] <= wdata[15:8];
    end
  end
endmodule
