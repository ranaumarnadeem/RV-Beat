#!/bin/sh
# Simulates the FPGA top level (fpga/fpga_top.sv) with the firmware.   usage:  sh tools/run_top.sh      (PREBUILT=1 uses the pre-built reference firmware)
cd "$(dirname "$0")/.." || exit 1
if [ "$PREBUILT" = "1" ]; then IM=fw/prebuilt/imem_ref.hex; DM=fw/prebuilt/dmem_ref.hex
else make -C fw all > /tmp/fw_build.log 2>&1 || { echo "FIRMWARE BUILD FAILED"; tail -20 /tmp/fw_build.log; exit 1; }; IM=fw/imem.hex; DM=fw/dmem.hex; fi
OUT=${TMPDIR:-/tmp}/fpga_top.vvp
iverilog -g2012 -s tb_fpga_top -P tb_fpga_top.IMEM=\"$IM\" -P tb_fpga_top.DMEM=\"$DM\" -I rtl/include -o $OUT tb/soc/tb_fpga_top.sv rtl/given/*.sv rtl/yours/*.sv fpga/clk_gen.sv fpga/seg7_bpm.sv fpga/fpga_top.sv fpga/sim_models/xilinx_stubs.sv 2>&1 | grep -v -E "sorry|constant selects"
[ -f $OUT ] || { echo "COMPILE ERROR"; exit 1; }
timeout 600 vvp $OUT | grep -v -E "WARNING|finish called"
