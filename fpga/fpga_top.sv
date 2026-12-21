`timescale 1ns/1ps
// S20: Nexys A7-100T board wrapper. 100 MHz input, 25 MHz SoC, 115200 baud.
// LED[7:0] is BPM; LED[15] is the firmware heartbeat indicator.
module fpga_top #(
  parameter int CLKS_PER_BIT = 217,
  parameter     IMEM_INIT    = "imem.hex",
  parameter     DMEM_INIT    = "dmem.hex"
) (
  input  logic        clk100,
  input  logic        btnC,
  input  logic        RsRx,
  output logic        RsTx,
  output logic [15:0] led,
  output logic [6:0]  seg,
  output logic        dp,
  output logic [7:0]  an
);
  logic clk25, locked, rst_n;
  wire arst_n = locked & ~btnC;

  clk_gen u_clk (.clk100(clk100), .clk25(clk25), .locked(locked));

  // Assert immediately on button press or loss of MMCM lock. Release only
  // after two clk25 rising edges, so every SoC register leaves reset together.
  (* ASYNC_REG = "TRUE", SHREG_EXTRACT = "NO" *) logic [1:0] rst_sync;
  always_ff @(posedge clk25 or negedge arst_n) begin
    if (!arst_n)
      rst_sync <= 2'b00;
    else
      rst_sync <= {rst_sync[0], 1'b1};
  end
  assign rst_n = rst_sync[1];

  soc_top #(
    .CLKS_PER_BIT(CLKS_PER_BIT),
    .IMEM_INIT(IMEM_INIT),
    .DMEM_INIT(DMEM_INIT)
  ) u_soc (
    .clk(clk25), .rst_n(rst_n),
    .uart_rx_pin(RsRx), .uart_tx_pin(RsTx), .leds(led)
  );

  // Reuse the supplied four-digit driver; disable the four leftmost digits.
  assign an[7:4] = 4'hF;
  seg7_bpm u_seg (
    .clk(clk25), .bpm(led[7:0]), .seg(seg), .dp(dp), .an(an[3:0])
  );
endmodule
