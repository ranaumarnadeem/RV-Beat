`timescale 1ns/1ps
// =====================================================================================================================
// tb_beat_periph  -  unit testbench for beat_periph, seen from the processor's data bus.        Run:  bash tools/run_unit.sh beat_periph
//   Test 1: 3000 golden samples written to SAMPLE, STATUS polled, FILT / INTEG / RR / BEATS read back and compared.
//   Test 2: clear, unknown addresses, other regions.
//   NOTE: uses the four stage modules + beat_pipe from rtl/yours/ - they must work first (or use the reference files of the instructor).
// =====================================================================================================================
module tb_beat_periph;
  localparam int N = 3000;
  logic clk = 0, rst_n = 0;
  always #5 clk = ~clk;
  logic [31:0] addr = 0, wdata = 0;
  logic [3:0]  wstrb = 0;
  logic        re = 0;
  wire  [31:0] rdata;
  beat_periph dut (.clk(clk), .rst_n(rst_n), .addr(addr), .wdata(wdata), .wstrb(wstrb), .re(re), .rdata(rdata));

  logic [15:0] xv [0:N-1];  logic [15:0] y1v [0:N-1];  logic [23:0] mwv [0:N-1];  logic [3:0] beatv [0:N-1];  logic [15:0] rrv [0:N-1];
  integer i, t, errors = 0, checks = 0, nbeats = 0;
  logic [31:0] v;

  // ---------------------------------------------- helpers (given): one clock per bus access, like the processor ----------------------------------------------
  task automatic bus_write(input [31:0] a, input [31:0] d);
    begin @(negedge clk); addr = a; wdata = d; wstrb = 4'hF; @(negedge clk); wstrb = 4'h0; addr = 0; end
  endtask
  task automatic bus_read(input [31:0] a, output [31:0] d);      // the data is read while the address is applied (combinational read)
    begin @(negedge clk); addr = a; re = 1; #1; d = rdata; @(negedge clk); re = 0; addr = 0; end
  endtask
  task automatic expect32(input integer tag, input [31:0] got, input [31:0] expected);
    begin checks = checks + 1; if (got !== expected) begin errors = errors + 1; if (errors < 10) $display("FAIL check %0d: read %0h, expected %0h", tag, got, expected); end end
  endtask
  // ----------------------------------------------------------------------------------------------------------------
  initial begin
    $readmemh("tb/vectors/x.hex", xv);  $readmemh("tb/vectors/y1.hex", y1v);  $readmemh("tb/vectors/mw.hex", mwv);
    $readmemh("tb/vectors/beat.hex", beatv);  $readmemh("tb/vectors/rr.hex", rrv);
    repeat (4) @(negedge clk); rst_n = 1; repeat (2) @(negedge clk);

    // TODO 1: Test 1 - the golden vectors
    //   For every sample i: bus_write(32'h5000_0000, {16'b0, xv[i]});   (SAMPLE)
    //     poll STATUS:  bus_read(32'h5000_0004, v) until v[0] (done) is 1 - give up after 200 polls and count an error;
    //     then: expect32(.., v[1], beatv[i][0]) for the beat flag, read FILT (0x5000_0008) and expect the sign-extended y1v[i],
    //     read INTEG (0x5000_000C) and expect {8'b0, mwv[i]};
    //     when beatv[i][0] = 1 (count them in nbeats): read RR (0x5000_0010) and expect {16'b0, rrv[i]}, read BEATS (0x5000_0014) and expect nbeats.

    // TODO 2: Test 2 - clear, unknown addresses
    //    a) write 1 to CTRL (0x5000_0018): then BEATS (0x5000_0014) and STATUS (0x5000_0004) must read 0.
    //    b) an unknown register (0x5000_0020) and an address of another region (0x2000_0008) must read 0.
    //    c) a write with wstrb = 0 to SAMPLE must NOT start the pipeline (STATUS stays 0 for 100 clocks).
    //    d) writing 0 (not 1) to CTRL must NOT clear anything: do this BEFORE test (a) and check that BEATS is unchanged.

    if (errors == 0 && checks >= N) $display("beat_periph: PASS (%0d checks, %0d beats)", checks, nbeats);
    else if (checks < N)            $display("beat_periph: INCOMPLETE TESTBENCH (%0d checks done, the golden test alone needs %0d)", checks, N);
    else                            $display("beat_periph: FAIL (%0d errors)", errors);
    $finish;
  end
endmodule
