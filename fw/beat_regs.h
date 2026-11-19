/* beat_regs.h - the memory map of the RV-Beat SoC as C macros.  GIVEN: do not edit.
 * A "register" is just a memory address: writing to it sends a value to the hardware, reading from it fetches a value from the hardware.
 * 'volatile' tells the compiler "this location can change by itself, always really read/write it". */
#ifndef BEAT_REGS_H
#define BEAT_REGS_H
#include <stdint.h>
#define REG32(addr)   (*(volatile uint32_t *)(addr))

/* UART (serial link to the PC) */
#define UART_TX       REG32(0x20000000u)   /* write: send one byte (the low 8 bits)                                    */
#define UART_RX       REG32(0x20000004u)   /* read : the oldest received byte (reading removes it)                     */
#define UART_STATUS   REG32(0x20000008u)   /* read : bit0 = 1 transmitter ready for a new byte, bit1 = 1 byte received */
/* Timer and LEDs */
#define CYCLES        REG32(0x30000000u)   /* read : free-running clock cycle counter                                  */
#define LEDS          REG32(0x40000000u)   /* write: the 16 LEDs                                                       */
/* The hardware beat detector (rtl/yours/beat_periph.sv) */
#define BEAT_SAMPLE   REG32(0x50000000u)   /* write: start the pipeline with this ECG sample (signed 16 bit)           */
#define BEAT_STATUS   REG32(0x50000004u)   /* read : bit0 = done, bit1 = beat found in the latest sample               */
#define BEAT_FILT     REG32(0x50000008u)   /* read : filtered sample (sign-extended)                                   */
#define BEAT_INTEG    REG32(0x5000000Cu)   /* read : integrator output                                                 */
#define BEAT_RR       REG32(0x50000010u)   /* read : RR interval of the latest beat (in samples)                       */
#define BEAT_BEATS    REG32(0x50000014u)   /* read : number of beats found                                             */
#define BEAT_CTRL     REG32(0x50000018u)   /* write 1: clear the hardware pipeline                                     */
#endif
