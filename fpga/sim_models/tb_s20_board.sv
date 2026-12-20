`timescale 1ns/1ps
// S20: reset/clock and Nexys eight-anode/display wiring checks.
module tb_s20_board;
  logic clk100 = 0, btnC = 1;
  always #5 clk100 = ~clk100;
  wire RsTx, dp;
  wire [15:0] led;
  wire [6:0] seg;
  wire [7:0] an;
  integer checks = 0;
  logic [15:0] display_leds = 0;
  time previous_edge;
  fpga_top #(.IMEM_INIT(""), .DMEM_INIT("")) dut (
    .clk100(clk100), .btnC(btnC), .RsRx(1'b1), .RsTx(RsTx),
    .led(led), .seg(seg), .dp(dp), .an(an)
  );
  task automatic check(input bit ok, input string message);
    checks++;
    if (!ok) $fatal(1, "s20_board: FAIL: %s", message);
  endtask
  task automatic release_reset;
    @(negedge dut.clk25); #3; btnC = 0;
    #1; check(dut.rst_n === 0, "release must wait for clock");
    @(posedge dut.clk25); #1;
    check(dut.rst_n === 0, "first edge remains reset");
    @(posedge dut.clk25); #1;
    check(dut.rst_n === 1, "second edge releases reset");
  endtask
  task automatic display_check(input [7:0] bpm, input [6:0] ones, tens, hundreds);
    bit [3:0] seen;
    display_leds = {8'h80, bpm};
    seen = 0;
    repeat (65536) begin
      @(negedge dut.clk25); #1;
      check(led === {8'h80, bpm}, "SoC LED bus must pass through unchanged");
      check(an[7:4] === 4'hF && dp === 1, "unused digits and decimal point off");
      case (an[3:0])
        4'b1110: begin check(seg === ones, "ones segment mapping"); seen[0] = 1; end
        4'b1101: begin check(seg === tens, "tens segment mapping"); seen[1] = 1; end
        4'b1011: begin check(seg === hundreds, "hundreds segment mapping"); seen[2] = 1; end
        4'b0111: begin check(seg === 7'h7F, "fourth digit blank"); seen[3] = 1; end
        default: $fatal(1, "s20_board: FAIL: invalid digit select %b", an);
      endcase
    end
    check(seen === 4'hF, "all display scan phases visited");
  endtask
  initial begin
    repeat (10) @(negedge clk100);
    check(dut.locked === 0 && dut.rst_n === 0, "held in reset before MMCM lock");
    wait(dut.locked === 1);
    repeat (3) @(posedge dut.clk25);
    #1; check(dut.rst_n === 0, "button holds reset after lock");
    release_reset();
    @(posedge dut.clk25);
    previous_edge = $time;
    repeat (10) begin
      @(posedge dut.clk25);
      check($time - previous_edge == 40, "25 MHz system clock period");
      previous_edge = $time;
    end
    @(negedge dut.clk25); #3; btnC = 1;
    #1; check(dut.rst_n === 0, "button asserts reset asynchronously");
    release_reset();
    @(negedge dut.clk25); #3; force dut.locked = 0;
    #1; check(dut.rst_n === 0, "loss of MMCM lock asserts reset asynchronously");
    @(negedge dut.clk25); #3; force dut.locked = 1;
    @(posedge dut.clk25); #1; check(dut.rst_n === 0, "lock recovery first edge");
    @(posedge dut.clk25); #1; check(dut.rst_n === 1, "lock recovery second edge");
    release dut.locked;
    force dut.u_soc.leds = display_leds;
    display_check(0,   7'h3F, 7'h3F, 7'h3F);
    display_check(7,   7'h78, 7'h7F, 7'h7F);
    display_check(72,  7'h24, 7'h78, 7'h7F);
    display_check(255, 7'h12, 7'h12, 7'h24);
    release dut.u_soc.leds;
    $display("s20_board: PASS (%0d checks)", checks);
    $finish;
  end
  initial begin #20000000; $fatal(1, "s20_board: FAIL (watchdog)"); end
endmodule
