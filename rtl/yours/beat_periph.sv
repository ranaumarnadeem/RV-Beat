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
// =====================================================================================================================
// ---- PORTS ARE FIXED: do not rename, reorder, resize or add ports. Fill in every TODO. ----
module beat_periph (
  input  logic        clk,
  input  logic        rst_n,
  input  logic [31:0] addr,
  input  logic [31:0] wdata,
  input  logic [3:0]  wstrb,
  input  logic        re,
  output logic [31:0] rdata
);
  wire sel = (addr[31:28] == 4'h5);
  wire [2:0] r = addr[4:2];
  logic               in_valid, clear, pipe_valid, pipe_beat, done, beat_flag;
  logic signed [15:0] in_data, pipe_filt, filt_r;
  logic [23:0]        pipe_integ, integ_r;
  logic [15:0]        pipe_rr, rr_r;
  logic [31:0]        beats;
  // ---- given: the pipeline instance and the first read register ----
  beat_pipe u_pipe (.clk(clk), .rst_n(rst_n), .clear(clear), .in_valid(in_valid), .in_data(in_data), .out_valid(pipe_valid),
                    .filt(pipe_filt), .integ(pipe_integ), .beat(pipe_beat), .rr(pipe_rr));
  always_comb begin
    rdata = 32'b0;
    if (sel) begin
      case (r)
        3'd1: rdata = {30'b0, beat_flag, done};
        // TODO 1: the other read registers
        //   Add FILT (sign-extended to 32 bits), INTEG, RR and BEATS - see the register table above.
        default: rdata = 32'b0;
      endcase
    end
  end
  // ---- the write side ----
  assign in_data = wdata[15:0];
  // TODO 2: decode the writes
  //   in_valid should be 1 for a write to SAMPLE (sel, r == 0, wstrb[0]).
  //   clear    should be 1 for a write to CTRL (sel, r == 6, wstrb[0]) with wdata[0] = 1.
  assign in_valid = 1'b0;      // placeholder
  assign clear    = 1'b0;      // placeholder
  // ---- the status registers ----
  always_ff @(posedge clk) begin
    if (!rst_n || clear) begin
      done <= 1'b0; beat_flag <= 1'b0; filt_r <= 16'sd0; integ_r <= 24'd0; rr_r <= 16'd0; beats <= 32'd0;
    end else begin
      // TODO 3: status registers
      //   When in_valid:   done <= 0, beat_flag <= 0.
      //   When pipe_valid: done <= 1; filt_r and integ_r <= the pipeline values (pipe_filt, pipe_integ);
      //                    if pipe_beat: beat_flag <= 1, rr_r <= pipe_rr, beats <= beats + 1.
    end
  end
endmodule
