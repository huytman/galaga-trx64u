#!/usr/bin/env python3
# SPDX-License-Identifier: GPL-3.0-or-later
"""Prints the sha256 table of cores/galaga/rtl/NOTICE.   make_notice.py UPSTREAM_RTL_DIR   (a checkout of Arcade-Galaga_MiSTer at the commit NOTICE names)"""
import hashlib
import pathlib
import sys
up = pathlib.Path(sys.argv[1])
here = pathlib.Path(__file__).resolve().parent.parent / "cores/galaga/rtl/src"
sha = lambda p: hashlib.sha256(p.read_bytes()).hexdigest()
for p in sorted(here.glob("*.vhd")):
    u = next(iter(up.rglob(p.name)), None)
    if u is None:                       # this project's own file
        continue
    a, b = sha(u), sha(p)
    print(f"  {p.name:18} upstream {a}\n  {'':18} here     {b if a != b else 'the same'}{' CHANGED' if a != b else ''}")
