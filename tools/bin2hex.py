#!/usr/bin/env python3
"""bin2hex.py <in.bin> <out.hex> : turns a binary file into a text file with one 32-bit word (8 hex digits) per line, as $readmemh wants it."""
import sys, struct
data = open(sys.argv[1], 'rb').read()
if len(data) % 4: data += b'\0' * (4 - len(data) % 4)
words = struct.unpack('<%dI' % (len(data) // 4), data) if data else (0,)
open(sys.argv[2], 'w').write(''.join('%08x\n' % w for w in words))
print('%s: %d words (%d bytes)' % (sys.argv[2], len(words), len(words) * 4))
