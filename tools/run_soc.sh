#!/bin/sh
# Full-system test: builds the firmware, then simulates the whole SoC running it.   usage:  sh tools/run_soc.sh [NS] [rtl_root] [tb_root]
#   NS = number of ECG samples (default 600 = 2.4 s; about 40 s.  1200 takes about 1.2 minutes, max 3000)
#   PREBUILT=1 sh tools/run_soc.sh      uses the instructor's pre-built reference firmware (fw/prebuilt/) instead of building yours:
#                                       use it ONLY to unblock yourself while the firmware is not ready.
cd "$(dirname "$0")/.." || exit 1
NS=${1:-600}; RTL=${2:-rtl}; TB=${3:-tb}
if [ "$PREBUILT" = "1" ]; then
  IM=fw/prebuilt/imem_ref.hex; DM=fw/prebuilt/dmem_ref.hex; echo "(using the pre-built reference firmware)"
else
  make -C fw all > /tmp/fw_build.log 2>&1 || { echo "FIRMWARE BUILD FAILED:"; tail -20 /tmp/fw_build.log; exit 1; }
  grep "ISA check" /tmp/fw_build.log; IM=fw/imem.hex; DM=fw/dmem.hex
fi
Y=$RTL/yours; G=$RTL/given
OUT=${TMPDIR:-/tmp}/soc_beat.vvp
iverilog -g2012 -s tb_soc_beat -P tb_soc_beat.NS=$NS -P tb_soc_beat.IMEM=\"$IM\" -P tb_soc_beat.DMEM=\"$DM\" -I $RTL/include -o $OUT $TB/soc/tb_soc_beat.sv $G/*.sv $Y/*.sv 2>&1 | grep -v -E "sorry|constant selects"
[ -f $OUT ] || { echo "COMPILE ERROR"; exit 1; }
start=$(date +%s)
timeout 1800 vvp $OUT | grep -v -E "WARNING|finish called" | tee /tmp/soc_run.log
python3 tools/soc_report.py /tmp/soc_run.log $(( $(date +%s) - start ))
