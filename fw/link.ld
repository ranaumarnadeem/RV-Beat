/* link.ld - memory map of the RV-Beat SoC (GIVEN).  Code lives in IMEM (0x0000_0000, 8 KB); constants, variables and the stack live in DMEM (0x1000_0000, 8 KB). */
OUTPUT_ARCH(riscv)
ENTRY(_start)
MEMORY {
  IMEM (rx)  : ORIGIN = 0x00000000, LENGTH = 8K
  DMEM (rw)  : ORIGIN = 0x10000000, LENGTH = 8K
}
SECTIONS {
  .text : { *(.text.start) *(.text .text.*) } > IMEM
  /* constants AND initialised variables: this section becomes dmem.hex, which the FPGA loads into the data memory */
  .data : { *(.rodata .rodata.*) *(.srodata .srodata.*) *(.data .data.*) *(.sdata .sdata.*) } > DMEM
  .bss (NOLOAD) : { *(.sbss .sbss.*) *(.bss .bss.*) *(COMMON) } > DMEM
  _stack_top = ORIGIN(DMEM) + LENGTH(DMEM);
  /DISCARD/ : { *(.comment) *(.riscv.attributes) *(.eh_frame*) *(.note*) }
}
