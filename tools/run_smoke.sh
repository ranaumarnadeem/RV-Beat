#!/bin/sh
# Quick check of a module against the golden model.   usage:  sh tools/run_smoke.sh <module> [rtl_root]
#   modules: fir_bp deriv_sq mov_int peak_det beat_pipe        Run it from the project root.  (Needs Icarus Verilog and Python 3.)
cd "$(dirname "$0")/.." || exit 1
M=$1; RTL=${2:-rtl}; Y=$RTL/yours
[ -n "$M" ] || { echo "usage: sh tools/run_smoke.sh <module>"; exit 2; }
case $M in
  fir_bp|deriv_sq|mov_int|peak_det) FILES="$Y/$M.sv";;
  beat_pipe) FILES="$Y/fir_bp.sv $Y/deriv_sq.sv $Y/mov_int.sv $Y/peak_det.sv $Y/beat_pipe.sv";;
  *) echo "unknown module $M"; exit 2;;
esac
OUT=${TMPDIR:-/tmp}/smoke_$M.vvp
iverilog -g2012 -s smoke_$M -I $RTL/include -o $OUT tb/smoke/smoke_$M.sv $FILES 2>&1 | grep -v -E "sorry|constant selects"
[ -f $OUT ] || { echo "$M: COMPILE ERROR (see messages above)"; exit 1; }
timeout 120 vvp $OUT | grep -v -E "WARNING|finish called" > ${TMPDIR:-/tmp}/smoke_$M.log
python3 tools/smoke_check.py $M ${TMPDIR:-/tmp}/smoke_$M.log
