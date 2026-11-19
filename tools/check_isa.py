#!/usr/bin/env python3
"""check_isa.py <imem.hex> : checks that the program only uses instructions the RV-Beat core can execute (RV32I without fence/ecall/csr, plus MUL).
A divide, a 64-bit multiply (mulh...) or a compressed instruction would silently do the wrong thing on the board - this finds them."""
import sys
NAMES = {0x37: 'lui', 0x17: 'auipc', 0x6F: 'jal'}
def ok(w):
    op = w & 0x7F; f3 = (w >> 12) & 7; f7 = (w >> 25) & 0x7F
    if op in (0x37, 0x17, 0x6F): return True
    if op == 0x67: return f3 == 0
    if op == 0x63: return f3 in (0, 1, 4, 5, 6, 7)
    if op == 0x03: return f3 in (0, 1, 2, 4, 5)
    if op == 0x23: return f3 in (0, 1, 2)
    if op == 0x13:
        if f3 == 1: return f7 == 0
        if f3 == 5: return f7 in (0, 0x20)
        return True
    if op == 0x33:
        if f7 == 1: return f3 == 0                    # only MUL (not mulh, mulhsu, mulhu, div, rem)
        if f7 == 0: return True
        if f7 == 0x20: return f3 in (0, 5)            # sub, sra
        return False
    return False
words = [int(l, 16) for l in open(sys.argv[1]) if l.strip()]
bad = [(i, w) for i, w in enumerate(words) if not ok(w)]
if bad:
    print('ISA CHECK FAILED: %d instruction(s) the core cannot execute:' % len(bad))
    for i, w in bad[:10]: print('  address 0x%04x : %08x' % (i * 4, w))
    sys.exit(1)
print('ISA check OK: %d instructions, all supported by the core' % len(words))
