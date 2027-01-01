#!/usr/bin/env python3
"""galaga.rom -> a copy for simulation only: the game's RAM test makes 1 pass per area in place of 10 and 30, which saves about 800 frames of its start.
A filler byte keeps the sum of the program ROM at 0, so the game's own ROM test still runs and passes.   fastboot.py IN OUT   (never use OUT on the machine)"""
import sys
d = bytearray(open(sys.argv[1], "rb").read())
assert len(d) == 43008 and d[0x3378:0x337A] == b"\x06\x0a" and d[0x347F:0x3481] == b"\x06\x1e" and d[0x3FFE] == 0xFF, "not the Midway Set 1 image"
d[0x3379] = d[0x3480] = 1
d[0x3FFE] = (d[0x3FFE] - sum(d[0x3000:0x4000])) & 255
assert sum(d[0x3000:0x4000]) & 255 == 0
open(sys.argv[2], "wb").write(d)
