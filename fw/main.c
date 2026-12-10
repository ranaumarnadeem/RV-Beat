/* main.c - RV-Beat firmware.
 * For every ECG sample the PC sends, the board runs the beat detector TWICE: in software (sw_pipeline.c) and in hardware (beat_periph),
 * compares the two results, measures the clock cycles of both, and sends a 7-byte packet back to the PC.
 *   PC -> board : 0xA6, sample low byte, sample high byte (signed 16-bit)   |   0xE0 = end of recording (the board prints a summary line)   |   0xE1 = reset
 *   board -> PC : 0xA5, filt low, filt high, integ low, integ high, flags, bpm        (flags: bit0 = beat, bit1 = hardware/software mismatch)
 */
#include <stdint.h>
#include "beat_regs.h"
#include "sw_pipeline.h"

/* ---------------- small helpers (GIVEN) ---------------- */
static void put_char(char c) { while (!(UART_STATUS & 1u)) {} UART_TX = (uint32_t)(uint8_t)c; }   /* wait until the transmitter is ready, then send */
static void put_byte(uint32_t b) { put_char((char)(b & 0xFFu)); }
static void put_str(const char *s) { while (*s) put_char(*s++); }
static uint8_t get_byte(void) { while (!(UART_STATUS & 2u)) {} return (uint8_t)UART_RX; }          /* wait until a byte has arrived, then read it */

static uint32_t udiv(uint32_t n, uint32_t d)          /* unsigned division by shift-and-subtract (the core has no divide instruction) */
{
    uint32_t q = 0, r = 0;
    if (d == 0) return 0;
    for (int i = 31; i >= 0; i--) { r = (r << 1) | ((n >> i) & 1u); if (r >= d) { r -= d; q |= (1u << i); } }
    return q;
}
static void put_uint(uint32_t v)                      /* print a number in decimal, without division */
{
    static const uint32_t p10[10] = {1000000000u,100000000u,10000000u,1000000u,100000u,10000u,1000u,100u,10u,1u};
    int started = 0;
    for (int i = 0; i < 10; i++) {
        char d = '0';
        while (v >= p10[i]) { v -= p10[i]; d++; }
        if (d != '0' || started || i == 9) { put_char(d); started = 1; }
    }
}

/* ---------------- state (GIVEN) ---------------- */
static uint32_t rr_hist[4];     /* the last four RR intervals (samples)                         */
static uint32_t rr_cnt;         /* how many of them are valid (0..4)                            */
static uint32_t rr_pos;         /* where the next one goes                                      */
static uint32_t bpm;            /* current heart rate, beats per minute                         */
static uint32_t beat_led;       /* counts down after a beat: keeps LED 15 lit for 25 samples    */
static uint32_t n_samples, n_beats, n_mismatch, sw_total, hw_total;

static void reset_all(void)
{
    sw_reset(); BEAT_CTRL = 1u;
    rr_cnt = 0; rr_pos = 0; bpm = 0; beat_led = 0; n_samples = 0; n_beats = 0; n_mismatch = 0; sw_total = 0; hw_total = 0;
    for (int i = 0; i < 4; i++) rr_hist[i] = 0;
}

/* A new beat with RR interval 'rr' (in samples, 250 samples = 1 second) has arrived: update 'bpm'. */
static void update_bpm(uint32_t rr)
{
    // TODO 1: heart rate from the last four RR intervals
    //   1. store rr in rr_hist[rr_pos]; rr_pos = (rr_pos + 1) & 3; if (rr_cnt < 4) rr_cnt++;
    //   2. avg = (sum of the valid rr_hist entries) / rr_cnt        (use udiv(), there is no divide instruction)
    //   3. bpm = 15000 / avg  (60 s * 250 samples/s = 15000), 0 if avg is 0; limit bpm to 255
    rr_hist[rr_pos] = rr;                              /* store the new interval in the ring buffer                 */
    rr_pos = (rr_pos + 1u) & 3u;                       /* next slot: 0,1,2,3,0,... (& 3 is "mod 4" without dividing) */
    if (rr_cnt < 4u) rr_cnt++;                         /* count valid entries, at most 4                            */

    uint32_t sum = 0;                                  /* slots 0..rr_cnt-1 are the valid ones (filled in order)    */
    for (uint32_t i = 0; i < rr_cnt; i++) sum += rr_hist[i];
    uint32_t avg = udiv(sum, rr_cnt);                  /* average RR interval in samples                            */

    bpm = (avg == 0u) ? 0u : udiv(15000u, avg);        /* 15000 = 60 s * 250 samples/s                              */
    if (bpm > 255u) bpm = 255u;                        /* only 8 LEDs / one byte in the packet                      */
}

int main(void)
{
    reset_all(); LEDS = 0;
    for (;;) {
        uint8_t c = get_byte();
        if (c == 0xA6) {                                            /* ----- one ECG sample ----- */
            uint32_t b_lo = get_byte(), b_hi = get_byte(), u = b_lo | (b_hi << 8);
            int32_t x = (u & 0x8000u) ? (int32_t)u - 65536 : (int32_t)u;     /* sign-extend the 16-bit value */

            sw_out_t so;
            uint32_t t0 = CYCLES;                                   /* software path: run the C pipeline and measure the cycles */
            sw_step(x, &so);
            uint32_t t1 = CYCLES;

            // TODO 2: the hardware path
            //   t2 = CYCLES;   BEAT_SAMPLE = u;   wait until (BEAT_STATUS & 1) is 1;
            //   then read: st = BEAT_STATUS, hw_filt = (int32_t)BEAT_FILT, hw_integ = (int32_t)BEAT_INTEG, hw_rr = (int32_t)BEAT_RR;   t3 = CYCLES;
            //   hw_beat = (st >> 1) & 1
            uint32_t t2 = CYCLES;                                   /* hardware path: start the timer               */
            BEAT_SAMPLE = u;                                        /* writing the sample starts the pipeline       */
            while (!(BEAT_STATUS & 1u)) {}                          /* poll until bit0 (done) is 1 (volatile read)  */
            uint32_t st = BEAT_STATUS;                              /* read the results from the peripheral         */
            int32_t hw_filt  = (int32_t)BEAT_FILT;
            int32_t hw_integ = (int32_t)BEAT_INTEG;
            int32_t hw_rr    = (int32_t)BEAT_RR;
            uint32_t t3 = CYCLES;                                   /* stop the timer                               */
            int32_t hw_beat = (int32_t)((st >> 1) & 1u);            /* bit1 = a beat was found in this sample       */
            sw_total += t1 - t0; hw_total += t3 - t2; n_samples++;

            // TODO 3: compare hardware and software
            //   flags = hw_beat (bit0).  If so.filt != hw_filt, so.integ != hw_integ, so.beat != hw_beat, or (hw_beat and so.rr != hw_rr):
            //   set bit1 of flags and n_mismatch++.   If hw_beat: n_beats++; if (hw_rr > 0) update_bpm(hw_rr); beat_led = 25;
            uint32_t flags = (uint32_t)hw_beat;                     /* bit0 = beat found                            */
            if (so.filt != hw_filt || so.integ != hw_integ || so.beat != hw_beat || (hw_beat && so.rr != hw_rr)) {
                flags |= 2u;                                        /* bit1 = hardware and software disagree        */
                n_mismatch++;
            }
            if (hw_beat) {                                          /* a heartbeat: count it, update bpm, light LED */
                n_beats++;
                if (hw_rr > 0) update_bpm((uint32_t)hw_rr);         /* first beat has rr = 0: no interval yet       */
                beat_led = 25;                                      /* keep LED 15 on for 25 samples (0.1 s)        */
            }
            if (beat_led) beat_led--;
            LEDS = bpm | (beat_led ? 0x8000u : 0u);                 /* LEDs 7..0 = heart rate in binary, LED 15 blinks with every beat */

            // TODO 4: send the packet
            //   7 bytes with put_byte(): 0xA5, hw_filt low byte, hw_filt >> 8, ig low byte, ig >> 8, flags, bpm
            //   where ig = hw_integ limited to 65535 (the packet has only 16 bits for it)
            uint32_t ig = (hw_integ > 65535) ? 65535u : (uint32_t)hw_integ;   /* cap to 16 bits (integ is never negative) */
            put_byte(0xA5u);                                        /* start-of-packet marker                       */
            put_byte((uint32_t)hw_filt);                            /* filt low byte (put_byte keeps only 8 bits)   */
            put_byte((uint32_t)hw_filt >> 8);                       /* filt high byte                               */
            put_byte(ig);                                           /* integ low byte                               */
            put_byte(ig >> 8);                                      /* integ high byte                              */
            put_byte(flags);                                        /* bit0 beat, bit1 mismatch                     */
            put_byte(bpm);                                          /* heart rate                                   */
        } else if (c == 0xE0) {                                     /* ----- end of recording: print a summary line ----- */
            put_str("END n="); put_uint(n_samples); put_str(" beats="); put_uint(n_beats); put_str(" bpm="); put_uint(bpm);
            put_str(" sw="); put_uint(udiv(sw_total, n_samples ? n_samples : 1)); put_str(" hw="); put_uint(udiv(hw_total, n_samples ? n_samples : 1));
            put_str(" mism="); put_uint(n_mismatch); put_str("\n");
        } else if (c == 0xE1) {                                     /* ----- reset ----- */
            reset_all(); put_str("RESET\n");
        }
    }
}
