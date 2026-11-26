#!/bin/sh
# Run one unit test.   usage:  sh tools/run_unit.sh <module> [rtl_root] [tb_root]
#   sh tools/run_unit.sh fir_bp           your module  (rtl/yours/fir_bp.sv)  with your testbench (tb/unit/tb_fir_bp.sv)
# Modules: fir_bp deriv_sq mov_int peak_det beat_pipe beat_periph
# Needs Icarus Verilog (iverilog + vvp). Run it from the project root folder.
cd "$(dirname "$0")/.." || exit 1
M=$1; RTL=${2:-rtl}; TB=${3:-tb}
[ -n "$M" ] || { echo "usage: sh tools/run_unit.sh <module>"; exit 2; }
[ -f "$TB/unit/tb_$M.sv" ] || { echo "$M: NO TESTBENCH FOUND (expected $TB/unit/tb_$M.sv)"; exit 2; }
Y=$RTL/yours
case $M in
  fir_bp|deriv_sq|mov_int|peak_det) FILES="$Y/$M.sv";;
  beat_pipe)   FILES="$Y/fir_bp.sv $Y/deriv_sq.sv $Y/mov_int.sv $Y/peak_det.sv $Y/beat_pipe.sv";;
  beat_periph) FILES="$Y/fir_bp.sv $Y/deriv_sq.sv $Y/mov_int.sv $Y/peak_det.sv $Y/beat_pipe.sv $Y/beat_periph.sv";;
  *) echo "unknown module $M"; exit 2;;
esac
OUT=${TMPDIR:-/tmp}/unit_$M.vvp
iverilog -g2012 -s tb_$M -I $RTL/include -o $OUT $TB/unit/tb_$M.sv $FILES 2>&1 | grep -v -E "sorry|constant selects" || true
[ -f $OUT ] || { echo "$M: COMPILE ERROR (see messages above)"; exit 1; }
timeout 300 vvp $OUT | grep -v -E "WARNING|finish called"
