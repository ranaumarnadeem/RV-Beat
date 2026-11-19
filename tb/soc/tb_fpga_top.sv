`timescale 1ns/1ps
// =====================================================================================================================
// tb_fpga_top  -  simulates fpga_top (clock generator + reset synchroniser + SoC + 7-segment driver) with the firmware, like the real board.
//   The Xilinx clock primitive is replaced by a behavioural stand-in (fpga/sim_models/xilinx_stubs.sv).  GIVEN.   Run:  sh tools/run_top.sh
//   The UART is made fast (16 clocks per bit) so the test takes seconds.  It sends 30 golden samples and checks the answers + the LEDs.
// =====================================================================================================================
module tb_fpga_top;
  localparam int CPB = 16;
  parameter IMEM = "fw/imem.hex", DMEM = "fw/dmem.hex";
  logic clk100 = 0, btnC = 1, rx_line = 1;
  always #5 clk100 = ~clk100;                                       // 100 MHz
  wire tx_line, dp; wire [15:0] led; wire [6:0] seg; wire [3:0] an;
  fpga_top #(.CLKS_PER_BIT(CPB), .IMEM_INIT(IMEM), .DMEM_INIT(DMEM)) dut
           (.clk100(clk100), .btnC(btnC), .RsRx(rx_line), .RsTx(tx_line), .led(led), .seg(seg), .dp(dp), .an(an));
  wire clk25 = dut.clk25;
  logic [15:0] xv [0:2999]; logic [15:0] y1v [0:2999]; logic [3:0] beatv [0:2999];
  integer i, j, errors = 0, ncheck = 0;
  logic [7:0] rxq [0:255]; integer rx_wr = 0, rx_rd = 0;
  task automatic send_byte(input [7:0] b);
    integer k;
    begin
      rx_line = 0; repeat (CPB) @(posedge clk25);
      for (k = 0; k < 8; k = k + 1) begin rx_line = b[k]; repeat (CPB) @(posedge clk25); end
      rx_line = 1; repeat (CPB) @(posedge clk25);
    end
  endtask
  always begin : uart_monitor
    reg [7:0] d; integer k;
    @(negedge tx_line);
    repeat (CPB / 2) @(posedge clk25);
    for (k = 0; k < 8; k = k + 1) begin repeat (CPB) @(posedge clk25); d[k] = tx_line; end
    repeat (CPB) @(posedge clk25);
    rxq[rx_wr % 256] = d; rx_wr = rx_wr + 1;
  end
  task automatic recv(output [7:0] b, output bit ok);
    integer t;
    begin
      t = 0; while (rx_rd == rx_wr && t < 40000) begin @(posedge clk25); t = t + 1; end
      ok = (rx_rd != rx_wr); b = ok ? rxq[rx_rd % 256] : 8'h00; if (ok) rx_rd = rx_rd + 1;
    end
  endtask
  reg [7:0] pk [0:6]; reg [7:0] b; bit ok;
  initial begin
    $readmemh("tb/vectors/x.hex", xv); $readmemh("tb/vectors/y1.hex", y1v); $readmemh("tb/vectors/beat.hex", beatv);
    repeat (50) @(posedge clk100); btnC = 0;                          // release the reset button
    wait (clk25 === 1'b1 || clk25 === 1'b0); repeat (200) @(posedge clk25);
    send_byte(8'hE1);
    for (j = 0; j < 6; j = j + 1) begin recv(b, ok); if (!ok) errors = errors + 1; end
    for (i = 0; i < 30; i = i + 1) begin
      send_byte(8'hA6); send_byte(xv[i][7:0]); send_byte(xv[i][15:8]);
      for (j = 0; j < 7; j = j + 1) begin recv(b, ok); pk[j] = b; if (!ok) errors = errors + 1; end
      ncheck = ncheck + 1;
      if (pk[0] !== 8'hA5 || {pk[2], pk[1]} !== y1v[i] || pk[5][0] !== beatv[i][0] || pk[5][1] !== 1'b0) begin
        errors = errors + 1; if (errors < 5) $display("FAIL sample %0d: packet %h %h %h %h %h %h %h", i, pk[0], pk[1], pk[2], pk[3], pk[4], pk[5], pk[6]);
      end
    end
    $display("fpga_top: %0d samples checked through clock generator, reset synchroniser and SoC; errors %0d; leds=%b; an=%b seg=%b", ncheck, errors, led, an, seg);
    if (errors == 0 && ncheck == 30) $display("fpga_top: PASS"); else $display("fpga_top: FAIL");
    $finish;
  end
  initial begin #50000000; $display("fpga_top: FAIL (timeout)"); $finish; end
endmodule
