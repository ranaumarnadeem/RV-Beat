`include "rvd_defs.svh"
// alu - arithmetic/logic unit of the RV32I core (+ the MUL instruction).  GIVEN.
module alu (
  input  logic [3:0]  op,
  input  logic [31:0] a,
  input  logic [31:0] b,
  output logic [31:0] y
);
  always_comb begin
    case (op)
      `ALU_ADD:   y = a + b;
      `ALU_SUB:   y = a - b;
      `ALU_AND:   y = a & b;
      `ALU_OR:    y = a | b;
      `ALU_XOR:   y = a ^ b;
      `ALU_SLL:   y = a << b[4:0];
      `ALU_SRL:   y = a >> b[4:0];
      `ALU_SRA:   y = $signed(a) >>> b[4:0];
      `ALU_SLT:   y = {31'b0, ($signed(a) < $signed(b))};
      `ALU_SLTU:  y = {31'b0, (a < b)};
      `ALU_MUL:   y = a * b;                 // low 32 bits of the product (same for signed and unsigned)
      `ALU_PASSB: y = b;                     // used by LUI
      default:    y = 32'b0;
    endcase
  end
endmodule
