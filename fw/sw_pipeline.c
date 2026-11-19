/* sw_pipeline.c - the beat detector in software.   It must give EXACTLY the same numbers as tools/ecg_model.py and as the hardware.
 * Pipeline for one sample x:  FIR band-pass (31 taps) -> derivative + square -> moving average of 32 -> peak detector.
 * The core has a multiply instruction (mul) but NO divide instruction: only use * + - >> << & | in this file. */
#include "sw_pipeline.h"
#include "fir_taps.h"            /* FIR_TAPS[31] (Q12 coefficients), FIR_NTAPS, FIR_SHIFT */

#define REFRACT   50
#define SPK_INIT  200
#define NPK_INIT  0

static int32_t  hist[FIR_NTAPS];                 /* hist[k] = x[n-k]                          */
static int32_t  yh[4];                           /* yh[0] = y[n-1] ... yh[3] = y[n-4]         */
static int32_t  win[32];                         /* the last 32 values of sq (circular)       */
static uint32_t widx;
static int32_t  wsum;
static int32_t  prev1, prev2, spk, npk;          /* peak detector state                       */
static uint32_t since;                           /* samples since the last beat (65535 = none) */

void sw_reset(void)                              /* GIVEN */
{
    for (int k = 0; k < FIR_NTAPS; k++) hist[k] = 0;
    for (int k = 0; k < 4; k++)  yh[k]  = 0;
    for (int k = 0; k < 32; k++) win[k] = 0;
    widx = 0; wsum = 0; prev1 = 0; prev2 = 0; spk = SPK_INIT; npk = NPK_INIT; since = 65535u;
}

/* ---- stage 1: FIR band-pass filter.  Returns y[n], limited to -32768 .. 32767 ---- */
static int32_t stage_fir(int32_t x)
{
    // TODO 1: stage 1 - the FIR filter
    //   1. shift the history: hist[k] = hist[k-1] for k = 30 down to 1, then hist[0] = x
    //   2. acc = sum for k = 0..30 of FIR_TAPS[k] * hist[k]
    //   3. acc = acc >> FIR_SHIFT  (an arithmetic shift for a signed int in GCC);  limit to -32768 .. 32767;  return it
    (void)x; return 0;                                      /* placeholder: delete this line */
}

/* ---- stage 2: five-point derivative and square.  Returns min(d*d, 16777215) ---- */
static int32_t stage_deriv_sq(int32_t y)
{
    // TODO 2: stage 2 - derivative and square
    //   d = (2*y + yh[0] - yh[2] - 2*yh[3]) >> 3;   then move the history: yh[3]=yh[2]; yh[2]=yh[1]; yh[1]=yh[0]; yh[0]=y;
    //   return d*d, but at most 16777215
    (void)y; return 0;                                      /* placeholder: delete this line */
}

/* ---- stage 3: moving-window integrator: the average of the last 32 values.  Returns the sum >> 5 ---- */
static int32_t stage_mov_int(int32_t sq)
{
    // TODO 3: stage 3 - moving average
    //   wsum = wsum + sq - win[widx];  win[widx] = sq;  widx = (widx + 1) & 31;   return wsum >> 5;
    (void)sq; return 0;                                     /* placeholder: delete this line */
}

/* ---- stage 4: adaptive-threshold peak detector.  Sets *beat and *rr ---- */
static void stage_peak(int32_t mw, int32_t *beat, int32_t *rr)
{
    // TODO 4: stage 4 - the peak detector
    //   Follow the 5 steps in rtl/yours/peak_det.sv (or tools/ecg_model.py, method peak_det). In C:
    //     since_n = (since == 65535) ? 65535 : since + 1;     thr = npk + ((spk - npk) >> 2);
    //     is_peak = (prev1 > prev2) && (prev1 >= mw);   *beat = 0; *rr = 0;
    //     if is_peak: if (prev1 > thr && since_n >= REFRACT) { *beat = 1; *rr = (since_n == 65535) ? 0 : since_n; spk += (prev1 - spk) >> 3; since = 0; }
    //                 else { npk += (prev1 - npk) >> 3; since = since_n; }
    //     else since = since_n;      finally: prev2 = prev1; prev1 = mw;
    (void)mw; *beat = 0; *rr = 0;                           /* placeholder: replace it */
}

void sw_step(int32_t x, sw_out_t *out)           /* GIVEN: the four stages one after the other */
{
    int32_t y  = stage_fir(x);
    int32_t sq = stage_deriv_sq(y);
    int32_t mw = stage_mov_int(sq);
    out->filt  = y;
    out->integ = mw;
    stage_peak(mw, &out->beat, &out->rr);
}
