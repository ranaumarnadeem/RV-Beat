`include "rvd_defs.svh"
// control_unit - main decoder: turns opcode/funct3/funct7 into control signals.  GIVEN.
// Supported: RV32I (no fence/ecall/csr) + MUL.   wb_sel: 0 = ALU result, 1 = load data, 2 = PC+4
module control_unit (
  input  logic [6:0] opcode,
  input  logic [2:0] funct3,
  input  logic [6:0] funct7,
  output logic       reg_we,
  output logic [3:0] alu_op,
  output logic       alu_a_pc,
  output logic       alu_b_imm,
  output logic       mem_re,
  output logic       mem_we,
  output logic [1:0] wb_sel,
  output logic       is_branch,
  output logic       is_jal,
  output logic       is_jalr
);
  logic [3:0] op_r, op_i;
  always_comb begin                                           // R-type operation
    case (funct3)
      3'b000: op_r = (funct7 == 7'b0000001) ? `ALU_MUL : (funct7[5] ? `ALU_SUB : `ALU_ADD);
      3'b001: op_r = `ALU_SLL;
      3'b010: op_r = `ALU_SLT;
      3'b011: op_r = `ALU_SLTU;
      3'b100: op_r = `ALU_XOR;
      3'b101: op_r = funct7[5] ? `ALU_SRA : `ALU_SRL;
      3'b110: op_r = `ALU_OR;
      default: op_r = `ALU_AND;
    endcase
    case (funct3)                                             // I-type operation (addi never subtracts)
      3'b000: op_i = `ALU_ADD;
      3'b001: op_i = `ALU_SLL;
      3'b010: op_i = `ALU_SLT;
      3'b011: op_i = `ALU_SLTU;
      3'b100: op_i = `ALU_XOR;
      3'b101: op_i = funct7[5] ? `ALU_SRA : `ALU_SRL;
      3'b110: op_i = `ALU_OR;
      default: op_i = `ALU_AND;
    endcase
  end
  always_comb begin
    reg_we = 1'b0; alu_op = `ALU_ADD; alu_a_pc = 1'b0; alu_b_imm = 1'b0; mem_re = 1'b0; mem_we = 1'b0;
    wb_sel = 2'd0; is_branch = 1'b0; is_jal = 1'b0; is_jalr = 1'b0;
    case (opcode)
      7'b0110111: begin reg_we = 1; alu_op = `ALU_PASSB; alu_b_imm = 1; end                       // lui
      7'b0010111: begin reg_we = 1; alu_a_pc = 1; alu_b_imm = 1; end                              // auipc
      7'b1101111: begin reg_we = 1; wb_sel = 2'd2; is_jal = 1; end                                // jal
      7'b1100111: begin reg_we = 1; wb_sel = 2'd2; is_jalr = 1; alu_b_imm = 1; end                // jalr (target = rs1 + imm)
      7'b1100011: begin is_branch = 1; end                                                        // branches
      7'b0000011: begin reg_we = 1; alu_b_imm = 1; mem_re = 1; wb_sel = 2'd1; end                 // loads
      7'b0100011: begin alu_b_imm = 1; mem_we = 1; end                                            // stores
      7'b0010011: begin reg_we = 1; alu_b_imm = 1; alu_op = op_i; end                             // op-imm
      7'b0110011: begin reg_we = 1; alu_op = op_r; end                                            // op (register-register)
      default: ;                                                                                  // anything else acts as a NOP
    endcase
  end
endmodule
