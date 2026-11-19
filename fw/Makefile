# Build the firmware.   make        -> imem.hex (code) and dmem.hex (constants + data), then checks that only supported instructions are used
#                       make host_test -> test sw_pipeline.c on the PC (no board needed)
#                       make dump   -> show the machine code        make clean
PREFIX  ?= riscv64-unknown-elf-
HOSTCC  ?= gcc
CC       = $(PREFIX)gcc
OBJCOPY  = $(PREFIX)objcopy
OBJDUMP  = $(PREFIX)objdump
CFLAGS   = -march=rv32i_zmmul -mabi=ilp32 -O2 -ffreestanding -nostdlib -nostartfiles -fno-builtin -fno-pic -mno-relax -msmall-data-limit=0 \
           -fno-asynchronous-unwind-tables -fno-stack-protector -Wall -Wextra
SRCS     = start.S main.c sw_pipeline.c
all: imem.hex dmem.hex
firmware.elf: $(SRCS) sw_pipeline.h beat_regs.h fir_taps.h link.ld
	$(CC) $(CFLAGS) -T link.ld $(SRCS) -o $@
imem.hex: firmware.elf
	$(OBJCOPY) -O binary -j .text $< imem.bin
	python3 ../tools/bin2hex.py imem.bin $@
	python3 ../tools/check_isa.py $@
dmem.hex: firmware.elf
	$(OBJCOPY) -O binary -j .data $< dmem.bin
	python3 ../tools/bin2hex.py dmem.bin $@
	@$(PREFIX)size firmware.elf
host_test: host_test.c sw_pipeline.c sw_pipeline.h fir_taps.h
	$(HOSTCC) -O2 -Wall -o host_test host_test.c sw_pipeline.c
	./host_test ../tb/vectors
dump: firmware.elf
	$(OBJDUMP) -d $<
clean:
	rm -f *.elf *.bin *.hex host_test
