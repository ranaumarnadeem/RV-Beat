#!/bin/sh
# check_setup.sh - checks that the tools you need are installed.   Run:  sh tools/check_setup.sh
ok=0; miss=0
chk() {   # chk <command> <version-flag> <how to install>
  if command -v "$1" >/dev/null 2>&1; then printf "  %-26s OK       %s\n" "$1" "$($1 $2 2>&1 | head -n 1 | cut -c1-60)"; ok=$((ok+1))
  else printf "  %-26s MISSING  -> %s\n" "$1" "$3"; miss=$((miss+1)); fi
}
echo "Required for every student:"
chk iverilog -V "Ubuntu/WSL: sudo apt install iverilog     Windows: Icarus Verilog installer (bleyer.org/icarus)"
chk vvp -V "comes with Icarus Verilog"
chk python3 --version "Ubuntu: sudo apt install python3     Windows: python.org (tick 'Add to PATH')"
chk make --version "Ubuntu: sudo apt install make          Windows: use WSL"
echo "Required for the firmware / software tasks (S15, S16, S17):"
chk riscv64-unknown-elf-gcc --version "Ubuntu: sudo apt install gcc-riscv64-unknown-elf binutils-riscv64-unknown-elf"
chk gcc --version "Ubuntu: sudo apt install build-essential"
echo "Python packages (PC application tasks S17, S18, S19, S20):"
for m in numpy matplotlib serial; do
  if python3 -c "import $m" >/dev/null 2>&1; then printf "  %-26s OK\n" "python: $m"; else printf "  %-26s MISSING  -> pip install %s\n" "python: $m" "$( [ $m = serial ] && echo pyserial || echo $m )"; fi
done
echo "Optional / FPGA tasks:"
chk gtkwave --version "Ubuntu: sudo apt install gtkwave   (to look at waveforms)"
chk verilator --version "Ubuntu: sudo apt install verilator  (lint: verilator --lint-only ...)"
chk vivado -version "Xilinx Vivado - only needed by S20 (and the instructor)"
echo; echo "Quick self-check of the whole kit (should print PASS lines for the given parts):"
sh tools/run_smoke.sh fir_bp 2>&1 | tail -n 1
