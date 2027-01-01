#!/usr/bin/env python3
# SPDX-License-Identifier: GPL-3.0-or-later
"""Writes icon.rgb565 beside this file: the 32 x 32 tile of the host menu (RGB565, little endian, 2048 bytes; record 4 of the .cor): a small space ship under stars,
drawn for this project (no graphics of the game)."""
import os
import struct

SHIP = ["......W......", "......W......", ".....WWW.....", ".....WCW.....", "R....WCW....R", "W...WWWWW...W", "W..WWWWWWW..W", "WWWWWRWRWWWWW", "WWW.RRWRR.WWW", "W....R.R....W"]
COL = {"W": (240, 240, 240), "R": (230, 40, 40), "C": (60, 160, 255)}
STARS = {(3, 4): (255, 255, 0), (9, 11): (0, 200, 255), (24, 3): (255, 80, 80), (28, 13): (255, 255, 255), (16, 7): (120, 255, 120), (5, 19): (255, 120, 255), (20, 1): (120, 120, 255)}
px = [[(0, 0, 16)] * 32 for _ in range(32)]
for (x, y), c in STARS.items():
    px[y][x] = c
for j, row in enumerate(SHIP):
    for i, k in enumerate(row):
        if k in COL:
            for a in range(4):
                px[11 + 2 * j + a // 2][3 + 2 * i + a % 2] = COL[k]
out = b"".join(struct.pack("<H", ((r >> 3) << 11) | ((g >> 2) << 5) | (b >> 3)) for row in px for r, g, b in row)
open(os.path.join(os.path.dirname(os.path.abspath(__file__)), "icon.rgb565"), "wb").write(out)
