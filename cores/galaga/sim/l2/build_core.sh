#!/usr/bin/env bash
# The whole core as a Verilator model.  build_core.sh WORKDIR ; WORKDIR must hold galaga_syn.v from ../machine/build.sh
set -euo pipefail
core=$(cd "$(dirname "$0")/../.." && pwd); w=$(cd "${1:?work directory}" && pwd); cd "$w"
rtl=$(ls "$core"/rtl/galaga_*.v)
verilator --cc --exe --build --savable -j 4 -O3 -Wno-fatal -Wno-lint -Wno-style --top-module layer2_galaga -Mdir vc -CFLAGS "-O2" \
  "$core/layer2_galaga.v" $rtl galaga_syn.v "$core/sim/l2/sim_prims.v" "$core/sim/l2/tb_core.cpp" > core.log 2>&1 || { grep -A3 -E '%Error|error:' core.log | head -40; exit 1; }
echo "$w/vc/Vlayer2_galaga"
