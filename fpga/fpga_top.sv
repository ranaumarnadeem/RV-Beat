// =====================================================================================================================
// fpga_top  -  top level for the Digilent Basys 3 board: connects the SoC to the board's pins.
//   clk100 : 100 MHz board clock              btnC  : centre button = reset          RsRx / RsTx : USB-UART (PC -> FPGA / FPGA -> PC)
//   led[15:0] : led[7:0] = heart rate in binary, led[15] blinks with every beat       seg / an / dp : 7-segment display (heart rate in decimal)
//   Steps: (1) clk_gen makes the 25 MHz system clock;  (2) a reset synchroniser makes a clean reset from the button and the MMCM 'locked' signal;
//          (3) soc_top is the whole computer;  (4) seg7_bpm shows the heart rate.
//   The port names must match basys3.xdc exactly.
// =====================================================================================================================
module fpga_top #(
  parameter int CLKS_PER_BIT = 217,                      // 25 MHz / 115200 baud = 217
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
  output logic [3:0]  an
);
  logic clk25, locked, rst_n;
  clk_gen u_clk (.clk100(clk100), .clk25(clk25), .locked(locked));          // given

  // TODO 1: reset synchroniser
  //   The button is asynchronous: it may change at any moment relative to clk25. Make rst_n (active low) like this:
  //     arst_n = locked & ~btnC                                  (reset while the button is pressed or the clock is not yet stable)
  //     a 2-bit shift register rst_sync, clocked by clk25 and ASYNCHRONOUSLY cleared when arst_n = 0 (always_ff @(posedge clk25 or negedge arst_n)),
  //     shifting in a 1 on every clock:   rst_sync <= {rst_sync[0], 1'b1}        rst_n = rst_sync[1]
  assign rst_n = 1'b0;                                  // placeholder: replace it

  // TODO 2: the computer
  //   Instantiate soc_top (instance name u_soc) with the parameters CLKS_PER_BIT, IMEM_INIT, DMEM_INIT of this module:
  //   .clk(clk25), .rst_n(rst_n), .uart_rx_pin(RsRx), .uart_tx_pin(RsTx), .leds(led)
  assign RsTx = 1'b1;  assign led = 16'b0;               // placeholder: delete these two lines when you instantiate soc_top

  // TODO 3: the display
  //   Instantiate seg7_bpm (name u_seg): .clk(clk25), .bpm(led[7:0]), .seg(seg), .dp(dp), .an(an)
  assign seg = 7'h7F;  assign dp = 1'b1;  assign an = 4'hF;      // placeholder: display off
endmodule
