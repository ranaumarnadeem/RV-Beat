#!/bin/sh
# status.sh - one-page progress report: runs the tests of EVERY task and prints PASS / FAIL / INCOMPLETE.
#   sh tools/status.sh                 your files (rtl/ and tb/) - what a student or the integration captain runs
#   sh tools/status.sh rtl tb full     also runs the slow full-system tests (SoC simulation with firmware, FPGA top level)
#   sh tools/status.sh <rtl_root> <tb_root>   test other folders (e.g. the instructor's reference: solution/rtl solution/tb)
cd "$(dirname "$0")/.." || exit 1
RTL=${1:-rtl}; TB=${2:-tb}; FULL=$3
row() { printf "  %-40s %s\n" "$1" "$2"; }
echo "RV-Beat status   (rtl = $RTL, tb = $TB)"
echo "--- hardware stage modules: quick check against the golden model (first samples)"
for m in fir_bp deriv_sq mov_int peak_det beat_pipe; do row "$m" "$(sh tools/run_smoke.sh $m $RTL 2>&1 | tail -n 1 | sed 's/.*smoke test: //')"; done
echo "--- unit testbenches (module + testbench together)"
for m in fir_bp deriv_sq mov_int peak_det beat_pipe beat_periph; do row "tb_$m" "$(sh tools/run_unit.sh $m $RTL $TB 2>&1 | tail -n 1 | sed 's/^[a-z_]*: //')"; done
echo "--- firmware and PC software"
if make -C fw all > /tmp/fw_status.log 2>&1; then row "firmware build (fw/)" "OK  $(grep 'ISA check' /tmp/fw_status.log)"; else row "firmware build (fw/)" "FAILED (run: make -C fw)"; fi
row "sw_pipeline.c on the PC (host_test)" "$(make -s -C fw host_test 2>&1 | tail -n 1 | sed 's/^host_test: //')"
row "PC link + fake board (selftest)"   "$(python3 pc/selftest.py --port fake --n 300 2>&1 | tail -n 1 | sed 's/^selftest: //')"
row "PC link + real firmware (selftest)" "$(python3 pc/selftest.py --port iss --n 300 2>&1 | tail -n 1 | sed 's/^selftest: //')"
if [ "$FULL" = "full" ]; then
  echo "--- full system (slow)"
  row "SoC simulation with firmware (300 samples)" "$(sh tools/run_soc.sh 300 $RTL $TB 2>&1 | grep -E 'RESULT' | tail -n 1)"
  row "FPGA top level simulation" "$(sh tools/run_top.sh 2>&1 | tail -n 1)"
fi
