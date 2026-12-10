`include "rvd_defs.svh"
// =====================================================================================================================
// soc_top  -  SoC top level  (INTEGRATION task).
//   Instances (names are fixed): core_top u_core, imem u_imem, dmem u_dmem, soc_periph u_periph, beat_periph u_beat, uart_tx u_tx, uart_rx u_rx.
//   Memory map:  IMEM 0x0000_0000 (8 KB, instruction fetch only) | DMEM 0x1000_0000 (8 KB) | UART 0x2000_0000 | TIMER 0x3000_0000
//                | GPIO/LEDs 0x4000_0000 | BEAT 0x5000_0000
//   dmem_sel = (dbus_addr[31:28] == 4'h1);   beat_sel = (dbus_addr[31:28] == 4'h5).
//   dmem gets wstrb only when dmem_sel;  beat_periph gets wstrb and re only when beat_sel;  soc_periph gets them only when neither is selected.
//   dbus_rdata = dmem_sel ? dmem rdata : beat_sel ? beat_periph rdata : soc_periph rdata.
//   CLKS_PER_BIT goes to uart_tx and uart_rx; the INIT files go to imem/dmem. Depths: imem 2048 words (8 KB), dmem 2048 words (8 KB).
// =====================================================================================================================
// ---- PORTS ARE FIXED: do not rename, reorder, resize or add ports. Fill in every TODO. ----
module soc_top #(
  parameter int CLKS_PER_BIT = 217,
  parameter     IMEM_INIT    = "imem.hex",
  parameter     DMEM_INIT    = "dmem.hex"
) (
  input  logic        clk,
  input  logic        rst_n,
  input  logic        uart_rx_pin,
  output logic        uart_tx_pin,
  output logic [15:0] leds
);
  logic [31:0] imem_addr, imem_rdata, dbus_addr, dbus_wdata, dbus_rdata, dmem_rdata, periph_rdata, beat_rdata;
  logic [3:0]  dbus_wstrb;
  logic        dbus_re, tx_start, tx_busy, rx_valid;
  logic [7:0]  tx_data, rx_data;
  wire dmem_sel = (dbus_addr[31:28] == 4'h1);
  wire beat_sel = (dbus_addr[31:28] == 4'h5);
  // ---- given: processor, memories and UART ----
  core_top u_core (.clk(clk), .rst_n(rst_n), .imem_addr(imem_addr), .imem_rdata(imem_rdata), .dbus_addr(dbus_addr), .dbus_wdata(dbus_wdata),
                   .dbus_wstrb(dbus_wstrb), .dbus_re(dbus_re), .dbus_rdata(dbus_rdata));
  imem #(.DEPTH_WORDS(2048), .INIT_FILE(IMEM_INIT)) u_imem (.addr(imem_addr), .rdata(imem_rdata));
  dmem #(.DEPTH_WORDS(2048), .INIT_FILE(DMEM_INIT)) u_dmem (.clk(clk), .addr(dbus_addr), .wdata(dbus_wdata),
                   .wstrb(dbus_wstrb & {4{dmem_sel}}), .rdata(dmem_rdata));
  uart_tx #(.CLKS_PER_BIT(CLKS_PER_BIT)) u_tx (.clk(clk), .rst_n(rst_n), .start(tx_start), .data(tx_data), .busy(tx_busy), .tx(uart_tx_pin));
  uart_rx #(.CLKS_PER_BIT(CLKS_PER_BIT)) u_rx (.clk(clk), .rst_n(rst_n), .rx(uart_rx_pin), .valid(rx_valid), .data(rx_data));
  // TODO 1: the beat peripheral
  //   Instantiate beat_periph (instance name u_beat) on the data bus: .addr(dbus_addr), .wdata(dbus_wdata), .rdata(beat_rdata),
  //   and give it .wstrb and .re only when beat_sel is 1 (AND them with beat_sel).
  beat_periph u_beat (.clk(clk), .rst_n(rst_n), .addr(dbus_addr), .wdata(dbus_wdata),
                    .wstrb(dbus_wstrb & {4{beat_sel}}), .re(dbus_re & beat_sel), .rdata(beat_rdata));
  // TODO 2: the ordinary peripherals
  //   soc_periph must only see writes/reads that are NOT for data memory and NOT for the beat peripheral:
  //   wstrb & {4{~dmem_sel & ~beat_sel}}   and   re & ~dmem_sel & ~beat_sel.
  soc_periph u_periph (.clk(clk), .rst_n(rst_n), .addr(dbus_addr), .wdata(dbus_wdata), .wstrb(dbus_wstrb & {4{~dmem_sel & ~beat_sel}}),
      .re(dbus_re & ~dmem_sel & ~beat_sel), .rdata(periph_rdata), .tx_start(tx_start), .tx_data(tx_data), .tx_busy(tx_busy),
      .rx_valid(rx_valid), .rx_data(rx_data), .leds(leds));
  // TODO 3: the read-data multiplexer
  //   dbus_rdata = dmem_sel ? dmem_rdata : beat_sel ? beat_rdata : periph_rdata;
  assign dbus_rdata = dmem_sel ? dmem_rdata : beat_sel ? beat_rdata : periph_rdata;
endmodule
