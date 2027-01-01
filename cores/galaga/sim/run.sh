#!/usr/bin/env bash
# All simulations of the core.   run.sh WORKDIR [galaga.rom]     (needs ghdl, verilator, g++, python3; about 3 minutes)
# Without a ROM image the unit bench and the filter comparison alone run.  With one: the whole core takes it through the app's window and boots a copy with a short RAM test
# (l2/fastboot.py) for 90 frames; the pictures land in WORKDIR/core.  A longer run goes on from there: see the head of l2/tb_core.cpp.
set -euo pipefail
here=$(cd "$(dirname "$0")" && pwd); core=$(cd "$here/.." && pwd); mkdir -p "$1"; w=$(cd "$1" && pwd)
units() {
  mkdir -p "$w/u"; cd "$w/u"
  verilator --cc --exe --build -j 2 -O3 -Wno-fatal -Wno-lint -Wno-style --top-module tb_units -Mdir vm -CFLAGS "-O2" "$here/l2/tb_units.v" "$here/l2/tb_units.cpp" \
    "$core/rtl/galaga_rotw.v" "$core/rtl/galaga_romwin.v" "$core/rtl/galaga_audio.v" "$core/rtl/galaga_tdpram.v" > build.log 2>&1 || { tail -20 build.log; return 1; }
  vm/Vtb_units
}
whole() {
  "$here/machine/build.sh" "$w" > /dev/null; "$here/l2/build_core.sh" "$w" > /dev/null; mkdir -p "$w/core"
  python3 "$here/l2/fastboot.py" "$1" "$w/fast.rom"; SAVE="$w/core/c90" "$w/vc/Vlayer2_galaga" "$w/fast.rom" "$w/core" 90 10
}
rom=${2:+$(realpath "$2")}
units & a=$!; "$here/l2/lpf.sh" "$w/lpf" & f=$!; b=
if [ -n "$rom" ]; then whole "$rom" & b=$!; fi
r=0; wait $a || r=1; wait $f || r=1; [ -z "$b" ] || wait $b || r=1
[ $r = 0 ] && echo "simulations: all pass" || echo "simulations: FAILED"; exit $r
