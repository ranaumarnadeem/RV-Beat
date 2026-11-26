// dmem - data memory: byte-writable RAM, asynchronous read, synchronous write; initial contents from a hex file. GIVEN.
module dmem #(
  parameter int    DEPTH_WORDS = 2048,
  parameter        INIT_FILE   = ""
) (
  input  logic        clk,
  input  logic [31:0] addr,
  input  logic [31:0] wdata,
  input  logic [3:0]  wstrb,
  output logic [31:0] rdata
);
  logic [31:0] mem [0:DEPTH_WORDS-1];
  wire  [$clog2(DEPTH_WORDS)-1:0] idx = addr[$clog2(DEPTH_WORDS)+1:2];
  initial begin
    for (int i = 0; i < DEPTH_WORDS; i++) mem[i] = 32'b0;
    if (INIT_FILE != "") $readmemh(INIT_FILE, mem);
  end
  always_ff @(posedge clk) begin
    if (wstrb[0]) mem[idx][7:0]   <= wdata[7:0];
    if (wstrb[1]) mem[idx][15:8]  <= wdata[15:8];
    if (wstrb[2]) mem[idx][23:16] <= wdata[23:16];
    if (wstrb[3]) mem[idx][31:24] <= wdata[31:24];
  end
  assign rdata = mem[idx];
endmodule
