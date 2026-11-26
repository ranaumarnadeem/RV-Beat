# build.tcl - builds the FPGA bitstream with Vivado in batch mode (no project needed).  GIVEN.
#   Run from the PROJECT ROOT folder:    vivado -mode batch -source fpga/build.tcl
#   Needs fw/imem.hex and fw/dmem.hex (run  make -C fw  first).  Results go to fpga/build/: rvbeat.bit, utilization.rpt, timing.rpt
set part   xc7a35tcpg236-1                       ;# Basys 3.  (Arty A7-35T: xc7a35ticsg324-1L, Nexys A7-100T: xc7a100tcsg324-1)
set root   [pwd]
set outdir $root/fpga/build
file mkdir $outdir
file copy -force $root/fw/imem.hex $outdir/imem.hex
file copy -force $root/fw/dmem.hex $outdir/dmem.hex
read_verilog -sv [glob $root/rtl/given/*.sv] [glob $root/rtl/yours/*.sv] $root/fpga/clk_gen.sv $root/fpga/seg7_bpm.sv $root/fpga/fpga_top.sv
read_xdc $root/fpga/basys3.xdc
cd $outdir                                        ;# $readmemh("imem.hex") is looked up in the current folder
synth_design -top fpga_top -part $part -include_dirs $root/rtl/include
opt_design
place_design
route_design
report_utilization    -file $outdir/utilization.rpt
report_timing_summary -file $outdir/timing.rpt -delay_type min_max -max_paths 10
write_bitstream -force $outdir/rvbeat.bit
puts "=== done: see $outdir/utilization.rpt, $outdir/timing.rpt (WNS must be >= 0) and $outdir/rvbeat.bit ==="
