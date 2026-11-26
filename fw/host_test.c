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

int main(int argc, char **argv)
{
    const char *dir = (argc > 1) ? argv[1] : "tb/vectors";
    load(dir, "x.hex", xv, 1); load(dir, "y1.hex", y1, 1); load(dir, "mw.hex", mw, 0); load(dir, "beat.hex", bt, 0); load(dir, "rr.hex", rr, 0);
    sw_out_t o;

    // TODO 1: Test 1 - the golden vectors
    //   sw_reset();  then for every sample i = 0 .. N-1:  sw_step(xv[i], &o);
    //   and compare:  expect(i, o.filt, y1[i], "filt");  expect(i, o.integ, mw[i], "integ");  expect(i, o.beat, bt[i], "beat");  expect(i, o.rr, rr[i], "rr");

    // TODO 2: Test 2 - directed tests
    //   Write at least TWO directed tests of your own. Ideas:
    //    a) sw_reset() in the middle: run the first 300 samples, sw_reset(), run the same 300 samples again: the results must be identical to the first run.
    //    b) saturation of the FIR: after sw_reset(), feed 31 samples +32767 / -32768 chosen so that every product has the same sign
    //       (see tb_fir_bp.sv, test 2b: the sign of x[n-k] must equal the sign of FIR_TAPS[k]; oldest sample first): o.filt must be 32767.
    //    c) the first beat of a recording has rr = 0.

    if (errors == 0 && checks >= 4 * N) printf("host_test: PASS (%d checks)\n", checks);
    else if (checks < 4 * N)            printf("host_test: INCOMPLETE (%d checks done, the golden test alone needs %d)\n", checks, 4 * N);
    else                                printf("host_test: FAIL (%d errors)\n", errors);
    return errors != 0;
}
