/* host_test.c - tests sw_pipeline.c on the PC (no board, no simulator needed).
 * It feeds the golden samples (tb/vectors/x.hex) through sw_step() and compares filt / integ / beat / rr with the golden results.
 * Build and run (from the project root):   make -C fw host_test          (prints "host_test: PASS" or "host_test: FAIL ...")  */
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include "sw_pipeline.h"
#include "fir_taps.h"

#define N 3000
static int32_t xv[N], y1[N], mw[N], bt[N], rr[N];
static int errors = 0, checks = 0;

static void load(const char *dir, const char *name, int32_t *dst, int is_signed16)     /* read one golden vector file */
{
    char path[512]; snprintf(path, sizeof path, "%s/%s", dir, name);
    FILE *f = fopen(path, "r");
    if (!f) { printf("host_test: cannot open %s (run from the project root, or give the vector folder as argument)\n", path); exit(2); }
    unsigned v;
    for (int i = 0; i < N && fscanf(f, "%x", &v) == 1; i++) dst[i] = (is_signed16 && (v & 0x8000u)) ? (int32_t)v - 65536 : (int32_t)v;
    fclose(f);
}
static void expect(int tag, int32_t got, int32_t want, const char *what)
{
    checks++;
    if (got != want) { errors++; if (errors < 10) printf("FAIL check %d: %s got %d, expected %d\n", tag, what, got, want); }
}

#define NR 300                                   /* samples used by the reset test (a)               */
static sw_out_t run1[NR];                        /* outputs of the first run, compared with the second */

int main(int argc, char **argv)
{
    const char *dir = (argc > 1) ? argv[1] : "tb/vectors";
    load(dir, "x.hex", xv, 1); load(dir, "y1.hex", y1, 1); load(dir, "mw.hex", mw, 0); load(dir, "beat.hex", bt, 0); load(dir, "rr.hex", rr, 0);
    sw_out_t o;

    /* ---- Test 1: the golden vectors - all four outputs, every sample ---- */
    sw_reset();
    for (int i = 0; i < N; i++) {
        sw_step(xv[i], &o);
        expect(i, o.filt,  y1[i], "golden filt");
        expect(i, o.integ, mw[i], "golden integ");
        expect(i, o.beat,  bt[i], "golden beat");
        expect(i, o.rr,    rr[i], "golden rr");
    }

    /* ---- Test 2a: sw_reset() in the middle of a stream must forget everything ----
     * run 300 samples and keep the outputs, run 200 more (to fill all the state), sw_reset(),
     * then the same 300 samples again: every output must equal the first run.                */
    sw_reset();
    for (int i = 0; i < NR; i++) sw_step(xv[i], &run1[i]);
    for (int i = NR; i < NR + 200; i++) sw_step(xv[i], &o);
    sw_reset();
    for (int i = 0; i < NR; i++) {
        sw_step(xv[i], &o);
        expect(i, o.filt,  run1[i].filt,  "2a reset: filt differs from first run");
        expect(i, o.integ, run1[i].integ, "2a reset: integ differs from first run");
        expect(i, o.beat,  run1[i].beat,  "2a reset: beat differs from first run");
        expect(i, o.rr,    run1[i].rr,    "2a reset: rr differs from first run");
    }

    /* ---- Test 2b: FIR saturation (as tb_fir_bp test 2b) ----
     * hist[k] = x[n-k], so the OLDEST of 31 samples ends in hist[30] and meets FIR_TAPS[30]:
     * sample i (i = 0..30) is multiplied by FIR_TAPS[30-i].  Give it the same sign as that tap:
     * every product is positive, the sum is 5302*32767 >> 12 = 42414, so filt must saturate to 32767.
     * With the opposite signs every product is negative and filt must be exactly -32768.           */
    sw_reset();
    for (int i = 0; i < FIR_NTAPS; i++) sw_step(FIR_TAPS[FIR_NTAPS - 1 - i] >= 0 ? 32767 : -32768, &o);
    expect(1, o.filt, 32767, "2b saturation: filt (positive worst case)");
    sw_reset();
    for (int i = 0; i < FIR_NTAPS; i++) sw_step(FIR_TAPS[FIR_NTAPS - 1 - i] >= 0 ? -32768 : 32767, &o);
    expect(2, o.filt, -32768, "2b saturation: filt (negative worst case)");

    /* ---- Test 2c: the first beat of a recording has rr = 0 (also after a reset in the middle) ---- */
    for (int pass = 0; pass < 2; pass++) {
        int start = pass ? 1500 : 0;             /* pass 1: start in the middle, after many beats */
        if (pass) { sw_reset(); for (int i = 0; i < start; i++) sw_step(xv[i], &o); }
        sw_reset();
        int found = 0;
        for (int i = start; i < N && !found; i++) {
            sw_step(xv[i], &o);
            if (o.beat) { found = 1; expect(i, o.rr, 0, "2c first beat after reset: rr"); }
        }
        expect(pass, found, 1, "2c a first beat was found at all");
    }

    /* ---- Test 2d: FIR impulse - checks every tap and the shift of the history ----
     * input 4096 (= 1.0 in Q12) then zeros: the outputs must be FIR_TAPS[0], FIR_TAPS[1] ... FIR_TAPS[30], then 0. */
    sw_reset();
    for (int i = 0; i <= FIR_NTAPS; i++) {
        sw_step(i == 0 ? 4096 : 0, &o);
        expect(i, o.filt, i < FIR_NTAPS ? FIR_TAPS[i] : 0, "2d impulse: filt");
    }

    /* ---- Test 2e: refractory boundary - beats exactly REFRACT = 50 samples apart are all beats ----
     * 20 zeros, then 6 impulses of 8000, 50 samples apart, then 100 zeros: the golden model gives
     * 6 beats, the first with rr = 0 and the other five with rr = 50.  (A detector using > instead of >= loses them.) */
    sw_reset();
    {
        int nbeats = 0;
        for (int i = 0; i < 20 + 6 * 50 + 100; i++) {
            int32_t x = (i >= 20 && i < 20 + 6 * 50 && (i - 20) % 50 == 0) ? 8000 : 0;
            sw_step(x, &o);
            if (o.beat) { expect(i, o.rr, nbeats == 0 ? 0 : 50, "2e beats 50 apart: rr"); nbeats++; }
        }
        expect(3, nbeats, 6, "2e beats 50 apart: number of beats");
    }

    /* ---- Test 2f: the 24-bit limit of the square (d*d must stop at 16777215) ----
     * a full-scale 10 Hz square wave (+32767 for 12 samples, -32768 for 12, ...) makes d*d far larger than 24 bits.
     * The golden model (python3: ecg_model.run([32767 if (i//12)%2==0 else -32768 for i in range(200)])) gives
     * a largest integ of 13344617 at sample 44 and integ = 12529513 at sample 199.  Without the limit both are larger. */
    sw_reset();
    {
        int32_t maxi = 0;
        for (int i = 0; i < 200; i++) {
            sw_step((i / 12) % 2 == 0 ? 32767 : -32768, &o);
            if (o.integ > maxi) maxi = o.integ;
        }
        expect(4, maxi,    13344617, "2f 24-bit limit: largest integ");
        expect(5, o.integ, 12529513, "2f 24-bit limit: last integ");
    }

    if (errors == 0 && checks >= 4 * N) printf("host_test: PASS (%d checks)\n", checks);
    else if (checks < 4 * N)            printf("host_test: INCOMPLETE (%d checks done, the golden test alone needs %d)\n", checks, 4 * N);
    else                                printf("host_test: FAIL (%d errors)\n", errors);
    return errors != 0;
}
