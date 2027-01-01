#!/usr/bin/env bash
# galaga_lpf against the original filter with the constants of all three channels.   lpf.sh WORKDIR   (ghdl; about half a minute)
set -euo pipefail
core=$(cd "$(dirname "$0")/../.." && pwd); mkdir -p "$1"; cd "$1"; F="--std=08 -fsynopsys -frelaxed"
ghdl -a $F "$core/rtl/src/sound_lpf.vhd" "$core/rtl/src/galaga_lpf.vhd" "$core/sim/l2/tb_lpf.vhd"; ghdl -e $F tb_lpf; p=()
for v in "150000 22000 470000 2133 1" "47000 10000 150000 2133 2" "100000 22000 220000 21333 3"; do set -- $v
  { ghdl -r $F tb_lpf -gR1=$1 -gR2=$2 -gR5=$3 -gDT=$4 -gSEED=$5 > "lpf$5.log" 2>&1; r=$?; echo "filter $5: $(grep -o '[0-9]* samples.*' "lpf$5.log" || tail -1 "lpf$5.log")"; exit $r; } & p+=($!); done
r=0; for i in "${p[@]}"; do wait "$i" || r=1; done; exit $r
