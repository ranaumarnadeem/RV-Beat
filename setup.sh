#!/bin/sh
# setup.sh - installs what RV-Beat needs on Ubuntu / WSL, then checks it.   Run:  sh setup.sh
# Safe to run again: it only installs what is missing. The Python packages go into .venv, not into your system.
# Not included: Vivado (only needed to build the FPGA bitstream).
set -e
cd "$(dirname "$0")"

command -v apt-get >/dev/null 2>&1 || {
  echo "setup.sh supports Ubuntu / Debian / WSL only. Install the tools listed below by hand:"
  sh tools/check_setup.sh; exit 1; }

missing=""
need() { command -v "$1" >/dev/null 2>&1 || missing="$missing $2"; }      # need <command> <apt package>
need iverilog iverilog
need make make
need gcc gcc
need riscv64-unknown-elf-gcc gcc-riscv64-unknown-elf
need riscv64-unknown-elf-objcopy binutils-riscv64-unknown-elf
python3 -c "import venv, ensurepip" >/dev/null 2>&1 || missing="$missing python3-venv"
python3 -c "import tkinter" >/dev/null 2>&1 || missing="$missing python3-tk"      # the dashboard window
if [ -n "$missing" ]; then
  echo "Installing:$missing"
  SUDO=sudo; [ "$(id -u)" = 0 ] && SUDO=""
  $SUDO apt-get update
  $SUDO apt-get install -y --no-install-recommends $missing
fi

[ -x .venv/bin/python3 ] || python3 -m venv .venv
.venv/bin/python3 -m pip install --quiet -r pc/requirements-dashboard.txt

PATH="$PWD/.venv/bin:$PATH" sh tools/check_setup.sh
echo; echo "Setup finished. Next:  make test   or   make demo"
