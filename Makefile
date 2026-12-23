# RV-Beat - shortcuts for the scripts in tools/, fw/, pc/ and fpga/.   Run "make" to list them.
PY := $(if $(wildcard .venv/bin/python3),.venv/bin/python3,python3)
M      ?= fir_bp
N      ?= 300
PORT   ?= fake
SOURCE ?= sweep

.PHONY: help setup test test-full unit fw soc demo fpga clean

help:
	@echo "make setup            install the tools (Ubuntu / WSL)"
	@echo "make test             module, firmware and PC tests"
	@echo "make test-full        the same, plus the full SoC and FPGA top simulations"
	@echo "make unit M=fir_bp    one testbench: fir_bp deriv_sq mov_int peak_det beat_pipe beat_periph"
	@echo "make fw               build the firmware"
	@echo "make soc N=300        simulate the whole SoC with N ECG samples (up to 3000)"
	@echo "make demo             live dashboard; PORT=fake, iss, COM5 or /dev/ttyUSB1; SOURCE=sweep, synthetic or real"
	@echo "make fpga             build the Nexys A7-100T bitstream (needs Vivado)"
	@echo "make clean            delete the firmware build files"

setup:
	sh setup.sh

test:
	sh tools/status.sh

test-full:
	sh tools/status.sh rtl tb full

unit:
	sh tools/run_unit.sh $(M)

fw:
	$(MAKE) -C fw

soc:
	sh tools/run_soc.sh $(N)

demo:
	$(PY) pc/dashboard.py --port $(PORT) --source $(SOURCE) --seconds 60

fpga: fw
	vivado -mode batch -source fpga/build.tcl

clean:
	$(MAKE) -C fw clean
