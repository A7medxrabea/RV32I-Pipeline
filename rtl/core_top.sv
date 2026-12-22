// ============================================================
// core_top.sv — 5-stage in-order RV32I pipeline top level
//   Phase 1: Forwarding & load-use stall
//   Phase 2: Branch predictor (BHT+BTB) & precise exceptions
//   Phase 3: TLB + D-Cache multi-cycle pipeline stall & faults
// ============================================================
module core_top import rv32i_pkg::*; (
    input logic clk,
    input logic rst_n
);

  // ================= IF =================
  logic [31:0] if_pc, if_instr;
  logic        stall_if, stall_id, bubble_ex;
  logic        mem_stall, mem_fault;
  logic        jump_taken_ex;
  logic [31:0] jump_target_ex;
  logic        pre_mem_trap;
  logic        mem_trap;      // "the instruction in MEM must trap"
  logic        redirect_ex;
  logic        redirect_en;   // "change the PC now"
  logic [31:0] redirect_pc;   // "...to this address"
  logic        if_pred_taken;
  logic [31:0] if_pred_target;
  logic        ifid_pred_taken_q,  idex_pred_taken_q;
  logic [31:0] ifid_pred_target_q, idex_pred_target_q;
  logic        br_taken_ex;
  logic [31:0] br_target_ex;

  if_stage if_stage_inst (
      .clk           (clk),
      .pred_taken    (if_pred_taken),
      .pred_target   (if_pred_target),
      .rst_n         (rst_n),
      .stall         (stall_if || mem_stall),
      .pc_sel_jump   (redirect_en),
      .pc_jump_target(redirect_pc),
      .pc_out        (if_pc),
      .instr_out     (if_instr)
  );

  // ============== IF/ID register ==============
  logic        ifid_valid_q;
  logic [31:0] ifid_pc_q, ifid_instr_q;

  always_ff @(posedge clk or negedge rst_n) begin
    if (!rst_n) begin
      ifid_valid_q       <= 1'b0;
      ifid_pc_q          <= 32'd0;
      ifid_instr_q       <= 32'h0000_0013;
      ifid_pred_taken_q  <= 1'b0;
      ifid_pred_target_q <= 32'd0;
    end else if (mem_trap) begin
      ifid_valid_q       <= 1'b0;
      ifid_pc_q          <= 32'd0;
      ifid_instr_q       <= 32'h0000_0013;
      ifid_pred_taken_q  <= 1'b0;
      ifid_pred_target_q <= 32'd0;
    end else if (!mem_stall) begin
      if (redirect_en) begin
        ifid_valid_q       <= 1'b0;
        ifid_pc_q          <= 32'd0;
        ifid_instr_q       <= 32'h0000_0013;
        ifid_pred_taken_q  <= 1'b0;
        ifid_pred_target_q <= 32'd0;
      end else if (!stall_id) begin
        ifid_valid_q       <= 1'b1;
        ifid_pc_q          <= if_pc;
        ifid_instr_q       <= if_instr;
        ifid_pred_taken_q  <= if_pred_taken;
        ifid_pred_target_q <= if_pred_target;
      end
    end
  end

  // ================= ID =================
  logic [4:0]  id_rs1_addr, id_rs2_addr, id_rd_addr;
  logic [31:0] id_rs1_data, id_rs2_data, id_imm;
  ctrl_t       id_ctrl;

  logic [4:0]  wb_rd_addr;
  logic [31:0] wb_rd_data;
  logic        wb_rd_we;

  id_stage id_stage_inst (
      .clk       (clk),
      .instr     (ifid_instr_q),
      .wb_rd_addr(wb_rd_addr),
      .wb_rd_data(wb_rd_data),
      .wb_rd_we  (wb_rd_we),
      .rs1_addr  (id_rs1_addr),
      .rs2_addr  (id_rs2_addr),
      .rd_addr   (id_rd_addr),
      .rs1_data  (id_rs1_data),
      .rs2_data  (id_rs2_data),
      .imm       (id_imm),
      .ctrl      (id_ctrl)
  );

  // ============== ID/EX register ==============
  logic        idex_valid_q;
  logic [31:0] idex_pc_q, idex_rs1_q, idex_rs2_q, idex_imm_q;
  logic [4:0]  idex_rs1_addr_q, idex_rs2_addr_q, idex_rd_addr_q;
  ctrl_t       idex_ctrl_q;

  always_ff @(posedge clk or negedge rst_n) begin
    if (!rst_n) begin
      idex_valid_q       <= 1'b0;
      idex_ctrl_q        <= '0;
      idex_pc_q          <= 32'd0;
      idex_rs1_q         <= 32'd0;
      idex_rs2_q         <= 32'd0;
      idex_imm_q         <= 32'd0;
      idex_rs1_addr_q    <= 5'd0;
      idex_rs2_addr_q    <= 5'd0;
      idex_rd_addr_q     <= 5'd0;
      idex_pred_taken_q  <= 1'b0;
      idex_pred_target_q <= 32'd0;
    end else if (mem_trap) begin
      idex_valid_q       <= 1'b0;
      idex_ctrl_q        <= '0;
      idex_pc_q          <= 32'd0;
      idex_rs1_q         <= 32'd0;
      idex_rs2_q         <= 32'd0;
      idex_imm_q         <= 32'd0;
      idex_rs1_addr_q    <= 5'd0;
      idex_rs2_addr_q    <= 5'd0;
      idex_rd_addr_q     <= 5'd0;
      idex_pred_taken_q  <= 1'b0;
      idex_pred_target_q <= 32'd0;
    end else if (!mem_stall) begin
      if (redirect_en || bubble_ex) begin
        idex_valid_q       <= 1'b0;
        idex_ctrl_q        <= '0;
        idex_pc_q          <= 32'd0;
        idex_rs1_q         <= 32'd0;
        idex_rs2_q         <= 32'd0;
        idex_imm_q         <= 32'd0;
        idex_rs1_addr_q    <= 5'd0;
        idex_rs2_addr_q    <= 5'd0;
        idex_rd_addr_q     <= 5'd0;
        idex_pred_taken_q  <= 1'b0;
        idex_pred_target_q <= 32'd0;
      end else begin
        idex_valid_q       <= ifid_valid_q;
        idex_ctrl_q        <= ifid_valid_q ? id_ctrl : '0;
        idex_pc_q          <= ifid_pc_q;
        idex_rs1_q         <= id_rs1_data;
        idex_rs2_q         <= id_rs2_data;
        idex_imm_q         <= id_imm;
        idex_rs1_addr_q    <= id_rs1_addr;
        idex_rs2_addr_q    <= id_rs2_addr;
        idex_rd_addr_q     <= id_rd_addr;
        idex_pred_taken_q  <= ifid_pred_taken_q;
        idex_pred_target_q <= ifid_pred_target_q;
      end
    end
  end

  // ================= EX =================
  logic [31:0] ex_alu_result, ex_store_data;
  logic [1:0]  fwd_a_sel, fwd_b_sel;
  logic [31:0] exmem_alu_result_q, exmem_pc4_q, exmem_fwd_data, memwb_wb_data_q;
  ctrl_t       exmem_ctrl_q;

  assign exmem_fwd_data = (exmem_ctrl_q.wb_sel == WB_PC4) ? exmem_pc4_q : exmem_alu_result_q;

  ex_stage ex_stage_inst (
      .ctrl          (idex_ctrl_q),
      .pc            (idex_pc_q),
      .rs1_data      (idex_rs1_q),
      .rs2_data      (idex_rs2_q),
      .imm           (idex_imm_q),
      .fwd_a_sel     (fwd_a_sel),
      .fwd_b_sel     (fwd_b_sel),
      .fwd_exmem_data(exmem_fwd_data),
      .fwd_memwb_data(memwb_wb_data_q),
      .alu_result    (ex_alu_result),
      .store_data    (ex_store_data),
      .jump_target   (jump_target_ex),
      .jump_taken    (jump_taken_ex),
      .pred_taken    (idex_pred_taken_q),
      .pred_target   (idex_pred_target_q),
      .br_taken      (br_taken_ex),
      .br_target     (br_target_ex)
  );

  branch_predictor bp_inst (
      .clk          (clk),
      .rst_n        (rst_n),
      .fetch_pc     (if_pc),
      .pred_taken   (if_pred_taken),
      .pred_target  (if_pred_target),
      .update_en    (idex_valid_q && idex_ctrl_q.is_branch && !mem_trap && !mem_stall),
      .update_pc    (idex_pc_q),
      .update_taken (br_taken_ex),
      .update_target(br_target_ex)
  );

  // ============== EX/MEM register ==============
  logic        exmem_valid_q;
  logic [31:0] exmem_store_data_q;
  logic [4:0]  exmem_rd_addr_q;

  always_ff @(posedge clk or negedge rst_n) begin
    if (!rst_n || mem_trap) begin
      exmem_valid_q      <= 1'b0;
      exmem_ctrl_q       <= '0;
      exmem_alu_result_q <= 32'd0;
      exmem_store_data_q <= 32'd0;
      exmem_pc4_q        <= 32'd0;
      exmem_rd_addr_q    <= 5'd0;
    end else if (!mem_stall) begin
      exmem_valid_q      <= idex_valid_q;
      exmem_ctrl_q       <= idex_ctrl_q;
      exmem_alu_result_q <= ex_alu_result;
      exmem_store_data_q <= ex_store_data;
      exmem_pc4_q        <= idex_pc_q + 32'd4;
      exmem_rd_addr_q    <= idex_rd_addr_q;
    end
  end

  localparam logic [31:0] TRAP_VECTOR = 32'h0000_0100;

  logic mem_misaligned;
  always_comb begin
    mem_misaligned = 1'b0;
    if (exmem_ctrl_q.mem_read || exmem_ctrl_q.mem_write) begin
      unique case (exmem_ctrl_q.mem_size)
        2'b01:   mem_misaligned = exmem_alu_result_q[0];
        2'b10:   mem_misaligned = |exmem_alu_result_q[1:0];
        default: mem_misaligned = 1'b0;
      endcase
    end
  end

  // Pre-MEM trap suppresses TLB/cache access; mem_fault adds TLB page/perm faults
  assign pre_mem_trap = exmem_valid_q &&
                        (exmem_ctrl_q.is_ecall || exmem_ctrl_q.illegal || mem_misaligned);
  assign mem_trap     = pre_mem_trap || mem_fault;
  assign redirect_ex  = idex_valid_q && jump_taken_ex && !mem_stall && !mem_trap;
  assign redirect_en  = mem_trap || redirect_ex;
  assign redirect_pc  = mem_trap ? TRAP_VECTOR : jump_target_ex;

  // ================= MEM =================
  logic [31:0] mem_rdata;

`ifdef CACHE_2WAY
  localparam int DCACHE_ASSOC = 2;
`else
  localparam int DCACHE_ASSOC = 1;
`endif

  mem_stage #(
      .CACHE_ASSOC(DCACHE_ASSOC),
      .MEM_LATENCY(2),
      .PTW_LATENCY(4)
  ) mem_stage_inst (
      .clk       (clk),
      .rst_n     (rst_n),
      .valid     (exmem_valid_q),
      .ctrl      (exmem_ctrl_q),
      .kill      (pre_mem_trap),
      .alu_result(exmem_alu_result_q),
      .store_data(exmem_store_data_q),
      .mem_rdata (mem_rdata),
      .mem_stall (mem_stall),
      .mem_fault (mem_fault)
  );

  // ============== MEM/WB register ==============
  logic        memwb_valid_q;
  ctrl_t       memwb_ctrl_q;
  logic [31:0] memwb_alu_result_q, memwb_mem_rdata_q, memwb_pc4_q;
  logic [31:0] memwb_store_addr_q, memwb_store_data_q;
  logic [4:0]  memwb_rd_addr_q;

  always_ff @(posedge clk or negedge rst_n) begin
    if (!rst_n || mem_trap) begin
      memwb_valid_q       <= 1'b0;
      memwb_ctrl_q        <= '0;
      memwb_alu_result_q  <= 32'd0;
      memwb_mem_rdata_q   <= 32'd0;
      memwb_pc4_q         <= 32'd0;
      memwb_rd_addr_q     <= 5'd0;
      memwb_store_addr_q  <= 32'd0;
      memwb_store_data_q  <= 32'd0;
    end else if (!mem_stall) begin
      memwb_valid_q       <= exmem_valid_q;
      memwb_ctrl_q        <= exmem_ctrl_q;
      memwb_alu_result_q  <= exmem_alu_result_q;
      memwb_mem_rdata_q   <= mem_rdata;
      memwb_pc4_q         <= exmem_pc4_q;
      memwb_rd_addr_q     <= exmem_rd_addr_q;
      memwb_store_addr_q  <= exmem_alu_result_q;
      memwb_store_data_q  <= exmem_store_data_q;
    end
  end

  // ================= WB =================
  wb_stage wb_stage_inst (
      .ctrl      (memwb_ctrl_q),
      .alu_result(memwb_alu_result_q),
      .mem_rdata (memwb_mem_rdata_q),
      .pc_plus4  (memwb_pc4_q),
      .wb_data   (memwb_wb_data_q)
  );

  assign wb_rd_addr = memwb_rd_addr_q;
  assign wb_rd_data = memwb_wb_data_q;
  assign wb_rd_we   = memwb_valid_q && memwb_ctrl_q.reg_write && !mem_stall;

  // ================= Hazard Unit =================
  hazard_unit hazard_unit_inst (
      .id_rs1_addr    (id_rs1_addr),
      .id_rs2_addr    (id_rs2_addr),
      .idex_rs1_addr  (idex_rs1_addr_q),
      .idex_rs2_addr  (idex_rs2_addr_q),
      .idex_rd_addr   (idex_rd_addr_q),
      .idex_mem_read  (idex_valid_q && idex_ctrl_q.mem_read),
      .exmem_rd_addr  (exmem_rd_addr_q),
      .exmem_reg_write(exmem_valid_q && exmem_ctrl_q.reg_write && !mem_trap),
      .memwb_rd_addr  (memwb_rd_addr_q),
      .memwb_reg_write(memwb_valid_q && memwb_ctrl_q.reg_write),
      .fwd_a_sel      (fwd_a_sel),
      .fwd_b_sel      (fwd_b_sel),
      .stall_if       (stall_if),
      .stall_id       (stall_id),
      .bubble_ex      (bubble_ex)
  );
  
 // ================= Bonus: Pipeline Invariant Assertions =================
`ifndef SYNTHESIS
  logic        assert_prev_retire_valid_q;
  logic [31:0] assert_prev_retire_pc_q;
  logic        assert_seen_ctrl_or_trap_q;
  logic        assert_prev_mem_trap_q;
  logic        assert_prev_redirect_ex_q;
  logic        assert_prev_bubble_ex_q;
  logic        assert_prev_mem_stall_q;
  logic [31:0] assert_prev_if_pc_q;
  logic        assert_prev_exmem_valid_q;
  logic        assert_prev_memwb_valid_q;
  logic [31:0] assert_retire_pc;

  assign assert_retire_pc = memwb_pc4_q - 32'd4;

  always_ff @(posedge clk or negedge rst_n) begin
    if (!rst_n) begin
      assert_prev_retire_valid_q <= 1'b0;
      assert_prev_retire_pc_q    <= 32'd0;
      assert_seen_ctrl_or_trap_q <= 1'b1;
      assert_prev_mem_trap_q     <= 1'b0;
      assert_prev_redirect_ex_q  <= 1'b0;
      assert_prev_bubble_ex_q    <= 1'b0;
      assert_prev_mem_stall_q    <= 1'b0;
      assert_prev_if_pc_q        <= 32'd0;
      assert_prev_exmem_valid_q  <= 1'b0;
      assert_prev_memwb_valid_q  <= 1'b0;
    end else begin
      // 1. No double-retirement & no writeback during MEM stall
      if (mem_stall) begin
        a_no_retire_on_mem_stall: assert (!wb_rd_we)
          else $error("ASSERTION FAILED [a_no_retire_on_mem_stall]: wb_rd_we high during mem_stall");
      end

      if (memwb_valid_q && !mem_stall) begin
        if (assert_prev_retire_valid_q && !assert_seen_ctrl_or_trap_q) begin
          a_no_double_retire: assert (assert_retire_pc != assert_prev_retire_pc_q)
            else $error("ASSERTION FAILED [a_no_double_retire]: PC 0x%08h retired twice consecutively",
                        assert_retire_pc);
        end
        assert_prev_retire_valid_q <= 1'b1;
        assert_prev_retire_pc_q    <= assert_retire_pc;
        assert_seen_ctrl_or_trap_q <= memwb_ctrl_q.is_branch || memwb_ctrl_q.is_jump || mem_trap;
      end else if (mem_trap) begin
        assert_seen_ctrl_or_trap_q <= 1'b1;
      end

      // 2. No forwarding from invalid/squashed slots or x0
      if (fwd_a_sel == 2'b01) begin
        a_no_fwd_a_invalid_exmem: assert (exmem_valid_q && exmem_ctrl_q.reg_write &&
                                          !mem_trap && (exmem_rd_addr_q != 5'd0))
          else $error("ASSERTION FAILED [a_no_fwd_a_invalid_exmem]: invalid/squashed/x0 EX/MEM fwd on rs1");
      end
      if (fwd_b_sel == 2'b01) begin
        a_no_fwd_b_invalid_exmem: assert (exmem_valid_q && exmem_ctrl_q.reg_write &&
                                          !mem_trap && (exmem_rd_addr_q != 5'd0))
          else $error("ASSERTION FAILED [a_no_fwd_b_invalid_exmem]: invalid/squashed/x0 EX/MEM fwd on rs2");
      end
      if (fwd_a_sel == 2'b10) begin
        a_no_fwd_a_invalid_memwb: assert (memwb_valid_q && memwb_ctrl_q.reg_write &&
                                          (memwb_rd_addr_q != 5'd0))
          else $error("ASSERTION FAILED [a_no_fwd_a_invalid_memwb]: invalid/x0 MEM/WB fwd on rs1");
      end
      if (fwd_b_sel == 2'b10) begin
        a_no_fwd_b_invalid_memwb: assert (memwb_valid_q && memwb_ctrl_q.reg_write &&
                                          (memwb_rd_addr_q != 5'd0))
          else $error("ASSERTION FAILED [a_no_fwd_b_invalid_memwb]: invalid/x0 MEM/WB fwd on rs2");
      end

      // 3. Bounded exception redirect (same-cycle request + 1-cycle PC/flush guarantee)
      if (mem_trap) begin
        a_trap_requests_redirect: assert (redirect_en && (redirect_pc == TRAP_VECTOR))
          else $error("ASSERTION FAILED [a_trap_requests_redirect]: mem_trap without redirect to TRAP_VECTOR");
      end
      if (assert_prev_mem_trap_q) begin
        a_bounded_exc_redirect: assert ((if_pc == TRAP_VECTOR) &&
                                        !ifid_valid_q && !idex_valid_q &&
                                        !exmem_valid_q && !memwb_valid_q)
          else $error("ASSERTION FAILED [a_bounded_exc_redirect]: PC=0x%08h valid={%b,%b,%b,%b} after trap",
                      if_pc, ifid_valid_q, idex_valid_q, exmem_valid_q, memwb_valid_q);
      end

      // 4. Branch/jump redirect flushes IF/ID and ID/EX in 1 cycle
      if (assert_prev_redirect_ex_q && !assert_prev_mem_trap_q) begin
        a_redirect_flushes_front: assert (!ifid_valid_q && !idex_valid_q)
          else $error("ASSERTION FAILED [a_redirect_flushes_front]: IF/ID=%b ID/EX=%b not flushed on redirect",
                      ifid_valid_q, idex_valid_q);
      end

      // 5. Load-use hazard inserts a bubble into ID/EX
      if (assert_prev_bubble_ex_q) begin
        a_load_use_bubble: assert (!idex_valid_q)
          else $error("ASSERTION FAILED [a_load_use_bubble]: ID/EX valid after load-use bubble");
      end

      // 6. MEM stall freezes IF PC, EX/MEM valid, and MEM/WB valid
      if (assert_prev_mem_stall_q && !assert_prev_mem_trap_q) begin
        a_mem_stall_freezes_pipe: assert ((if_pc == assert_prev_if_pc_q) &&
                                          (exmem_valid_q == assert_prev_exmem_valid_q) &&
                                          (memwb_valid_q == assert_prev_memwb_valid_q))
          else $error("ASSERTION FAILED [a_mem_stall_freezes_pipe]: pipeline state changed during mem_stall");
      end

      // Update assertion history registers
      assert_prev_mem_trap_q    <= mem_trap;
      assert_prev_redirect_ex_q <= redirect_ex;
      assert_prev_bubble_ex_q   <= bubble_ex && !mem_stall && !mem_trap && !redirect_en;
      assert_prev_mem_stall_q   <= mem_stall;
      assert_prev_if_pc_q       <= if_pc;
      assert_prev_exmem_valid_q <= exmem_valid_q;
      assert_prev_memwb_valid_q <= memwb_valid_q;
    end
  end
`endif

endmodule : core_top

