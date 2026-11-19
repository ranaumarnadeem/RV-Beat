// fir_coeffs.svh - the 31 band-pass coefficients (Q12 fixed point: real value = coeff / 4096). GIVEN: do not edit.
// Include it INSIDE a module (after the port list):   `include "fir_coeffs.svh"      then use  fir_coeff(k)  for k = 0 .. 30.
function automatic signed [15:0] fir_coeff(input integer k);
  case (k)
    0: fir_coeff = -97;
    1: fir_coeff = -104;
    2: fir_coeff = -117;
    3: fir_coeff = -136;
    4: fir_coeff = -157;
    5: fir_coeff = -175;
    6: fir_coeff = -181;
    7: fir_coeff = -168;
    8: fir_coeff = -129;
    9: fir_coeff = -62;
    10: fir_coeff = 28;
    11: fir_coeff = 133;
    12: fir_coeff = 239;
    13: fir_coeff = 329;
    14: fir_coeff = 390;
    15: fir_coeff = 412;
    16: fir_coeff = 390;
    17: fir_coeff = 329;
    18: fir_coeff = 239;
    19: fir_coeff = 133;
    20: fir_coeff = 28;
    21: fir_coeff = -62;
    22: fir_coeff = -129;
    23: fir_coeff = -168;
    24: fir_coeff = -181;
    25: fir_coeff = -175;
    26: fir_coeff = -157;
    27: fir_coeff = -136;
    28: fir_coeff = -117;
    29: fir_coeff = -104;
    30: fir_coeff = -97;
    default: fir_coeff = 0;
  endcase
endfunction
