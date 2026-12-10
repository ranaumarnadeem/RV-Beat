`include "rvd_defs.svh"
// =====================================================================================================================
// beat_pipe  -  the complete beat-detection pipeline:  fir_bp -> deriv_sq -> mov_int -> peak_det        (INTEGRATION task)
//   Instances (names are fixed):  fir_bp u_fir,  deriv_sq u_der,  mov_int u_mov,  peak_det u_pk.
//   Connect each stage's out_valid/out_data to the next stage's in_valid/in_data.
//   'clear' (a 1-clock pulse) resets all four stages: give them  rst_n = rst_n & ~clear.
//   Outputs: out_valid pulses (1 clock) when the last stage has finished the sample (about 35 clocks after in_valid). At that moment
//            filt  = the fir_bp output for this sample,   integ = the mov_int output for this sample,   beat, rr = the peak_det outputs.
//   The stages finish at different clocks, so keep a copy of filt (captured when fir_bp.out_valid) and integ (captured when mov_int.out_valid).
//   New samples must not arrive more often than every 64 clocks.
// =====================================================================================================================
// ---- PORTS ARE FIXED: do not rename, reorder, resize or add ports. Fill in every TODO. ----
module beat_pipe (
  input  logic               clk,
  input  logic               rst_n,
  input  logic               clear,
  input  logic               in_valid,
  input  logic signed [15:0] in_data,
  output logic               out_valid,
  output logic signed [15:0] filt,
  output logic [23:0]        integ,
  output logic               beat,
  output logic [15:0]        rr
);
  wire rst_s_n = rst_n & ~clear;
  logic               f_valid, d_valid, m_valid;
  logic signed [15:0] f_data;
  logic [23:0]        d_data, m_data;
  fir_bp   u_fir (.clk(clk), .rst_n(rst_s_n), .in_valid(in_valid), .in_data(in_data), .out_valid(f_valid), .out_data(f_data));   // given as an example
  // TODO 1: the other three stages  (each stage's out_valid/out_data drives the next stage's in_valid/in_data)
  deriv_sq u_der (.clk(clk), .rst_n(rst_s_n), .in_valid(f_valid), .in_data(f_data), .out_valid(d_valid), .out_data(d_data));
  mov_int  u_mov (.clk(clk), .rst_n(rst_s_n), .in_valid(d_valid), .in_data(d_data), .out_valid(m_valid), .out_data(m_data));
  peak_det u_pk  (.clk(clk), .rst_n(rst_s_n), .in_valid(m_valid), .in_data(m_data), .out_valid(out_valid), .beat(beat), .rr(rr));
  always_ff @(posedge clk) begin
    if (!rst_s_n) begin filt <= 16'sd0; integ <= 24'd0; end
    else begin
      // TODO 2: keep filt and integ  (each stage holds its out_data for only as long as it likes; our copies stay stable until the next sample)
      if (f_valid) filt  <= f_data;
      if (m_valid) integ <= m_data;
    end
  end
endmodule
