/* fir_taps.h - the 31 band-pass coefficients (Q12: real value = coeff / 4096). GIVEN: do not edit. */
#ifndef FIR_TAPS_H
#define FIR_TAPS_H
#define FIR_NTAPS 31
#define FIR_SHIFT 12
static const int32_t FIR_TAPS[FIR_NTAPS] = {
    -97, -104, -117, -136, -157, -175, -181, -168, -129, -62, 28, 133, 239, 329, 390, 412, 390, 329, 239, 133, 28, -62, -129, -168, -181, -175, -157, -136, -117, -104, -97
};
#endif
