`include "rvd_defs.svh"
// =====================================================================================================================
// fir_bp  -  FIR band-pass filter (5 - 15 Hz at 250 Hz sampling), 31 taps, ONE multiplier used 31 times per sample.
//   Input : in_valid = 1 for one clock together with in_data (signed 16-bit ECG sample). Samples are at least 64 clocks apart.
//   Output: out_valid = 1 for one clock together with out_data. The result must be ready no later than 40 clocks after in_valid.
//   Maths (exactly as tools/ecg_model.py):   acc = sum for k = 0..30 of  fir_coeff(k) * x[n-k]
//                                             out_data = saturate_to_16_bit( acc >>> 12 )
//     (>>> is the arithmetic shift. Saturate: above 32767 gives 32767, below -32768 gives -32768.)
//   x[n] is the sample that just arrived, x[n-k] the one k samples earlier. Before the first sample all history is 0. Reset clears the history.
//   The coefficients come from the function fir_coeff(k) in fir_coeffs.svh (already included inside the module below).
//   How it works: the new sample enters a 31-place shift register (hist). Then ONE multiply-accumulate is done per clock for 31 clocks.
// =====================================================================================================================
// ---- PORTS ARE FIXED: do not rename, reorder, resize or add ports. Fill in every TODO. ----
module fir_bp (
  input  logic               clk,
  input  logic               rst_n,
  input  logic               in_valid,
  input  logic signed [15:0] in_data,
  output logic               out_valid,
  output logic signed [15:0] out_data
);
  `include "fir_coeffs.svh"                      // the function fir_coeff(k) (given)
  localparam int NTAPS = 31;
  logic signed [15:0] hist [0:NTAPS-1];        // hist[0] = newest sample x[n], hist[k] = x[n-k]
  logic signed [47:0] acc, acc_next, shifted;  // 48 bits: wide enough, no overflow is possible
  logic [5:0]         k;                       // which tap we are working on
  logic               busy;                    // 1 while the 31 multiply-accumulates are running
  integer i;

  always_comb begin
    // TODO 1: the multiply-accumulate (combinational part)
    //   acc_next = acc + fir_coeff(k) * hist[k];
    acc_next = acc;                  // placeholder: replace it
    shifted = acc_next >>> 12;                 // given
  end

  always_ff @(posedge clk) begin
    out_valid <= 1'b0;
    if (!rst_n) begin
      busy <= 1'b0; k <= 6'd0; acc <= 48'sd0; out_data <= 16'sd0;
      for (i = 0; i < NTAPS; i = i + 1) hist[i] <= 16'sd0;
    end else if (in_valid && !busy) begin
      // TODO 2: take in the new sample
      //   Shift the history by one place: hist[i] <= hist[i-1] for i = 30 down to 1, then store in_data in hist[0].
      // TODO 3: start the calculation
      //   busy <= 1, k <= 0, acc <= 0
    end else if (busy) begin
      acc <= acc_next;                         // given: one multiply-accumulate per clock
      if (k == NTAPS - 1) begin
        // TODO 4: last tap: deliver the result
        //   The sum is complete ('shifted' = acc_next >>> 12). Saturate it to 16 bits into out_data,
        //   pulse out_valid for one clock and clear busy.
      end else k <= k + 6'd1;
    end
  end
endmodule
