// imem - instruction memory: asynchronous-read ROM filled from a hex file (one 32-bit word per line). GIVEN.
module imem #(
  parameter int    DEPTH_WORDS = 2048,
  parameter        INIT_FILE   = ""
) (
  input  logic [31:0] addr,
  output logic [31:0] rdata
);
  logic [31:0] mem [0:DEPTH_WORDS-1];
  initial begin
    for (int i = 0; i < DEPTH_WORDS; i++) mem[i] = 32'h00000013;      // nop
    if (INIT_FILE != "") $readmemh(INIT_FILE, mem);
  end
  assign rdata = mem[addr[$clog2(DEPTH_WORDS)+1:2]];
endmodule
