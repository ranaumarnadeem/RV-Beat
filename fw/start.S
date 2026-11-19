/* start.S - the first code that runs after reset (GIVEN): set the stack pointer, call main(), and stop if main ever returns. */
    .section .text.start, "ax"
    .globl _start
_start:
    la   sp, _stack_top          /* the stack grows downwards from the end of the data memory */
    jal  ra, main
1:  j    1b
