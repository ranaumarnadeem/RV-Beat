#!/usr/bin/env python3
"""
rvsim.py - a small RISC-V simulator (RV32I + MUL) with the RV-Beat memory map.

It runs the REAL firmware (fw/imem.hex + fw/dmem.hex) on a normal PC: no Verilog simulator and no FPGA board needed.
  * the hardware beat detector (beat_periph) is modelled with tools/ecg_model.py (same numbers as the RTL, ~36 clocks of latency),
  * UART, timer and LEDs follow rtl/given/soc_periph.sv.
Use it to debug firmware and the PC application before the hardware is ready, or to show the whole system without a board.
It is MUCH slower than real hardware and its cycle counts are only approximate (1 instruction = 1 clock, like the single-cycle core).

    python3 tools/rvsim.py                 run a short demo (first 300 golden samples through the firmware) and print a summary
    from rvsim import SimSerial            a pyserial-like object: SimSerial().write(b'...') / .read(7)   (used by pc/link.py with port 'iss')
"""
import os, sys
from collections import deque
HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, HERE)
import ecg_model

M32 = 0xFFFFFFFF
def s32(v): return v - 0x100000000 if v & 0x80000000 else v
def sext(v, bits): return v - (1 << bits) if v & (1 << (bits - 1)) else v

class RVBeatSoC:
    HW_LATENCY = 36          # clocks the hardware pipeline needs after the SAMPLE write (calibrated so that 'hw' cycles are close to the RTL)

    def __init__(self, imem_hex, dmem_hex):
        self.imem = [0x13] * 2048
        for i, l in enumerate(l for l in open(imem_hex) if l.strip()): self.imem[i] = int(l, 16)
        self.dmem = bytearray(8192)
        for i, l in enumerate(l for l in open(dmem_hex) if l.strip()):
            self.dmem[4 * i:4 * i + 4] = int(l, 16).to_bytes(4, 'little')
        self.x = [0] * 32; self.pc = 0; self.cycles = 0
        self.rx = deque(); self.tx = bytearray(); self.leds = 0
        self.pipe = ecg_model.Pipeline()
        self.dec = [None] * 2048
        self._beat_clear()

    # ---------------- the hardware beat detector (model of beat_periph) ----------------
    def _beat_clear(self):
        self.pipe.reset(); self.done = 0; self.pending = None; self.ready_at = 0
        self.filt = self.integ = self.rr = self.beats = 0; self.beat_flag = 0
    def _beat_commit(self):
        if self.pending is not None and self.cycles >= self.ready_at:
            r = self.pending; self.pending = None
            self.done = 1; self.filt = r['filt']; self.integ = r['mw']; self.beat_flag = r['beat']
            if r['beat']: self.rr = r['rr']; self.beats += 1

    # ---------------- memory-mapped bus ----------------
    def load(self, addr):
        reg = addr >> 28
        if reg == 1:
            o = addr & 0x1FFC; return int.from_bytes(self.dmem[o:o + 4], 'little')
        if reg == 2:
            r = (addr >> 2) & 3
            if r == 1: return self.rx.popleft() if self.rx else 0
            if r == 2: return 1 | (2 if self.rx else 0)
            return 0
        if reg == 3: return self.cycles & M32
        if reg == 4: return self.leds
        if reg == 5:
            self._beat_commit(); r = (addr >> 2) & 7
            if r == 1: return (self.beat_flag << 1) | self.done
            if r == 2: return self.filt & M32
            if r == 3: return self.integ & M32
            if r == 4: return self.rr & 0xFFFF
            if r == 5: return self.beats
        return 0
    def store(self, addr, val, nbytes):
        reg = addr >> 28
        if reg == 1:
            o = addr & 0x1FFF
            self.dmem[o:o + nbytes] = (val & ((1 << (8 * nbytes)) - 1)).to_bytes(nbytes, 'little')
        elif reg == 2:
            if ((addr >> 2) & 3) == 0: self.tx.append(val & 0xFF)
        elif reg == 3: self.cycles = 0
        elif reg == 4:
            if nbytes == 4: self.leds = val & 0xFFFF
            else:
                sh = 8 * (addr & 2); self.leds = (self.leds & ~(((1 << (8 * nbytes)) - 1) << sh)) | ((val & ((1 << (8 * nbytes)) - 1)) << sh)
        elif reg == 5:
            r = (addr >> 2) & 7
            if r == 0:
                self.done = 0; self.beat_flag = 0
                v = val & 0xFFFF; self.pending = self.pipe.step(v - 65536 if v & 0x8000 else v); self.ready_at = self.cycles + self.HW_LATENCY
            elif r == 6 and (val & 1): self._beat_clear()

    # ---------------- decoder (done once per address, the code never changes) ----------------
    def _decode(self, ins):
        op = ins & 0x7F; rd = (ins >> 7) & 31; f3 = (ins >> 12) & 7; rs1 = (ins >> 15) & 31; rs2 = (ins >> 20) & 31; f7 = ins >> 25
        if op == 0x37: return (0, rd, 0, 0, ins & 0xFFFFF000, 0)
        if op == 0x17: return (1, rd, 0, 0, ins & 0xFFFFF000, 0)
        if op == 0x6F:
            imm = sext(((ins >> 31) << 20) | (((ins >> 12) & 0xFF) << 12) | (((ins >> 20) & 1) << 11) | (((ins >> 21) & 0x3FF) << 1), 21)
            return (2, rd, 0, 0, imm, 0)
        if op == 0x67: return (3, rd, rs1, 0, sext(ins >> 20, 12), 0)
        if op == 0x63:
            imm = sext(((ins >> 31) << 12) | (((ins >> 7) & 1) << 11) | (((ins >> 25) & 0x3F) << 5) | (((ins >> 8) & 0xF) << 1), 13)
            return (4, 0, rs1, rs2, imm, f3)
        if op == 0x03: return (5, rd, rs1, 0, sext(ins >> 20, 12), f3)
        if op == 0x23: return (6, 0, rs1, rs2, sext((f7 << 5) | rd, 12), f3)
        if op == 0x13: return (7, rd, rs1, 0, sext(ins >> 20, 12), f3 | (8 if (f3 == 5 and (ins >> 30) & 1) else 0))
        if op == 0x33: return (8, rd, rs1, rs2, 0, f3 | (8 if f7 == 0x20 else 0) | (16 if f7 == 1 else 0))
        return (9, 0, 0, 0, 0, 0)                                           # fence/ecall/...: acts as a NOP, like the core

    def run(self, max_steps, stop_tx=None):
        """execute up to max_steps instructions; stops early when len(self.tx) >= stop_tx (checked every 32 instructions)."""
        x = self.x; imem = self.imem; dec = self.dec; pc = self.pc; cyc = self.cycles
        for step in range(max_steps):
            idx = (pc >> 2) & 2047
            d = dec[idx]
            if d is None: d = dec[idx] = self._decode(imem[idx])
            k, rd, rs1, rs2, imm, aux = d
            npc = pc + 4
            if k == 7:                                                         # op-imm
                a = x[rs1]; f = aux & 7
                if   f == 0: v = (a + imm) & M32
                elif f == 1: v = (a << (imm & 31)) & M32
                elif f == 2: v = 1 if s32(a) < imm else 0
                elif f == 3: v = 1 if a < (imm & M32) else 0
                elif f == 4: v = (a ^ imm) & M32
                elif f == 5: v = (s32(a) >> (imm & 31)) & M32 if aux & 8 else a >> (imm & 31)
                elif f == 6: v = (a | imm) & M32
                else:        v = a & imm & M32
                if rd: x[rd] = v
            elif k == 5:                                                       # load
                addr = (x[rs1] + imm) & M32; self.cycles = cyc + step; w = self.load(addr); f = aux
                if   f == 2: v = w
                elif f == 0: v = (w >> (8 * (addr & 3))) & 0xFF; v = v - 256 if v & 0x80 else v
                elif f == 4: v = (w >> (8 * (addr & 3))) & 0xFF
                elif f == 1: v = (w >> (8 * (addr & 2))) & 0xFFFF; v = v - 65536 if v & 0x8000 else v
                else:        v = (w >> (8 * (addr & 2))) & 0xFFFF
                if rd: x[rd] = v & M32
            elif k == 6:                                                       # store
                self.cycles = cyc + step
                self.store((x[rs1] + imm) & M32, x[rs2], (1, 2, 4, 4)[aux & 3] if aux < 3 else 4)
            elif k == 4:                                                       # branch
                a = x[rs1]; b = x[rs2]; f = aux
                if   f == 0: t = a == b
                elif f == 1: t = a != b
                elif f == 4: t = s32(a) < s32(b)
                elif f == 5: t = s32(a) >= s32(b)
                elif f == 6: t = a < b
                else:        t = a >= b
                if t: npc = (pc + imm) & M32
            elif k == 8:                                                       # op
                a = x[rs1]; b = x[rs2]; f = aux & 7
                if aux & 16: v = (a * b) & M32                                  # mul
                elif f == 0: v = (a - b) & M32 if aux & 8 else (a + b) & M32
                elif f == 1: v = (a << (b & 31)) & M32
                elif f == 2: v = 1 if s32(a) < s32(b) else 0
                elif f == 3: v = 1 if a < b else 0
                elif f == 4: v = a ^ b
                elif f == 5: v = (s32(a) >> (b & 31)) & M32 if aux & 8 else a >> (b & 31)
                elif f == 6: v = a | b
                else:        v = a & b
                if rd: x[rd] = v
            elif k == 2:                                                       # jal
                if rd: x[rd] = npc
                npc = (pc + imm) & M32
            elif k == 3:                                                       # jalr
                t = ((x[rs1] + imm) & M32) & ~1
                if rd: x[rd] = npc
                npc = t
            elif k == 0:
                if rd: x[rd] = imm
            elif k == 1:
                if rd: x[rd] = (pc + imm) & M32
            pc = npc
            if stop_tx is not None and (step & 31) == 31 and len(self.tx) >= stop_tx: break
        self.pc = pc; self.cycles = cyc + step + 1
        return step + 1


class SimSerial:
    """A pyserial-like object connected to the simulated board:  write(bytes), read(n), close()."""
    def __init__(self, fw_dir=None, budget=3_000_000):
        fw_dir = fw_dir or os.path.join(HERE, '..', 'fw')
        imem, dmem = os.path.join(fw_dir, 'imem.hex'), os.path.join(fw_dir, 'dmem.hex')
        if not os.path.exists(imem):
            os.system('make -C "%s" all > /dev/null 2>&1' % fw_dir)                 # build the firmware if needed
        if not os.path.exists(imem):
            raise RuntimeError('the firmware image %s does not exist and could not be built: run  make -C fw  and fix the errors first' % imem)
        self.soc = RVBeatSoC(imem, dmem); self.budget = budget; self.timeout = None
    def write(self, data):
        for b in bytes(data): self.soc.rx.append(b)
        return len(data)
    def read(self, n=1):
        s = self.soc
        if len(s.tx) < n: s.run(self.budget, stop_tx=n)
        out = bytes(s.tx[:n]); del s.tx[:n]
        return out
    @property
    def in_waiting(self): return len(self.soc.tx)
    def reset_input_buffer(self): self.soc.tx.clear()
    def close(self): pass


if __name__ == '__main__':
    import time
    ser = SimSerial(); vec = os.path.join(HERE, '..', 'tb', 'vectors')
    xs = ecg_model.read_hex(os.path.join(vec, 'x.hex'), 16, True)
    ref = ecg_model.run(xs); n = int(sys.argv[1]) if len(sys.argv) > 1 else 300
    t0 = time.time(); ser.write(b'\xE1'); assert ser.read(6) == b'RESET\n'
    bad = 0
    for i in range(n):
        ser.write(bytes([0xA6, xs[i] & 255, (xs[i] >> 8) & 255])); p = ser.read(7)
        filt = int.from_bytes(p[1:3], 'little', signed=True); integ = int.from_bytes(p[3:5], 'little')
        if p[0] != 0xA5 or filt != ref['filt'][i] or integ != min(ref['mw'][i], 65535) or (p[5] & 1) != ref['beat'][i] or (p[5] & 2): bad += 1
    ser.write(b'\xE0'); line = b''
    while not line.endswith(b'\n'): line += ser.read(1)
    dt = time.time() - t0
    print('rvsim: %d samples through the real firmware in %.1f s (%d instructions): %d wrong packets' % (n, dt, ser.soc.cycles, bad))
    print('board says:', line.decode().strip())
