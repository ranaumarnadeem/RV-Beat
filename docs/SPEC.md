# RV-Beat reference sheet

Everything that is **fixed** and must be the same for everybody: the memory map, the registers, the serial protocol, the algorithm and the ports of every module.
If this sheet and your own idea disagree, this sheet wins. If this sheet and the golden model (`tools/ecg_model.py`) disagree, tell the instructor.

## 1. The system in one picture

```
 PC                                   USB cable (UART, 115200 baud, 8N1)                     FPGA board (Basys 3)
+---------------------------+    ---------------------------------------->   +-----------------------------------------------------------+
| pc/dashboard.py           |    0xA6 sample_lo sample_hi   (one ECG sample)  |  UART --> RISC-V core (RV32I+MUL, 25 MHz) -- firmware:    |
|  pc/link.py  <-- ecg csv  |                                                 |            fw/main.c + fw/sw_pipeline.c                    |
|  plots, bpm, beat marks   |    <----------------------------------------   |   core --bus--> data memory (8 KB)                        |
+---------------------------+    0xA5 filt integ flags bpm (7 bytes)          |   core --bus--> beat_periph  (your hardware!)             |
                                                                              |                   +- beat_pipe: fir_bp -> deriv_sq ->        |
                                                                              |                                 mov_int -> peak_det        |
                                                                              |   LEDs[7:0] = heart rate, LED15 = beat blink, 7-segment   |
                                                                              +-----------------------------------------------------------+
```
For every ECG sample the firmware runs the beat detector **twice**: in software (C) and in hardware (your Verilog), compares the two answers
and measures how many clock cycles each took. That is the headline result of the project: the hardware is about 9 times faster.

## 2. Memory map (one 32-bit address space, the core uses loads and stores for everything)

| Address       | What                 | Notes |
|---------------|----------------------|-------|
| `0x0000_0000` | instruction memory   | 8 KB, the firmware code (`imem.hex`), read by instruction fetch only |
| `0x1000_0000` | data memory          | 8 KB: constants, variables, stack (`dmem.hex`) |
| `0x2000_0000` | UART TX (write)      | write one byte (low 8 bits) |
| `0x2000_0004` | UART RX (read)       | oldest received byte; reading removes it (8-byte FIFO) |
| `0x2000_0008` | UART STATUS (read)   | bit0 = transmitter ready, bit1 = a received byte is waiting |
| `0x3000_0000` | TIMER (read)         | free-running clock-cycle counter |
| `0x4000_0000` | LEDS (write/read)    | 16 LEDs |
| `0x5000_0000` | **BEAT** peripheral  | your `beat_periph` (table below) |

## 3. BEAT peripheral registers (`rtl/yours/beat_periph.sv`, `fw/beat_regs.h`)

| Address       | Name   | Access | Meaning |
|---------------|--------|--------|---------|
| `0x5000_0000` | SAMPLE | write  | start the pipeline with the signed 16-bit sample in `wdata[15:0]` (`wstrb[0]` = 1). Clears `done` and `beat_flag`. |
| `0x5000_0004` | STATUS | read   | `{30'b0, beat_flag, done}`: done = pipeline finished the latest sample; beat_flag = that sample produced a beat |
| `0x5000_0008` | FILT   | read   | filtered sample, sign-extended to 32 bits |
| `0x5000_000C` | INTEG  | read   | integrator output (24 bit, zero-extended) |
| `0x5000_0010` | RR     | read   | RR interval of the most recent beat (samples, 16 bit). Updated only when a beat happens |
| `0x5000_0014` | BEATS  | read   | number of beats since reset / clear |
| `0x5000_0018` | CTRL   | write  | write 1 (`wstrb[0]`=1, `wdata[0]`=1): clear everything (pipeline, done, beat_flag, FILT, INTEG, RR, BEATS) |

Any other address in the region, or any address outside `0x5xxx_xxxx`, reads as 0 from this peripheral.

## 4. Serial protocol (115200 baud, 8 data bits, no parity, 1 stop bit)

| Direction | Bytes | Meaning |
|-----------|-------|---------|
| PC -> board | `0xA6, lo, hi` | one ECG sample (signed 16 bit, little endian) |
| PC -> board | `0xE0` | end of recording: the board answers with one text line, e.g. `END n=1200 beats=8 bpm=69 sw=435 hw=48 mism=0` + newline (sw / hw = clock cycles per sample) |
| PC -> board | `0xE1` | reset: the board answers `RESET` + newline (6 bytes) |
| board -> PC | `0xA5, filt_lo, filt_hi, integ_lo, integ_hi, flags, bpm` | answer to every sample (7 bytes). `flags` bit0 = beat found, bit1 = hardware and software disagree (must never happen). `integ` is limited to 65535. `bpm` = heart rate (0 until two beats are known) |

**Lock-step rule:** send one sample, wait for its 7-byte answer, only then send the next. (The board has a small receive buffer, not a big one.)

## 5. The algorithm (this is what `tools/ecg_model.py` calculates; hardware and software must give **exactly** the same numbers)

An ECG is a voltage over time. Each heartbeat shows as a sharp spike, the **QRS complex**. We need to find the spikes and measure the time between them.
Samples: 250 per second, signed 16-bit "counts" (1000 counts = 1 millivolt). For every new sample `x[n]`:

| Stage | Module | Calculation (all integer maths) | Why |
|-------|--------|---------------------------------|-----|
| 1 | `fir_bp` | `y[n] = saturate16( ( sum over k = 0..30 of  coeff[k] * x[n-k] ) >>> 12 )` &nbsp; (31 taps, Q12 coefficients, one multiplier used 31 times) | band-pass 5 - 15 Hz: removes slow baseline drift, muscle noise and 50 Hz mains hum, keeps the QRS |
| 2 | `deriv_sq` | `d = (2*y[n] + y[n-1] - y[n-3] - 2*y[n-4]) >>> 3`;&nbsp; `sq = min(d*d, 16777215)` | the QRS is the steepest part of the signal; squaring makes everything positive and boosts steep slopes |
| 3 | `mov_int` | `mw[n] = (sq[n] + sq[n-1] + ... + sq[n-31]) >> 5` (average of the last 32 values) | turns the burst of one heartbeat into one smooth hump |
| 4 | `peak_det` | adaptive threshold, see below | finds the humps, ignores noise, measures `rr` |

`>>>` is the arithmetic shift (keeps the sign). `x[n-k]` = the sample k steps earlier; before the first sample everything is 0.
FIR coefficients (Q12, real value = number / 4096): `-97, -104, -117, -136, -157, -175, -181, -168, -129, -62, 28, 133, 239, 329, 390, 412,        390, 329, 239, 133, 28, -62, -129, -168, -181, -175, -157, -136, -117, -104, -97`

**Stage 4 in detail** (state: `prev1 = mw[n-1]`, `prev2 = mw[n-2]`, `spk` = typical height of a real beat, `npk` = typical height of a noise bump, `since` = samples since the last beat; reset values `0, 0, 200, 0, 65535`; constant `REFRACT = 50` samples = 200 ms):

1. `since_n = since + 1` (but stay at 65535).
2. `thr = npk + ((spk - npk) >>> 2)` (the threshold is one quarter of the way from the noise level up to the beat level).
3. `prev1` is a *local peak* if `prev1 > prev2` and `prev1 >= mw[n]`.
4. If it is a local peak: if `prev1 > thr` and `since_n >= REFRACT` it is a **beat**: `beat = 1`, `rr = since_n` (0 if this is the very first beat), `spk += (prev1 - spk) >>> 3`, `since = 0`. Otherwise it is noise: `npk += (prev1 - npk) >>> 3`, `since = since_n`. If it is not a local peak: `since = since_n`.
5. `prev2 = prev1; prev1 = mw[n]`.

Heart rate: `bpm = 15000 / (average of the last up to 4 rr values)` because 60 s x 250 samples/s = 15000.

**Honest limits of this detector (good to know, good for your report):** it needs a few beats to "learn" `spk` and `npk`; the beat is announced about 30 - 35 samples (0.13 s) after the R peak because of the filter and integrator delay; the exact moment can jitter by about +-30 ms,
so the heart rate is averaged over four beats. It is a teaching detector (Pan-Tompkins style), **not a medical device**.

## 6. Number formats

| Signal | Type | Range |
|--------|------|-------|
| `x`, `y`, `filt` | signed 16 bit | -32768 .. 32767 |
| `sq`, `mw`, `integ` | unsigned 24 bit | 0 .. 16777215 |
| FIR coefficient | signed 16 bit, Q12 | real value = number / 4096 |
| `rr`, `since` | unsigned 16 bit | samples |

## 7. Ports of the seven student modules (**fixed**: never rename, reorder, resize or add a port)

These are copied from the real files in `rtl/yours/`, so they are always correct.

### `fir_bp`  (S1 / S2)

```systemverilog
module fir_bp (
  input  logic               clk,
  input  logic               rst_n,
  input  logic               in_valid,
  input  logic signed [15:0] in_data,
  output logic               out_valid,
  output logic signed [15:0] out_data
);
```

### `deriv_sq`  (S3 / S4)

```systemverilog
module deriv_sq (
  input  logic               clk,
  input  logic               rst_n,
  input  logic               in_valid,
  input  logic signed [15:0] in_data,
  output logic               out_valid,
  output logic [23:0]        out_data
);
```

### `mov_int`  (S5 / S6)

```systemverilog
module mov_int (
  input  logic        clk,
  input  logic        rst_n,
  input  logic        in_valid,
  input  logic [23:0] in_data,
  output logic        out_valid,
  output logic [23:0] out_data
);
```

### `peak_det`  (S7 / S8)

```systemverilog
module peak_det #(
  parameter int REFRACT  = 50,
  parameter int SPK_INIT = 200,
  parameter int NPK_INIT = 0
) (
  input  logic        clk,
  input  logic        rst_n,
  input  logic        in_valid,
  input  logic [23:0] in_data,
  output logic        out_valid,
  output logic        beat,
  output logic [15:0] rr
);
```

### `beat_pipe`  (S9 / S10)

```systemverilog
module beat_pipe (
  input  logic               clk,
  input  logic               rst_n,
  input  logic               clear,
  input  logic               in_valid,
  input  logic signed [15:0] in_data,
  output logic               out_valid,
  output logic signed [15:0] filt,
  output logic [23:0]        integ,
  output logic               beat,
  output logic [15:0]        rr
);
```

### `beat_periph`  (S11 / S12)

```systemverilog
module beat_periph (
  input  logic        clk,
  input  logic        rst_n,
  input  logic [31:0] addr,
  input  logic [31:0] wdata,
  input  logic [3:0]  wstrb,
  input  logic        re,
  output logic [31:0] rdata
);
```

### `soc_top`  (S13 / S14)

```systemverilog
module soc_top #(
  parameter int CLKS_PER_BIT = 217,
  parameter     IMEM_INIT    = "imem.hex",
  parameter     DMEM_INIT    = "dmem.hex"
) (
  input  logic        clk,
  input  logic        rst_n,
  input  logic        uart_rx_pin,
  output logic        uart_tx_pin,
  output logic [15:0] leds
);
```
