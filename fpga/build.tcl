# S20: Nexys A7-100T batch build. Run: vivado -mode batch -source fpga/build.tcl
# Compile team firmware first (fw/imem.hex and fw/dmem.hex).
set part xc7a100tcsg324-1
set root [file normalize [file join [file dirname [info script]] ..]]
set outdir [file join $root fpga build]
file mkdir $outdir
foreach image {imem.hex dmem.hex} {
    set source [file join $root fw $image]
    if {![file exists $source]} { error "Missing $source: build the team firmware first." }
    file copy -force $source [file join $outdir $image]
}
# Set cwd before read_xdc/synthesis so Vivado 2018.2 creates .Xil consistently.
cd $outdir
file mkdir .Xil
read_verilog -sv [glob $root/rtl/given/*.sv] [glob $root/rtl/yours/*.sv] $root/fpga/clk_gen.sv $root/fpga/seg7_bpm.sv $root/fpga/fpga_top.sv
# sim_models/xilinx_stubs.sv is simulation-only; Vivado uses real primitives.
read_xdc $root/fpga/nexys_a7_100t.xdc
synth_design -top fpga_top -part $part -include_dirs $root/rtl/include
opt_design
place_design
phys_opt_design
route_design
report_utilization -file $outdir/utilization.rpt
report_timing_summary -file $outdir/timing.rpt -delay_type min_max -max_paths 10 -report_unconstrained
report_clocks -file $outdir/clocks.rpt
report_io -file $outdir/io.rpt
report_drc -file $outdir/drc.rpt
write_checkpoint -force $outdir/rvbeat_routed.dcp
set setup_path [get_timing_paths -delay_type max -max_paths 1]
set hold_path [get_timing_paths -delay_type min -max_paths 1]
if {![llength $setup_path] || ![llength $hold_path]} { error "Missing timing paths: inspect timing.rpt." }
set wns [get_property SLACK $setup_path]
set whs [get_property SLACK $hold_path]
if {$wns < 0 || $whs < 0} { error "Timing failed (setup $wns ns, hold $whs ns): inspect timing.rpt before programming." }
write_bitstream -force $outdir/rvbeat.bit
puts "Nexys A7-100T: $outdir/rvbeat.bit; setup slack $wns ns, hold slack $whs ns"
