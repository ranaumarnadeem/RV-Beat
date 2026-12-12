`timescale 1ns/1ps
// =====================================================================================================================
// tb_soc_beat  -  full-system testbench: the whole SoC (core + memories + UART + beat peripheral) running the real firmware.
//   This testbench plays the role of the PC: it sends ECG samples over the UART pin, receives the 7-byte answer packets and compares them
//   with the golden vectors (tb/vectors).        Run:  sh tools/run_soc.sh          (it builds the firmware first)
//   Packet (board -> PC):  0xA5, filt low, filt high, integ low, integ high, flags (bit0 beat, bit1 hw/sw mismatch), bpm
//   Command (PC -> board): 0xA6, sample low, sample high | 0xE0 end of recording (board answers a text line) | 0xE1 reset (board answers "RESET")
// =====================================================================================================================
module tb_soc_beat;
  parameter int CPB = 8;                 // clocks per UART bit (the real board uses 217; a small number makes the simulation fast)
  parameter int NS  = 1200;              // number of ECG samples to send (max 3000)
  parameter IMEM = "fw/imem.hex", DMEM = "fw/dmem.hex";     // firmware image (run_soc.sh can switch to the pre-built reference image)
  localparam int N = 3000;
  logic clk = 0, rst_n = 0;
  always #5 clk = ~clk;
  logic rx_line = 1;                     // PC -> board
  wire  tx_line;                         // board -> PC
  wire  [15:0] leds;
  soc_top #(.CLKS_PER_BIT(CPB), .IMEM_INIT(IMEM), .DMEM_INIT(DMEM)) dut
          (.clk(clk), .rst_n(rst_n), .uart_rx_pin(rx_line), .uart_tx_pin(tx_line), .leds(leds));

  logic [15:0] xv [0:N-1];  logic [15:0] y1v [0:N-1];  logic [23:0] mwv [0:N-1];  logic [3:0] beatv [0:N-1];  logic [15:0] rrv [0:N-1];
  integer i, j, errors = 0, checks = 0, nbeats = 0, nmatch = 0;
  logic [7:0] pk [0:6];                  // the packet received
  bit pk_ok;

  // ---------------------------------------------- UART "PC side" (given) ----------------------------------------------
  task automatic send_byte(input [7:0] b);                       // send one byte to the board (start bit, 8 data bits LSB first, stop bit)
    integer k;
    begin
      rx_line = 0; repeat (CPB) @(posedge clk);
      for (k = 0; k < 8; k = k + 1) begin rx_line = b[k]; repeat (CPB) @(posedge clk); end
      rx_line = 1; repeat (CPB) @(posedge clk);
    end
  endtask
  logic [7:0] rxq [0:8191];              // everything the board sends lands here (filled by the monitor below)
  integer rx_wr = 0, rx_rd = 0;
  always begin : uart_monitor
    reg [7:0] d; integer k;
    @(negedge tx_line);
    repeat (CPB / 2) @(posedge clk);
    for (k = 0; k < 8; k = k + 1) begin repeat (CPB) @(posedge clk); d[k] = tx_line; end
    repeat (CPB) @(posedge clk);
    rxq[rx_wr % 8192] = d; rx_wr = rx_wr + 1;
  end
  task automatic recv_byte(output [7:0] b, output bit ok);       // wait (max 30000 clocks) for the next byte from the board
    integer t;
    begin
      t = 0; while (rx_rd == rx_wr && t < 30000) begin @(posedge clk); t = t + 1; end
      if (rx_rd == rx_wr) begin ok = 0; b = 8'h00; end
      else begin ok = 1; b = rxq[rx_rd % 8192]; rx_rd = rx_rd + 1; end
    end
  endtask
  task automatic recv_packet;                                    // receive 7 bytes into pk[0..6]; pk_ok = 1 if all arrived
    integer k; reg [7:0] b; bit ok;
    begin
      pk_ok = 1;
      for (k = 0; k < 7; k = k + 1) begin recv_byte(b, ok); pk[k] = b; if (!ok) pk_ok = 0; end
    end
  endtask
  task automatic send_sample(input [15:0] x);                    // command 0xA6 + 2 bytes
    begin send_byte(8'hA6); send_byte(x[7:0]); send_byte(x[15:8]); end
  endtask
  task automatic fail(input integer tag, input [255:0] msg);     // count an error and print the first few
    begin errors = errors + 1; if (errors < 10) $display("FAIL sample %0d: %0s", tag, msg); end
  endtask
  // expected heart rate, computed like the firmware does (average of the last 4 RR intervals, 15000 / average)
  integer e_hist [0:3], e_cnt = 0, e_pos = 0, e_bpm = 0, e_sum, e_avg;
  task automatic expected_bpm_update(input integer rr);
    integer k;
    begin
      e_hist[e_pos] = rr; e_pos = (e_pos + 1) % 4; if (e_cnt < 4) e_cnt = e_cnt + 1;
      e_sum = 0; for (k = 0; k < e_cnt; k = k + 1) e_sum = e_sum + e_hist[k];
      e_avg = e_sum / e_cnt;
      e_bpm = (e_avg > 0) ? (15000 / e_avg) : 0; if (e_bpm > 255) e_bpm = 255;
    end
  endtask
  // ----------------------------------------------------------------------------------------------------------------
  reg [7:0] cb; bit cok; integer ll;
  initial begin
    $readmemh("tb/vectors/x.hex", xv);  $readmemh("tb/vectors/y1.hex", y1v);  $readmemh("tb/vectors/mw.hex", mwv);
    $readmemh("tb/vectors/beat.hex", beatv);  $readmemh("tb/vectors/rr.hex", rrv);
    repeat (20) @(posedge clk); rst_n = 1; repeat (20) @(posedge clk);

    // first a reset command: the board must answer with the text "RESET" + newline
    send_byte(8'hE1);
    for (j = 0; j < 6; j = j + 1) begin recv_byte(cb, cok); if (!cok) fail(-1, "no answer to the reset command"); end

    // TODO 1: Test 1 - stream the golden samples through the board
    //   For every sample i = 0 .. NS-1:
    //     send_sample(xv[i]);   recv_packet;     (if !pk_ok: fail(i, "no packet"); and stop the loop)
    //     check: pk[0] == 8'hA5;  {pk[2],pk[1]} == y1v[i] (filt);  {pk[4],pk[3]} == the integrator value mwv[i] limited to 65535;
    //            pk[5][0] == beatv[i][0] (beat);  pk[5][1] == 0 (no hardware/software mismatch);
    //            pk[6] == expected heart rate (e_bpm; call expected_bpm_update(rrv[i]) first when beatv[i][0] and rrv[i] > 0).
    //     count a sample as good (nmatch) when everything matched; count beats in nbeats; use checks++ for every sample.
    i = 0; pk_ok = 1;
    while (i < NS && pk_ok) begin                                   // a missing packet sets pk_ok = 0 and ends the loop
      send_sample(xv[i]);
      recv_packet;
      checks = checks + 1;
      if (!pk_ok) fail(i, "no packet");
      else begin
        if (beatv[i][0] && rrv[i] > 0) expected_bpm_update(rrv[i]);  // the heart rate only changes on a beat with a known RR
        if (beatv[i][0]) nbeats = nbeats + 1;
        // === (not ==): an X anywhere (no vectors, undriven pin) must count as wrong
        if (pk[0] === 8'hA5 &&                                                       // header
            {pk[2], pk[1]} === y1v[i] &&                                             // filt
            {pk[4], pk[3]} === ((mwv[i] > 24'd65535) ? 16'hFFFF : mwv[i][15:0]) &&   // integ, limited to 65535
            pk[5][0] === beatv[i][0] &&                                              // beat flag
            pk[5][1] === 1'b0 &&                                                     // no hardware/software mismatch
            pk[6] === e_bpm[7:0])                                                    // heart rate
          nmatch = nmatch + 1;
        else begin
          fail(i, "packet differs from golden model");             // fail() keeps at most 32 characters
          if (errors < 10) begin
            $display("    got:      header %h  filt %0d  integ %0d  beat %0d  mismatch %0d  bpm %0d",
                     pk[0], $signed({pk[2], pk[1]}), {pk[4], pk[3]}, pk[5][0], pk[5][1], pk[6]);
            $display("    expected: header a5  filt %0d  integ %0d  beat %0d  mismatch 0  bpm %0d",
                     $signed(y1v[i]), (mwv[i] > 24'd65535) ? 65535 : mwv[i], beatv[i][0], e_bpm);
          end
        end
      end
      i = i + 1;
    end

    // TODO 2: Test 2 - end of recording: the summary line
    //   send_byte(8'hE0); then read bytes with recv_byte until a newline (8'h0A) arrives (or recv_byte fails) and $display them as "BOARD: ...".
    //   Count a missing answer as an error.
    send_byte(8'hE0);
    checks = checks + 1;                                            // the summary is one more check (the last message prints checks - 1)
    $write("BOARD: ");
    ll = 0;
    recv_byte(cb, cok);
    while (cok && cb != 8'h0A && ll < 200) begin                    // print each character until the newline (200 = safety limit)
      $write("%c", cb);
      ll = ll + 1;
      recv_byte(cb, cok);
    end
    $write("\n");
    if (!cok || cb != 8'h0A) fail(-2, "no summary line after 0xE0");

    $display("SOC TB: checked %0d samples: %0d match the golden model, %0d differ; beats %0d; expected final bpm %0d", checks - 1, nmatch, errors, nbeats, e_bpm);
    if (errors == 0 && nmatch >= NS) $display("RESULT: ALL PASS");
    else if (nmatch < NS && errors == 0) $display("RESULT: INCOMPLETE TESTBENCH (only %0d of %0d samples were checked)", nmatch, NS);
    else $display("RESULT: FAIL");
    $finish;
  end
  initial begin #2000000000; $display("RESULT: FAIL (simulation timeout)"); $finish; end   // safety net: 2 s of simulated time
endmodule
