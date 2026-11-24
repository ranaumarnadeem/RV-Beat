`include "rvd_defs.svh"

// =====================================================================================================================
// fir_bp - FIR band-pass filter (5-15 Hz at 250 Hz sampling)
// 31 taps, ONE multiplier reused 31 times per sample.
//
// Input:
//   in_valid = 1 for one clock with in_data (signed 16-bit ECG sample).
//   Samples are at least 64 clocks apart.
//
// Output:
//   out_valid = 1 for one clock with out_data.
//   Result must be ready within 40 clocks after in_valid.
//
// Mathematical operation:
//   acc = sum(k=0 to 30) of fir_coeff(k) * x[n-k]
//   out_data = saturate_to_16_bit(acc >>> 12)
//
// Reset clears the sample history and internal registers.
// =====================================================================================================================

module fir_bp (
  input  logic               clk,
  input  logic               rst_n,
  input  logic               in_valid,
  input  logic signed [15:0] in_data,
  output logic               out_valid,
  output logic signed [15:0] out_data
);

  `include "fir_coeffs.svh"

  localparam int NTAPS = 31;

  logic signed [15:0] hist [0:NTAPS-1];

  logic signed [47:0] acc, acc_next, shifted;

  logic [5:0] k;

  logic busy;

  integer i;

  // TODO 1: Multiply and Accumulate

  always_comb begin

    acc_next = acc + fir_coeff(k) * hist[k];

    shifted = acc_next >>> 12;

  end

  // Sequential FIR Filter Logic

  always_ff @(posedge clk) begin

    out_valid <= 1'b0;
    // Reset
  

    if (!rst_n) begin

      busy     <= 1'b0;
      k        <= 6'd0;
      acc      <= 48'sd0;
      out_data <= 16'sd0;

      for (i = 0; i < NTAPS; i = i + 1)
        hist[i] <= 16'sd0;

    end

    // TODO 2: Store Incoming ECG Sample
    // TODO 3: Start FIR Calculation

    else if (in_valid && !busy) begin

      // Shift previous samples
      for (i = NTAPS-1; i > 0; i = i - 1) begin
        hist[i] <= hist[i-1];
      end

      // Store newest ECG sample
      hist[0] <= in_data;


      // Start calculation
      busy <= 1'b1;

      // Start from first coefficient
      k <= 6'd0;

      // Clear accumulator
      acc <= 48'sd0;

    end

    // FIR Calculation

    else if (busy) begin

      // Accumulate one product per clock
      acc <= acc_next;

      // Check if all 31 taps have been processed
      if (k == NTAPS - 1) begin


        // TODO 4: Saturation and Output

        // Positive saturation
        if (shifted > 48'sd32767)
          out_data <= 16'sd32767;

        // Negative saturation
        else if (shifted < -48'sd32768)
          out_data <= -16'sd32768;

        // Normal output
        else
          out_data <= shifted[15:0];


        // Indicate valid output
        out_valid <= 1'b1;

        // Calculation completed
        busy <= 1'b0;

      end

      else begin

        // Move to the next coefficient
        k <= k + 6'd1;

      end

    end

  end

endmodule
