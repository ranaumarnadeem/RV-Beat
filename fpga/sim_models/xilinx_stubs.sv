// xilinx_stubs.sv - behavioural stand-ins for two Xilinx primitives, ONLY for simulation (Icarus / Verilator).  Do NOT add this file to Vivado.  GIVEN.
module BUFG (input logic I, output logic O);
  assign O = I;
endmodule
module MMCME2_BASE #(
  parameter string BANDWIDTH = "OPTIMIZED", parameter real CLKIN1_PERIOD = 10.0, parameter int DIVCLK_DIVIDE = 1, parameter real CLKFBOUT_MULT_F = 8.0,
  parameter real CLKFBOUT_PHASE = 0.0, parameter real CLKOUT0_DIVIDE_F = 32.0, parameter real CLKOUT0_DUTY_CYCLE = 0.5, parameter real CLKOUT0_PHASE = 0.0,
  parameter real REF_JITTER1 = 0.0, parameter string STARTUP_WAIT = "FALSE"
) (
  input  logic CLKIN1, input logic CLKFBIN, output logic CLKFBOUT, output logic CLKOUT0, output logic LOCKED, input logic PWRDWN, input logic RST
);
  localparam int HALF = int'(CLKOUT0_DIVIDE_F / CLKFBOUT_MULT_F / 2.0);      // input clocks per half output period (25 MHz from 100 MHz: 2)
  integer cnt = 0, lockcnt = 0;
  logic out = 1'b0;
  assign CLKFBOUT = CLKIN1;
  always @(posedge CLKIN1) begin
    cnt <= cnt + 1;
    if (cnt == HALF - 1) begin cnt <= 0; out <= ~out; end
    if (lockcnt < 50) lockcnt <= lockcnt + 1;
  end
  assign CLKOUT0 = out;
  assign LOCKED  = (lockcnt >= 50);
endmodule
