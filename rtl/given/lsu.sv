// lsu - load/store unit: positions store bytes on the right lanes (byte strobes) and picks/extends loaded bytes. GIVEN.
// No misaligned accesses (the compiler never makes them).
module lsu (
  input  logic [2:0]  funct3,
  input  logic [1:0]  addr_lo,       // address bits [1:0]
  input  logic        mem_we,
  input  logic [31:0] store_in,      // value to store (rs2)
  input  logic [31:0] load_in,       // 32-bit word coming from the bus
  output logic [31:0] store_out,     // data for the bus, copied to all lanes
  output logic [3:0]  wstrb,         // which bytes to write
  output logic [31:0] load_out       // loaded value after byte/half selection and sign/zero extension
);
  logic [7:0]  byte_sel;
  logic [15:0] half_sel;
  always_comb begin
    case (funct3[1:0])
      2'b00:   begin store_out = {4{store_in[7:0]}};  wstrb = mem_we ? (4'b0001 << addr_lo) : 4'b0000; end         // sb
      2'b01:   begin store_out = {2{store_in[15:0]}}; wstrb = mem_we ? (addr_lo[1] ? 4'b1100 : 4'b0011) : 4'b0000; end // sh
      default: begin store_out = store_in;            wstrb = mem_we ? 4'b1111 : 4'b0000; end                      // sw
    endcase
    byte_sel = load_in[8*addr_lo +: 8];
    half_sel = addr_lo[1] ? load_in[31:16] : load_in[15:0];
    case (funct3)
      3'b000:  load_out = {{24{byte_sel[7]}}, byte_sel};     // lb
      3'b001:  load_out = {{16{half_sel[15]}}, half_sel};    // lh
      3'b100:  load_out = {24'b0, byte_sel};                 // lbu
      3'b101:  load_out = {16'b0, half_sel};                 // lhu
      default: load_out = load_in;                           // lw
    endcase
  end
endmodule
