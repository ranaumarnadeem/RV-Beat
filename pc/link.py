"""link.py - talks to the RV-Beat board over a serial port (USB cable).

Protocol (the same as in fw/main.c):
   PC -> board : 0xA6, sample low byte, sample high byte     (one ECG sample, signed 16 bit, little endian)
                 0xE0                                         (end of recording: the board answers with ONE text line, see parse_summary)
                 0xE1                                         (reset: the board answers with the 6 bytes "RESET\\n")
   board -> PC : 7 bytes after every sample:  0xA5, filt low, filt high, integ low, integ high, flags, bpm
                 flags: bit0 = a heartbeat was found in this sample, bit1 = the hardware and the software result differ (should never happen)
   Rule: send ONE sample, then wait for its 7-byte answer (lock-step). Never send the next sample before the answer has arrived.
"""
import os, sys, struct
from collections import namedtuple
HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, os.path.join(HERE, '..', 'tools')); sys.path.insert(0, HERE)

Packet = namedtuple('Packet', 'filt integ beat mismatch bpm')      # filt: signed 16 bit, integ: 0..65535, beat/mismatch: 0 or 1, bpm: 0..255

def open_port(port, baud=115200, timeout=2.0):                      # GIVEN
    """'fake' = pure-Python pretend board | 'iss' = the real firmware on the RISC-V simulator | anything else = a serial port, e.g. COM5 or /dev/ttyUSB1"""
    if port == 'fake':
        from fake_board import FakeSerial; return FakeSerial()
    if port == 'iss':
        from rvsim import SimSerial; return SimSerial()
    import serial                                                    # pip install pyserial
    return serial.Serial(port, baud, timeout=timeout)

def parse_summary(line):
    """Turn the text line  'END n=1200 beats=8 bpm=69 sw=435 hw=48 mism=0'  into a dict {'n': 1200, 'beats': 8, 'bpm': 69, 'sw': 435, 'hw': 48, 'mism': 0}."""
    words = line.split()                                   # 'END n=1200 beats=8 ...' -> ['END', 'n=1200', 'beats=8', ...]
    if not words or words[0] != 'END':                     # the line must start with END, otherwise it is not a summary
        raise ValueError('not a summary line: %r' % line)
    result = {}
    for word in words[1:]:                                 # skip 'END'
        key, value = word.split('=')                       # 'bpm=69' -> 'bpm', '69'
        result[key] = int(value)                           # store the number as an int
    return result

class BoardLink:
    def __init__(self, port='fake', baud=115200):
        self.ser = open_port(port, baud)

    def send_sample(self, x):
        """Send one ECG sample x (a Python int, -32768 .. 32767)."""
        u = x & 0xFFFF                                     # two's complement 16 bit: -1 -> 0xFFFF, -300 -> 0xFED4
        lo = u & 0xFF                                      # low byte goes first (little endian)
        hi = u >> 8                                        # high byte second
        self.ser.write(bytes([0xA6, lo, hi]))              # command byte 0xA6 = "here is one sample"

    def read_packet(self):
        """Wait for the 7-byte answer and return it as a Packet. Raise TimeoutError if less than 7 bytes arrive, ValueError if the first byte is not 0xA5."""
        raw = self.ser.read(7)                             # pyserial returns FEWER bytes if the timeout (2 s) runs out
        if len(raw) < 7:
            raise TimeoutError('board answer too short: got %d of 7 bytes %r (board not answering? wrong port?)' % (len(raw), raw))
        if raw[0] != 0xA5:
            raise ValueError('bad packet header 0x%02X, expected 0xA5 (packet %s)' % (raw[0], raw.hex(' ')))
        filt  = int.from_bytes(raw[1:3], 'little', signed=True)    # signed 16 bit: 0xFF 0xFF -> -1
        integ = int.from_bytes(raw[3:5], 'little')                 # unsigned 16 bit: 0 .. 65535
        beat     = raw[5] & 1                                      # flags bit0 = beat found in this sample
        mismatch = (raw[5] >> 1) & 1                               # flags bit1 = hardware and software disagree
        bpm   = raw[6]                                             # heart rate, 0 until two beats are known
        return Packet(filt, integ, beat, mismatch, bpm)

    def process(self, x):                                           # GIVEN: one full round trip
        self.send_sample(x); return self.read_packet()

    def reset(self):                                                # GIVEN
        self.ser.write(bytes([0xE1])); ans = self.ser.read(6)
        if ans != b'RESET\n': raise RuntimeError('no RESET answer from the board (got %r)' % ans)

    def finish(self):                                               # GIVEN: ask for the summary line
        self.ser.write(bytes([0xE0])); line = b''
        while not line.endswith(b'\n'):
            ch = self.ser.read(1)
            if not ch: raise TimeoutError('no summary line from the board')
            line += ch
        return parse_summary(line.decode().strip())

    def close(self): self.ser.close()
