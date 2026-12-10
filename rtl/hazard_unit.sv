// ============================================================
// hazard_unit.sv — Phase 1: Forwarding & Load-Use Hazard Unit
// ============================================================
module hazard_unit import rv32i_pkg::*; (
    input  logic [4:0] id_rs1_addr,
    input  logic [4:0] id_rs2_addr,

    input  logic [4:0] idex_rs1_addr,
    input  logic [4:0] idex_rs2_addr,
    input  logic [4:0] idex_rd_addr,
    input  logic       idex_mem_read,

    input  logic [4:0] exmem_rd_addr,
    input  logic       exmem_reg_write,

    input  logic [4:0] memwb_rd_addr,
    input  logic       memwb_reg_write,

    output logic [1:0] fwd_a_sel,
    output logic [1:0] fwd_b_sel,
    output logic       stall_if,
    output logic       stall_id,
    output logic       bubble_ex
);

  // 1. Forwarding logic (EX/MEM takes priority over MEM/WB; x0 never forwarded)
  always_comb begin
    // Operand A (rs1)
    if (exmem_reg_write && (exmem_rd_addr != 5'd0) && (exmem_rd_addr == idex_rs1_addr)) begin
      fwd_a_sel = 2'b01;
    end else if (memwb_reg_write && (memwb_rd_addr != 5'd0) && (memwb_rd_addr == idex_rs1_addr)) begin
      fwd_a_sel = 2'b10;
    end else begin
      fwd_a_sel = 2'b00;
    end

    // Operand B (rs2)
    if (exmem_reg_write && (exmem_rd_addr != 5'd0) && (exmem_rd_addr == idex_rs2_addr)) begin
      fwd_b_sel = 2'b01;
    end else if (memwb_reg_write && (memwb_rd_addr != 5'd0) && (memwb_rd_addr == idex_rs2_addr)) begin
      fwd_b_sel = 2'b10;
    end else begin
      fwd_b_sel = 2'b00;
    end
  end

  // 2. Load-use stall detection (1-cycle stall + bubble in EX)
  logic load_use_hazard;

  always_comb begin
    load_use_hazard = idex_mem_read &&
                      (idex_rd_addr != 5'd0) &&
                      ((idex_rd_addr == id_rs1_addr) || (idex_rd_addr == id_rs2_addr));

    stall_if  = load_use_hazard;
    stall_id  = load_use_hazard;
    bubble_ex = load_use_hazard;
  end

endmodule : hazard_unit
