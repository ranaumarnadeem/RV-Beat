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
// ---------------------------------------------------------------------------------------------------------------------
// Hardware view (single-cycle datapath, everything below is evaluated combinationally in the clock in which in_valid = 1):
//   * History    : 2-deep shift register prev1/prev2 (24 b each), enable = in_valid.
//   * Peak test  : two 24-bit unsigned magnitude comparators, ANDed.
//   * Threshold  : subtract (spk - npk), wire-shift >>>2 (sign bit replicated), add npk  ->  27-bit signed compare p1 > thr.
//   * Refractory : saturating 16-bit incrementer (all-ones detect holds the value) and a compare against the constant REFRACT.
//   * Level EMAs : two independent leaky integrators  x + ((p1 - x) >>> 3), computed IN PARALLEL with the threshold path.
//                  The beat/noise decision only drives the clock enables of spk/npk (no mux in front of a shared adder),
//                  so the decision is not in series with the update arithmetic.
//   * Counter    : since <= is_beat ? 0 : since_n  (synchronous clear), enable = in_valid.
//   * Outputs    : registered, so out_valid/beat/rr appear exactly one clock after in_valid and are 0 otherwise.
//   Value range: spk and npk move a fraction of the way toward p1 in [0, 2^24-1] (floor shift never overshoots p1), so with
//   in-range SPK_INIT/NPK_INIT they stay in [0, 2^24-1]; spk - npk and p1 - spk fit in 26 bits signed. 27 bits leave margin.
//   Reset is synchronous, active low (same style as the other stages; beat_pipe drives it with rst_n & ~clear).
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
  localparam logic [15:0] SINCE_MAX = 16'hFFFF;              // "no beat yet" / saturation value
  localparam logic [15:0] REFRACT_W = 16'(REFRACT);          // refractory constant at the width of the counter

  // ---- state registers ----
  logic [23:0]        prev1, prev2;                          // mw[n-1], mw[n-2]
  logic signed [26:0] spk, npk;                              // signal-peak and noise-peak estimates
  logic [15:0]        since;                                 // samples since the last beat (saturates at 65535)

  // ---- combinational datapath ----
  logic signed [26:0] thr, p1;                               // threshold, prev1 as a signed number
  logic signed [26:0] spk_upd, npk_upd;                      // candidate next values of spk / npk
  logic [15:0]        since_n;                               // since + 1, saturating
  logic [15:0]        rr_val;                                // rr reported if this sample is a beat
  logic               is_peak, above_thr, past_refr, is_beat, is_noise;

  always_comb begin
    // 1: saturating incrementer (all-ones detect -> hold)
    since_n   = (&since) ? SINCE_MAX : since + 16'd1;
    // 2: threshold = npk + (spk - npk)/4
    thr       = npk + ((spk - npk) >>> 2);
    p1        = {3'b000, prev1};                             // zero-extend: prev1 is unsigned, so p1 >= 0
    // 3: local-peak detector on the 3-sample window (prev2, prev1, mw[n])
    is_peak   = (prev1 > prev2) && (prev1 >= in_data);
    //4: classification
    above_thr = (p1 > thr);                                  // signed compare
    past_refr = (since_n >= REFRACT_W);                      // unsigned compare
    is_beat   = is_peak &&  above_thr && past_refr;
    is_noise  = is_peak && !is_beat;
    rr_val    = (&since_n) ? 16'd0 : since_n;                // first beat after reset (or after a >65534 gap) reports 0
    // leaky integrators, both always computed; is_beat / is_noise pick which register loads
    spk_upd   = spk + ((p1 - spk) >>> 3);
    npk_upd   = npk + ((p1 - npk) >>> 3);
  end
  //5: sample history
  always_ff @(posedge clk) begin
    if (!rst_n)        begin prev1 <= 24'd0;   prev2 <= 24'd0; end
    else if (in_valid) begin prev1 <= in_data; prev2 <= prev1; end
  end
  // level estimators (mutually exclusive enables)
  always_ff @(posedge clk) begin
    if (!rst_n) begin
      spk <= 27'(SPK_INIT);
      npk <= 27'(NPK_INIT);
    end else if (in_valid) begin
      if (is_beat)  spk <= spk_upd;
      if (is_noise) npk <= npk_upd;
    end
  end
  // samples-since-last-beat counter
  always_ff @(posedge clk) begin
    if (!rst_n)        since <= SINCE_MAX;
    else if (in_valid) since <= is_beat ? 16'd0 : since_n;
  end
  // output register: valid one clock after in_valid, beat/rr are 0 whenever out_valid is 0
  always_ff @(posedge clk) begin
    if (!rst_n) begin
      out_valid <= 1'b0;
      beat      <= 1'b0;
      rr        <= 16'd0;
    end else begin
      out_valid <= in_valid;
      beat      <= in_valid && is_beat;
      rr        <= (in_valid && is_beat) ? rr_val : 16'd0;
    end
  end
endmodule
