`include "rvd_defs.svh"
// =====================================================================================================================
// beat_periph  -  memory-mapped peripheral that lets the RISC-V core use the hardware pipeline.   Contains one beat_pipe (instance name u_pipe).
//   The core's data bus: addr, wdata, wstrb (byte strobes, 0 = no write), re (a load is happening), rdata (combinational: depends on addr).
//   This peripheral answers only when addr[31:28] = 5.  Registers (decode addr[4:2]):
//     0x5000_0000 SAMPLE  write (wstrb[0] = 1): start the pipeline for the sample in wdata[15:0] (signed): in_valid = 1 for ONE clock;
//                         also clears 'done' and 'beat_flag'.
//     0x5000_0004 STATUS  read: {30'b0, beat_flag, done}.  done = 1 when the pipeline has finished the latest sample;
//                         beat_flag = 1 if that sample produced a beat.
//     0x5000_0008 FILT    read: the filtered value of the latest finished sample, sign-extended to 32 bits.
//     0x5000_000C INTEG   read: the integrator output of the latest finished sample (24-bit, zero-extended).
//     0x5000_0010 RR      read: the rr value of the most recent beat (16-bit, zero-extended). Only updated when a beat happens.
//     0x5000_0014 BEATS   read: number of beats since reset or since the last clear.
//     0x5000_0018 CTRL    write (wstrb[0] = 1 and wdata[0] = 1): clear = reset the pipeline, done, beat_flag, FILT, INTEG, RR and BEATS to 0
//                         (clear is a 1-clock pulse that is also connected to beat_pipe.clear).
//   When the pipeline pulses out_valid:  done <= 1;  FILT/INTEG <= the pipeline values;  if beat: beat_flag <= 1, RR <= rr, BEATS <= BEATS + 1.
//   Any other address (or addr[31:28] != 5): rdata = 0.   Reset: everything 0.
// ---------------------------------------------------------------------------------------------------------------------
// Design notes:
//   * Address decode: the register is selected by addr[4:2], and addr[27:5] must also be 0. Without the second condition the seven
//     registers would repeat every 32 bytes (0x5000_0024 would read as STATUS), which the rule "any other address reads 0" forbids.
//     addr[1:0] is not decoded, so the byte and half-word loads of the core (lb, lh, lhu ...) still read the right lanes.
//   * The core is single-cycle: a store holds wstrb for exactly one clock, so the decoded write is already the 1-clock in_valid pulse.
//   * A write with wstrb[0] = 0 (e.g. sb to byte 1) does not touch bits [7:0], so it neither starts the pipeline nor clears it.
//   * If a new SAMPLE write and out_valid of the previous sample fall in the same clock, the new sample wins: done stays 0, so the
//     firmware never takes the old result for the new one. FILT, INTEG, RR and BEATS still record the finished sample.
//   * Reads have no side effects, so re is not needed: rdata depends only on addr (soc_top selects this peripheral's rdata).
// =====================================================================================================================
// ---- PORTS ARE FIXED: do not rename, reorder, resize or add ports. ----
module beat_periph (
  input  logic        clk,
  input  logic        rst_n,
  input  logic [31:0] addr,
  input  logic [31:0] wdata,
  input  logic [3:0]  wstrb,
  input  logic        re,
  output logic [31:0] rdata
);
  localparam logic [2:0] R_SAMPLE = 3'd0, R_STATUS = 3'd1, R_FILT = 3'd2, R_INTEG = 3'd3,
                         R_RR     = 3'd4, R_BEATS  = 3'd5, R_CTRL = 3'd6;

  wire sel = (addr[31:28] == 4'h5);
  wire hit = sel && (addr[27:5] == 23'd0);                   // one of the seven register addresses
  wire [2:0] r = addr[4:2];
  logic               in_valid, clear, pipe_valid, pipe_beat, done, beat_flag;
  logic signed [15:0] in_data, pipe_filt, filt_r;
  logic [23:0]        pipe_integ, integ_r;
  logic [15:0]        pipe_rr, rr_r;
  logic [31:0]        beats;

  // Bus bits this peripheral does not use (named "unused_*" so that lint does not report them).
  wire unused_bus = &{1'b0, re, wdata[31:16], wstrb[3:1], addr[1:0]};

  // ---- the pipeline instance ----
  beat_pipe u_pipe (.clk(clk), .rst_n(rst_n), .clear(clear), .in_valid(in_valid), .in_data(in_data), .out_valid(pipe_valid),
                    .filt(pipe_filt), .integ(pipe_integ), .beat(pipe_beat), .rr(pipe_rr));

  // ---- the read side (combinational) ----
  always_comb begin
    rdata = 32'b0;
    if (hit) begin
      case (r)
        R_STATUS: rdata = {30'b0, beat_flag, done};
        R_FILT:   rdata = {{16{filt_r[15]}}, filt_r};          // sign-extended: the filtered ECG is negative half of the time
        R_INTEG:  rdata = {8'b0, integ_r};
        R_RR:     rdata = {16'b0, rr_r};
        R_BEATS:  rdata = beats;
        default:  rdata = 32'b0;                               // SAMPLE and CTRL are write-only, 0x5000_001C is unused
      endcase
    end
  end

  // ---- the write side ----
  assign in_data  = wdata[15:0];
  assign in_valid = hit && (r == R_SAMPLE) && wstrb[0];
  assign clear    = hit && (r == R_CTRL)   && wstrb[0] && wdata[0];

  // ---- the status registers ----
  always_ff @(posedge clk) begin
    if (!rst_n || clear) begin
      done <= 1'b0; beat_flag <= 1'b0; filt_r <= 16'sd0; integ_r <= 24'd0; rr_r <= 16'd0; beats <= 32'd0;
    end else begin
      // Results of a finished sample. RR and BEATS change only when that sample was a beat.
      if (pipe_valid) begin
        filt_r  <= pipe_filt;
        integ_r <= pipe_integ;
        if (pipe_beat) begin
          rr_r  <= pipe_rr;
          beats <= beats + 32'd1;
        end
      end
      // Handshake flags: a new sample clears them, the end of a sample sets them (see the design notes for the tie).
      if (in_valid) begin
        done      <= 1'b0;
        beat_flag <= 1'b0;
      end else if (pipe_valid) begin
        done      <= 1'b1;
        beat_flag <= pipe_beat;
      end
    end
  end
endmodule
