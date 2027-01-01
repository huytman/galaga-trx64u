#!/usr/bin/env bash
# VHDL machine -> Verilog (ghdl synth) -> Verilator model.  build.sh WORKDIR ; needs ghdl, verilator, g++
set -euo pipefail
core=$(cd "$(dirname "$0")/../.." && pwd); w=${1:?work directory}; mkdir -p "$w"; w=$(cd "$w" && pwd); cd "$w"
fl=(--std=08 -fsynopsys -fexplicit -frelaxed --workdir="$w")
# ghdl names an instance's output wires <label>_<port>; "cpu1" would clash with the signals cpu1_do etc. Labels only, in a copy.
rm -rf vhd; mkdir vhd; cp "$core"/rtl/src/*.vhd vhd/
sed -i -E 's/^cpu([123]) : entity/u_cpu\1 : entity/' vhd/galaga.vhd
sed -i -E 's/^(\s*)alu : T80_ALU/\1u_alu : T80_ALU/I' vhd/T80.vhd
ghdl -i "${fl[@]}" vhd/*.vhd
ghdl -m "${fl[@]}" galaga > ghdl.log 2>&1 || { cat ghdl.log; exit 1; }
# --latches: cs54xx_irq_cnt is reset and never used, which ghdl calls a latch
ghdl synth "${fl[@]}" --latches --out=verilog galaga > raw.v 2> synth.log || { grep -A3 error synth.log; exit 1; }
# T80's port "DO" is a Verilog keyword once ghdl writes it in lower case
sed -E 's/\bdo\b/do_o/g' raw.v > galaga_syn.v
verilator --cc --exe --build --savable -j 4 -O3 -Wno-fatal -Wno-lint -Wno-style --top-module galaga -Mdir vm -CFLAGS "-O2" \
  galaga_syn.v "$core/rtl/galaga_tdpram.v" "$core/sim/machine/tb_machine.cpp" > verilator.log 2>&1 || { grep -A3 '%Error' verilator.log | head -40; exit 1; }
echo "$w/vm/Vgalaga"
