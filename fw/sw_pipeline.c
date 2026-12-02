/* sw_pipeline.c - the beat detector in software. Must match tools/ecg_model.py and the hardware bit for bit.
 * FIR band-pass (31 taps) -> derivative + square -> moving average of 32 -> peak detector.
 * The core has mul but NO divide: only * + - >> << & | are used. */
#include "sw_pipeline.h"
#include "fir_taps.h"

#define REFRACT   50
#define SPK_INIT  200
#define NPK_INIT  0

static int32_t  hist[FIR_NTAPS];                 /* hist[k] = x[n-k]                   */
static int32_t  yh[4];                           /* yh[0] = y[n-1] ... yh[3] = y[n-4]  */
static int32_t  win[32];                         /* last 32 values of sq (circular)    */
static uint32_t widx;
static int32_t  wsum;
static int32_t  prev1, prev2, spk, npk;
static uint32_t since;                           /* samples since last beat (65535 = none) */

void sw_reset(void)
{
    for (int k = 0; k < FIR_NTAPS; k++) hist[k] = 0;
    for (int k = 0; k < 4; k++)  yh[k]  = 0;
    for (int k = 0; k < 32; k++) win[k] = 0;
    widx = 0; wsum = 0; prev1 = 0; prev2 = 0; spk = SPK_INIT; npk = NPK_INIT; since = 65535u;
}

/* stage 1: FIR band-pass filter, result saturated to -32768 .. 32767 */
static int32_t stage_fir(int32_t x)
{
    /* shift from the end downwards so nothing is overwritten before it is copied */
    for (int k = FIR_NTAPS - 1; k > 0; k--) hist[k] = hist[k - 1];
    hist[0] = x;

    /* worst case |acc| = 32768 * 5302 = 173,735,936: fits in int32_t */
    int32_t acc = 0;
    for (int k = 0; k < FIR_NTAPS; k++) acc += FIR_TAPS[k] * hist[k];

    /* arithmetic shift (rounds down like Python), NOT / 4096 (rounds towards 0) */
    acc = acc >> FIR_SHIFT;
    if (acc >  32767) acc =  32767;
    if (acc < -32768) acc = -32768;
    return acc;
}

/* stage 2: five-point derivative and square, result min(d*d, 16777215) */
static int32_t stage_deriv_sq(int32_t y)
{
    /* d = (2*y[n] + y[n-1] - y[n-3] - 2*y[n-4]) >> 3   ('>> 3', not '/ 8', for negative values) */
    int32_t d = (2 * y + yh[0] - yh[2] - 2 * yh[3]) >> 3;

    yh[3] = yh[2];
    yh[2] = yh[1];
    yh[1] = yh[0];
    yh[0] = y;

    int32_t sq = d * d;                          /* |d| <= 24576, so d*d fits in int32_t */
    if (sq > 16777215) sq = 16777215;
    return sq;
}

/* stage 3: moving-window integrator, average of the last 32 values */
static int32_t stage_mov_int(int32_t sq)
{
    /* running sum: add the newest, subtract the one leaving the window (win[widx] = sq[n-32]) */
    wsum = wsum + sq - win[widx];
    win[widx] = sq;
    widx = (widx + 1) & 31;                      /* same as % 32, without a divide */
    return wsum >> 5;
}

/* stage 4: adaptive-threshold peak detector */
static void stage_peak(int32_t mw, int32_t *beat, int32_t *rr)
{
    /* 65535 means "no beat yet" and stays there (no wrap-around) */
    uint32_t since_n = (since == 65535u) ? 65535u : since + 1u;

    /* must be signed: npk can rise above spk, then (spk - npk) is negative */
    int32_t thr = npk + ((spk - npk) >> 2);

    /* mw[n-1] is a local peak */
    int is_peak = (prev1 > prev2) && (prev1 >= mw);

    *beat = 0;
    *rr   = 0;
    if (is_peak) {
        if (prev1 > thr && since_n >= REFRACT) {             /* high enough and >= 200 ms after the last beat */
            *beat = 1;
            *rr   = (since_n == 65535u) ? 0 : (int32_t)since_n;  /* first beat: rr = 0 */
            spk  += (prev1 - spk) >> 3;
            since = 0;
        } else {                                             /* noise peak */
            npk  += (prev1 - npk) >> 3;
            since = since_n;
        }
    } else {
        since = since_n;
    }

    prev2 = prev1;
    prev1 = mw;
}

void sw_step(int32_t x, sw_out_t *out)
{
    int32_t y  = stage_fir(x);
    int32_t sq = stage_deriv_sq(y);
    int32_t mw = stage_mov_int(sq);
    out->filt  = y;
    out->integ = mw;
    stage_peak(mw, &out->beat, &out->rr);
}
