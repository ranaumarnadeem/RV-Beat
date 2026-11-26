// clk_gen - makes the 25 MHz system clock from the 100 MHz board clock with the FPGA's clock-management tile (MMCM).  GIVEN.
//   The single-cycle processor needs a slow clock: its longest path (fetch -> decode -> register read -> multiply -> memory -> write back) is about 25 ns.
//   If timing fails at 25 MHz, set CLK_DIV = 40.0 (20 MHz) here and CLKS_PER_BIT = 174 in fpga_top.sv.
//   VCO = 100 MHz * 8 = 800 MHz (allowed range 600 - 1200 MHz), output = 800 MHz / CLK_DIV.
module clk_gen #(
  parameter real CLK_DIV = 32.0
) (
  input  logic clk100,
  output logic clk25,
  output logic locked
);
  logic clkfb, clkfb_bufg, clk_raw;
  MMCME2_BASE #(
    .BANDWIDTH("OPTIMIZED"), .CLKIN1_PERIOD(10.0), .DIVCLK_DIVIDE(1), .CLKFBOUT_MULT_F(8.0), .CLKFBOUT_PHASE(0.0),
    .CLKOUT0_DIVIDE_F(CLK_DIV), .CLKOUT0_DUTY_CYCLE(0.5), .CLKOUT0_PHASE(0.0), .REF_JITTER1(0.0), .STARTUP_WAIT("FALSE")
  ) u_mmcm (
    .CLKIN1(clk100), .CLKFBIN(clkfb_bufg), .CLKFBOUT(clkfb), .CLKOUT0(clk_raw), .LOCKED(locked), .PWRDWN(1'b0), .RST(1'b0)
  );
  BUFG u_fb  (.I(clkfb),   .O(clkfb_bufg));
  BUFG u_out (.I(clk_raw), .O(clk25));
endmodule
