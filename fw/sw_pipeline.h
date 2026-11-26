/* sw_pipeline.h - the beat detector in SOFTWARE (same maths as the hardware, same as tools/ecg_model.py).  GIVEN: do not edit. */
#ifndef SW_PIPELINE_H
#define SW_PIPELINE_H
#include <stdint.h>
typedef struct {
    int32_t filt;     /* output of the FIR band-pass filter (signed 16-bit range)       */
    int32_t integ;    /* output of the moving-window integrator (24-bit)                */
    int32_t beat;     /* 1 if this sample produced a heartbeat, else 0                  */
    int32_t rr;       /* samples since the previous beat (0 if no beat / first beat)    */
} sw_out_t;
void sw_reset(void);                      /* forget everything (like the hardware 'clear')                      */
void sw_step(int32_t x, sw_out_t *out);   /* process ONE ECG sample x (a signed 16-bit value) through all four stages */
#endif
