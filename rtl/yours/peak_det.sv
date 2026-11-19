`include "rvd_defs.svh"
// =====================================================================================================================
// peak_det  -  adaptive-threshold R-peak detector (the heart of the beat detection).
//   Input : in_valid + in_data (unsigned 24-bit, the integrated signal mw[n]).
//   Output: out_valid = 1 for one clock, ONE clock after in_valid, together with
//           beat (1 = a heartbeat was detected on this sample)  and  rr (16 bit: samples since the previous beat;
//           0 if beat = 0 or if this is the very first beat).
//   State (reset values): prev1 = mw[n-1] = 0, prev2 = mw[n-2] = 0, spk = SPK_INIT, npk = NPK_INIT, since = 65535 (16 bit, "no beat yet").
//   For every input in_data = mw[n] do, in this order (identical to tools/ecg_model.py):
//     1. since_n = since + 1, but stay at 65535 (saturate)
//     2. thr = npk + ((spk - npk) >>> 2)                       (signed arithmetic, arithmetic shift)
//     3. prev1 is a "local peak" if  prev1 > prev2  AND  prev1 >= in_data
//     4. if local peak:
//          if prev1 > thr AND since_n >= REFRACT   -> a BEAT!   beat = 1;  rr = since_n (but 0 if since_n = 65535);
//                                                       spk = spk + ((prev1 - spk) >>> 3);   since = 0
//          else (noise, or too soon)                -> npk = npk + ((prev1 - npk) >>> 3);   since = since_n
//        if not a local peak:  since = since_n
//     5. prev2 = prev1;  prev1 = in_data
//   spk and npk are signed numbers (27 bits are enough). Ideas behind it: spk follows the height of the real heartbeats, npk the height of the noise
//   bumps; the threshold lies 1/4 of the way from npk up to spk; REFRACT = 50 samples = 200 ms during which no second beat is accepted.
// =====================================================================================================================
// ---- PORTS ARE FIXED: do not rename, reorder, resize or add ports. Fill in every TODO. ----
module peak_det #(
  parameter int REFRACT  = 50,
  parameter int SPK_INIT = 200,
  parameter int NPK_INIT = 0
) (
  input  logic        clk,
  input  logic        rst_n,
  input  logic        in_valid,
  input  logic [23:0] in_data,
  output logic        out_valid,
  output logic        beat,
  output logic [15:0] rr
);
  logic [23:0]        prev1, prev2;          // mw[n-1], mw[n-2]
  logic signed [26:0] spk, npk, thr, p1;     // signal-peak and noise-peak estimates, threshold, prev1 as a signed number
  logic [15:0]        since, since_n;        // samples since the last beat
  logic               is_peak;
  always_comb begin
    since_n = (since == 16'hFFFF) ? 16'hFFFF : since + 16'd1;       // step 1 (given)
    thr     = npk + ((spk - npk) >>> 2);                            // step 2 (given)
    p1      = {3'b000, prev1};
    // TODO 1: local peak (step 3)
    //   is_peak = (prev1 > prev2) && (prev1 >= in_data);
    is_peak = 1'b0;                                       // placeholder: replace it
  end
  always_ff @(posedge clk) begin
    out_valid <= 1'b0; beat <= 1'b0; rr <= 16'd0;
    if (!rst_n) begin
      prev1 <= 24'd0; prev2 <= 24'd0; spk <= SPK_INIT; npk <= NPK_INIT; since <= 16'hFFFF;
    end else if (in_valid) begin
      out_valid <= 1'b1;
      since <= since_n;
      if (is_peak) begin
        // TODO 2: beat or noise (step 4)
        //   if (p1 > thr) && (since_n >= REFRACT):  beat <= 1;  rr <= since_n (0 if since_n == 16'hFFFF);
        //                                           spk <= spk + ((p1 - spk) >>> 3);  since <= 0;
        //   else:                                   npk <= npk + ((p1 - npk) >>> 3);
      end
      // TODO 3: shift the history (step 5)
      //   prev2 <= prev1;  prev1 <= in_data;
    end
  end
endmodule
