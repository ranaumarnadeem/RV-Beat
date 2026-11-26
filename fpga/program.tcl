# program.tcl - loads the bitstream into the board (USB cable plugged in, board switched on).  GIVEN.
#   Run from the PROJECT ROOT folder:    vivado -mode batch -source fpga/program.tcl
open_hw_manager
connect_hw_server
open_hw_target
set dev [lindex [get_hw_devices] 0]
current_hw_device $dev
set_property PROGRAM.FILE [pwd]/fpga/build/rvbeat.bit $dev
program_hw_devices $dev
close_hw_manager
puts "=== board programmed ==="
