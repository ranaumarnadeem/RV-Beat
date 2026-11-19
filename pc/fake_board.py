"""fake_board.py - a pretend RV-Beat board for developing the PC software WITHOUT a board.  GIVEN.
It understands the same commands as fw/main.c and answers with the numbers of tools/ecg_model.py.
(The cycle counts in its summary line are nominal values, 436 software / 48 hardware.)
It behaves like a pyserial port:  write(bytes), read(n), close()."""
import os, sys
sys.path.insert(0, os.path.join(os.path.dirname(os.path.abspath(__file__)), '..', 'tools'))
import ecg_model

class FakeSerial:
    def __init__(self):
        self.pipe = ecg_model.Pipeline(); self.inbuf = bytearray(); self.out = bytearray(); self._reset()
    def _reset(self):
        self.pipe.reset(); self.rr = []; self.n = 0; self.beats = 0; self.bpm = 0
    def write(self, data):
        self.inbuf += bytes(data)
        while self.inbuf:
            c = self.inbuf[0]
            if c == 0xA6:                                                    # one ECG sample
                if len(self.inbuf) < 3: return len(data)
                u = self.inbuf[1] | (self.inbuf[2] << 8); del self.inbuf[:3]
                r = self.pipe.step(u - 65536 if u & 0x8000 else u); self.n += 1
                if r['beat']:
                    self.beats += 1
                    if r['rr'] > 0: self.rr.append(r['rr']); self.bpm = ecg_model.bpm_from_rr(self.rr)
                ig = min(r['mw'], 65535)
                self.out += bytes([0xA5, r['filt'] & 255, (r['filt'] >> 8) & 255, ig & 255, ig >> 8, r['beat'], self.bpm])
            elif c == 0xE0:                                                  # end of recording
                del self.inbuf[:1]
                self.out += ('END n=%d beats=%d bpm=%d sw=436 hw=48 mism=0\n' % (self.n, self.beats, self.bpm)).encode()
            elif c == 0xE1:                                                  # reset
                del self.inbuf[:1]; self._reset(); self.out += b'RESET\n'
            else: del self.inbuf[:1]                                         # garbage: ignore
        return len(data)
    def read(self, n=1):
        out = bytes(self.out[:n]); del self.out[:n]; return out
    @property
    def in_waiting(self): return len(self.out)
    def reset_input_buffer(self): self.out.clear()
    def close(self): pass
