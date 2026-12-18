// ============================================================
// ex_stage.sv — ALU, forwarding muxes, and JAL/JALR target
// resolution.
//
// fwd_a_sel / fwd_b_sel encodings (from hazard_unit.sv):
//   2'b00 = no forwarding (use ID/EX register value)
//   2'b01 = forward from EX/MEM stage
//   2'b10 = forward from MEM/WB stage
// ============================================================
module ex_stage import rv32i_pkg::*; (
    input  ctrl_t       ctrl,
    input  logic [31:0] pc,
    input  logic [31:0] rs1_data,
    input  logic [31:0] rs2_data,
    input  logic [31:0] imm,
    input  logic [1:0]  fwd_a_sel,
    input  logic [1:0]  fwd_b_sel,
    input  logic [31:0] fwd_exmem_data,
    input  logic [31:0] fwd_memwb_data,
    input  logic        pred_taken,
    input  logic [31:0] pred_target,
    output logic        br_taken, // "is this a branch AND the condition true?"
    output logic [31:0] br_target,
    output logic [31:0] alu_result,
    output logic [31:0] store_data,
    output logic [31:0] jump_target,
    output logic        jump_taken
);

  logic [31:0] rs1_fwd, rs2_fwd;
  logic [31:0] op_a, op_b;

  always_comb begin
    unique case (fwd_a_sel)
      2'b01:   rs1_fwd = fwd_exmem_data;
      2'b10:   rs1_fwd = fwd_memwb_data;
      default: rs1_fwd = rs1_data;
    endcase
    unique case (fwd_b_sel)
      2'b01:   rs2_fwd = fwd_exmem_data;
      2'b10:   rs2_fwd = fwd_memwb_data;
      default: rs2_fwd = rs2_data;
    endcase
  end

  assign store_data = rs2_fwd;

  logic br_cond;    // "is the condition true?"
  always_comb begin
    unique case (ctrl.branch_funct3)
      3'b000:  br_cond = (rs1_fwd == rs2_fwd);                    // beq
      3'b001:  br_cond = (rs1_fwd != rs2_fwd);                    // bne
      3'b100:  br_cond = ($signed(rs1_fwd) <  $signed(rs2_fwd));  // blt
      3'b101:  br_cond = ($signed(rs1_fwd) >= $signed(rs2_fwd));  // bge
      3'b110:  br_cond = (rs1_fwd <  rs2_fwd);                    // bltu
      3'b111:  br_cond = (rs1_fwd >= rs2_fwd);                    // bgeu
      default: br_cond = 1'b0;
    endcase
  end
  assign br_taken = ctrl.is_branch & br_cond;
  assign br_target = pc + imm;
  logic br_miss;   // 1 = our guess was wrong, so we must flush and fix the PC
  assign br_miss = ctrl.is_branch &
      ((br_taken != pred_taken) | (br_taken & (pred_target != br_target)));

  always_comb begin
    op_a = (ctrl.opa_sel == OP_A_PC)  ? pc  : rs1_fwd;
    op_b = (ctrl.opb_sel == OP_B_IMM) ? imm : rs2_fwd;
  end

  alu alu_inst (
      .op    (ctrl.alu_op),
      .a     (op_a),
      .b     (op_b),
      .result(alu_result)
  );

  // JAL target  = PC + imm
  // JALR target = (rs1 + imm) & ~1
  // Phase 2: Add branch comparator using rs1_fwd, rs2_fwd, ctrl.branch_funct3
  always_comb begin
    jump_taken = ctrl.is_jump | br_miss;
    if (br_miss) jump_target = br_taken ? br_target : (pc + 32'd4);
    else         jump_target = (ctrl.opa_sel == OP_A_RS1) ? ((rs1_fwd + imm) & ~32'd1)
                                                          : (pc + imm);
  end

endmodule : ex_stage
