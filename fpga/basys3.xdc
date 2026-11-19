# basys3.xdc - pin and timing constraints for the Digilent Basys 3 board (Artix-7 XC7A35T-1CPG236C).  Pin numbers are taken from Digilent's Basys-3-Master.xdc.
# A port name in this file must be EXACTLY the port name in fpga_top.sv.
set_property CFGBVS VCCO [current_design]
set_property CONFIG_VOLTAGE 3.3 [current_design]

# ---- 100 MHz board clock (given) ----
set_property -dict { PACKAGE_PIN W5   IOSTANDARD LVCMOS33 } [get_ports {clk100}]
create_clock -add -name sys_clk_pin -period 10.00 -waveform {0 5} [get_ports clk100]

# ---- reset button (centre button) and USB-UART (given) ----
set_property -dict { PACKAGE_PIN U18  IOSTANDARD LVCMOS33 } [get_ports {btnC}]
set_property -dict { PACKAGE_PIN B18  IOSTANDARD LVCMOS33 } [get_ports {RsRx}]
set_property -dict { PACKAGE_PIN A18  IOSTANDARD LVCMOS33 } [get_ports {RsTx}]

# ---- the 16 LEDs ----
# TODO 1: LED pins
#   One line per LED, like the lines for clk100 and btnC above:  set_property -dict { PACKAGE_PIN <pin> IOSTANDARD LVCMOS33 } [get_ports {led[<n>]}]
#   Pins of the Basys 3 LEDs 0 .. 15:  0=U16 1=E19 2=U19 3=V19 4=W18 5=U15 6=U14 7=V14 8=V13 9=V3 10=W3 11=U3 12=P3 13=N3 14=P1 15=L1
#   (LED 7..0 show the heart rate in binary, LED 15 blinks with every heartbeat.)

# ---- 4-digit 7-segment display: segments (active low) and digit selects (active low) ----
# TODO 2: 7-segment pins
#   Same idea for seg[0] .. seg[6], dp and an[0] .. an[3].
#   Pins: seg[0]=W7 seg[1]=W6 seg[2]=U8 seg[3]=V8 seg[4]=U5 seg[5]=V5 seg[6]=U7 dp=V7 an[0]=U2 an[1]=U4 an[2]=V4 an[3]=W4

# ---- timing exceptions (given): the button, the UART lines and the display outputs are not synchronous to the clock ----
set_false_path -from [get_ports {btnC RsRx}]
set_false_path -to   [get_ports {RsTx led[*] seg[*] dp an[*]}]
