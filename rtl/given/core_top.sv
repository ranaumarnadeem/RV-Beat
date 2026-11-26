// core_top - single-cycle RV32I processor (+ MUL).  GIVEN: this is the processor you built in the lab, ready to use.
//   instruction bus : imem_addr (= PC) -> imem_rdata   (combinational read)
//   data bus        : dbus_addr, dbus_wdata, dbus_wstrb (byte write strobes, 0 = no write), dbus_re (a load is happening) -> dbus_rdata (combinational read)
module core_top (
  input  logic        clk,
  input  logic        rst_n,
  output logic [31:0] imem_addr,
  input  logic [31:0] imem_rdata,
  output logic [31:0] dbus_addr,
  output logic [31:0] dbus_wdata,
  output logic [3:0]  dbus_wstrb,
  output logic        dbus_re,
  input  logic [31:0] dbus_rdata
);
  logic [31:0] pc, pc_next, pc_plus4, pc_target, instr, imm, rs1v, rs2v, alu_a, alu_b, alu_y, wb_data, load_data, store_data;
  logic [3:0]  alu_op, lsu_wstrb;
  logic [1:0]  wb_sel;
  logic        reg_we, alu_a_pc, alu_b_imm, mem_re, mem_we, is_branch, is_jal, is_jalr, br_taken;

  assign instr     = imem_rdata;
  assign imem_addr = pc;
  assign pc_plus4  = pc + 32'd4;
  assign pc_target = pc + imm;

  control_unit u_ctl (.opcode(instr[6:0]), .funct3(instr[14:12]), .funct7(instr[31:25]), .reg_we(reg_we), .alu_op(alu_op),
                      .alu_a_pc(alu_a_pc), .alu_b_imm(alu_b_imm), .mem_re(mem_re), .mem_we(mem_we), .wb_sel(wb_sel),
                      .is_branch(is_branch), .is_jal(is_jal), .is_jalr(is_jalr));
  imm_gen    u_imm (.instr(instr), .imm(imm));
  regfile    u_rf  (.clk(clk), .we(reg_we & rst_n), .rs1(instr[19:15]), .rs2(instr[24:20]), .rd(instr[11:7]), .wd(wb_data), .rd1(rs1v), .rd2(rs2v));
  assign alu_a = alu_a_pc  ? pc  : rs1v;
  assign alu_b = alu_b_imm ? imm : rs2v;
  alu        u_alu (.op(alu_op), .a(alu_a), .b(alu_b), .y(alu_y));
  branch_cmp u_br  (.a(rs1v), .b(rs2v), .funct3(instr[14:12]), .taken(br_taken));
  lsu        u_lsu (.funct3(instr[14:12]), .addr_lo(alu_y[1:0]), .mem_we(mem_we), .store_in(rs2v), .load_in(dbus_rdata),
                    .store_out(store_data), .wstrb(lsu_wstrb), .load_out(load_data));

  assign dbus_addr  = alu_y;
  assign dbus_wdata = store_data;
  assign dbus_wstrb = rst_n ? lsu_wstrb : 4'b0000;
  assign dbus_re    = mem_re & rst_n;

  always_comb begin
    case (wb_sel)
      2'd1:    wb_data = load_data;
      2'd2:    wb_data = pc_plus4;
      default: wb_data = alu_y;
    endcase
    if (is_jalr)                         pc_next = {alu_y[31:1], 1'b0};
    else if (is_jal | (is_branch & br_taken)) pc_next = pc_target;
    else                                 pc_next = pc_plus4;
  end
  always_ff @(posedge clk) begin
    if (!rst_n) pc <= 32'b0;
    else        pc <= pc_next;
  end
endmodule
