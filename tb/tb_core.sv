// ============================================================
// tb_core.sv — Verilator 5+ self-checking testbench harness.
// ============================================================
`timescale 1ns/1ps

module tb_core;

  logic clk   = 1'b0;
  logic rst_n = 1'b0;

  core_top dut (
      .clk  (clk),
      .rst_n(rst_n)
  );

  always #5 clk <= ~clk;

  integer trace_fd;
  string  program_hex;
  int     max_cycles;
  int     cycle_count = 0;

  // Statistics counters
  int unsigned n_retired    = 0;
  int unsigned n_branches   = 0;
  int unsigned n_miss       = 0;
  int unsigned n_mem_stalls = 0;

  initial begin
    if (!$value$plusargs("PROGRAM=%s", program_hex))
      program_hex = "tb/programs/sample_hazards.hex";
    if (!$value$plusargs("MAX_CYCLES=%d", max_cycles))
      max_cycles = 1000;

    $dumpfile("dump.vcd");
    $dumpvars(0, tb_core);

    $readmemh(program_hex, dut.if_stage_inst.imem_inst.mem);

    trace_fd = $fopen("retire_log.txt", "w");
    if (trace_fd == 0) begin
      $fatal(1, "ERROR: could not open retire_log.txt for writing");
    end

    rst_n = 1'b0;
    repeat (2) @(posedge clk);
    rst_n = 1'b1;

    while (cycle_count < max_cycles) begin
      @(posedge clk);
      cycle_count++;
    end

    $fclose(trace_fd);
    $display("tb_core: reached MAX_CYCLES (%0d) on %s", max_cycles, program_hex);
    $finish;
  end

  logic [31:0] retire_pc;
  assign retire_pc = dut.memwb_pc4_q - 32'd4;

  always_ff @(posedge clk or negedge rst_n) begin
    if (!rst_n) begin
      // Held in reset: no trace logging
    end else if (dut.memwb_valid_q && !dut.mem_stall) begin
      if (dut.memwb_ctrl_q.is_ebreak) begin
        int unsigned c_hits, c_misses, t_hits, t_misses;
        real c_rate, t_rate, cpi_val;
        c_hits   = dut.mem_stage_inst.dcache_inst.hit_count;
        c_misses = dut.mem_stage_inst.dcache_inst.miss_count;
        t_hits   = dut.mem_stage_inst.tlb_hit_count;
        t_misses = dut.mem_stage_inst.tlb_miss_count;
        c_rate   = ((c_hits + c_misses) > 0) ? (100.0 * real'(c_hits) / real'(c_hits + c_misses)) : 0.0;
        t_rate   = ((t_hits + t_misses) > 0) ? (100.0 * real'(t_hits) / real'(t_hits + t_misses)) : 0.0;
        cpi_val  = (n_retired > 0) ? (real'(cycle_count) / real'(n_retired)) : 0.0;

        $fclose(trace_fd);
        $display("tb_core: EBREAK retired at PC=0x%08h after %0d cycles (%s)",
                 retire_pc, cycle_count, program_hex);
        $display("STATS cycles=%0d retired=%0d branches=%0d mispredicts=%0d CPI=%f",
                 cycle_count, n_retired, n_branches, n_miss, cpi_val);
        $display("PHASE3 dcache_hits=%0d dcache_misses=%0d (%.1f%%) tlb_hits=%0d tlb_misses=%0d (%.1f%%) mem_stalls=%0d",
                 c_hits, c_misses, c_rate, t_hits, t_misses, t_rate, n_mem_stalls);
        $display("COVERAGE hazards={fwd_a_exmem:%0d fwd_a_memwb:%0d fwd_b_exmem:%0d fwd_b_memwb:%0d prio_a:%0d prio_b:%0d load_use:%0d}",
                 cov_fwd_a_exmem, cov_fwd_a_memwb, cov_fwd_b_exmem, cov_fwd_b_memwb,
                 cov_fwd_prio_a, cov_fwd_prio_b, cov_load_use);
        $display("COVERAGE branches={taken:%0d not_taken:%0d correct:%0d miss:%0d jump:%0d}",
                 cov_br_taken, cov_br_not_taken, cov_br_correct, cov_br_miss, cov_jump_taken);
        $display("COVERAGE exceptions={ecall:%0d illegal:%0d mis_ld:%0d mis_st:%0d tlb_pf:%0d tlb_perm:%0d trap:%0d}",
                 cov_exc_ecall, cov_exc_illegal, cov_exc_mis_ld, cov_exc_mis_st,
                 cov_exc_tlb_pf, cov_exc_tlb_perm, cov_trap_redirect);
        $display("COVERAGE mem_hier={dc_hit:%0d dc_miss:%0d dc_wb:%0d dc_refill:%0d tlb_hit:%0d tlb_miss:%0d tlb_refill:%0d stall:%0d}",
                 cov_dc_hit, cov_dc_miss, cov_dc_wb, cov_dc_refill,
                 cov_tlb_hit, cov_tlb_miss, cov_tlb_refill, cov_mem_stall);
        $finish;
      end else if (dut.memwb_ctrl_q.reg_write && (dut.memwb_rd_addr_q != 5'd0)) begin
        $fdisplay(trace_fd, "%08h R %0d %08h",
                  retire_pc, dut.memwb_rd_addr_q, dut.memwb_wb_data_q);
      end else if (dut.memwb_ctrl_q.mem_write) begin
        $fdisplay(trace_fd, "%08h M %08h %08h %0d",
                  retire_pc, dut.memwb_store_addr_q, dut.memwb_store_data_q,
                  dut.memwb_ctrl_q.mem_size);
      end
    end
  end

  // Count retired instructions, branches, mispredictions, and memory stall cycles
  always_ff @(posedge clk or negedge rst_n) begin
    if (rst_n) begin
      if (dut.mem_stall) n_mem_stalls <= n_mem_stalls + 1;
      if (dut.memwb_valid_q && !dut.mem_stall) n_retired <= n_retired + 1;
      if (dut.idex_valid_q && dut.idex_ctrl_q.is_branch && !dut.mem_trap && !dut.mem_stall) begin
        n_branches <= n_branches + 1;
        if (dut.jump_taken_ex) n_miss <= n_miss + 1;
      end
    end
  end
// ================= Bonus: Functional Coverage =================
  // Functional cover() statements (--coverage-user) + summary counters
  int unsigned cov_fwd_a_exmem   = 0;
  int unsigned cov_fwd_a_memwb   = 0;
  int unsigned cov_fwd_b_exmem   = 0;
  int unsigned cov_fwd_b_memwb   = 0;
  int unsigned cov_fwd_prio_a    = 0;
  int unsigned cov_fwd_prio_b    = 0;
  
  int unsigned cov_load_use      = 0;
  int unsigned cov_br_taken      = 0;
  int unsigned cov_br_not_taken  = 0;
  int unsigned cov_br_correct    = 0;
  int unsigned cov_br_miss       = 0;
  int unsigned cov_jump_taken    = 0;
  int unsigned cov_exc_ecall     = 0;
  int unsigned cov_exc_illegal   = 0;

  int unsigned cov_exc_mis_ld    = 0;
  int unsigned cov_exc_mis_st    = 0;
  int unsigned cov_exc_tlb_pf    = 0;
  int unsigned cov_exc_tlb_perm  = 0;
  int unsigned cov_trap_redirect = 0;
  int unsigned cov_dc_hit        = 0;
  int unsigned cov_dc_miss       = 0;
  int unsigned cov_dc_wb         = 0;
  int unsigned cov_dc_refill     = 0;
  int unsigned cov_tlb_hit       = 0;
  int unsigned cov_tlb_miss      = 0;
  int unsigned cov_tlb_refill    = 0;

  int unsigned cov_mem_stall     = 0;

  // Derived coverage conditions
  logic ev_fwd_a_exmem, ev_fwd_a_memwb, ev_fwd_b_exmem, ev_fwd_b_memwb;
  logic ev_fwd_prio_a, ev_fwd_prio_b, ev_load_use;
  logic ev_br_resolved, ev_br_taken, ev_br_not_taken, ev_br_correct, ev_br_miss, ev_jump_taken;
  logic ev_exc_ecall, ev_exc_illegal, ev_exc_mis_ld, ev_exc_mis_st;
  logic ev_exc_tlb_pf, ev_exc_tlb_perm, ev_trap_redirect;
  logic ev_dc_hit, ev_dc_miss, ev_dc_wb, ev_dc_refill;
  logic ev_tlb_hit, ev_tlb_miss, ev_tlb_refill, ev_mem_stall;

  always_comb begin
    // Hazards
    ev_fwd_a_exmem = (dut.fwd_a_sel == 2'b01);
    ev_fwd_a_memwb = (dut.fwd_a_sel == 2'b10);
    ev_fwd_b_exmem = (dut.fwd_b_sel == 2'b01);
    ev_fwd_b_memwb = (dut.fwd_b_sel == 2'b10);
    ev_fwd_prio_a  = (dut.exmem_valid_q && dut.exmem_ctrl_q.reg_write && !dut.mem_trap &&
                      (dut.exmem_rd_addr_q != 5'd0) && (dut.exmem_rd_addr_q == dut.idex_rs1_addr_q)) &&
                     (dut.memwb_valid_q && dut.memwb_ctrl_q.reg_write &&
                      (dut.memwb_rd_addr_q != 5'd0) && (dut.memwb_rd_addr_q == dut.idex_rs1_addr_q));
    ev_fwd_prio_b  = (dut.exmem_valid_q && dut.exmem_ctrl_q.reg_write && !dut.mem_trap &&
                      (dut.exmem_rd_addr_q != 5'd0) && (dut.exmem_rd_addr_q == dut.idex_rs2_addr_q)) &&
                     (dut.memwb_valid_q && dut.memwb_ctrl_q.reg_write &&
                      (dut.memwb_rd_addr_q != 5'd0) && (dut.memwb_rd_addr_q == dut.idex_rs2_addr_q));
    ev_load_use    = dut.bubble_ex && !dut.mem_stall && !dut.mem_trap;

    // Branches & Jumps
    ev_br_resolved  = dut.idex_valid_q && dut.idex_ctrl_q.is_branch && !dut.mem_trap && !dut.mem_stall;
    ev_br_taken     = ev_br_resolved && dut.br_taken_ex;
    ev_br_not_taken = ev_br_resolved && !dut.br_taken_ex;
    ev_br_correct   = ev_br_resolved && !dut.jump_taken_ex;
    ev_br_miss      = ev_br_resolved && dut.jump_taken_ex;
    ev_jump_taken   = dut.idex_valid_q && dut.idex_ctrl_q.is_jump && !dut.mem_trap && !dut.mem_stall;

    // Exceptions / Traps
    ev_exc_ecall     = dut.exmem_valid_q && dut.exmem_ctrl_q.is_ecall;
    ev_exc_illegal   = dut.exmem_valid_q && dut.exmem_ctrl_q.illegal;
    ev_exc_mis_ld    = dut.exmem_valid_q && dut.exmem_ctrl_q.mem_read && dut.mem_misaligned;
    ev_exc_mis_st    = dut.exmem_valid_q && dut.exmem_ctrl_q.mem_write && dut.mem_misaligned;
    ev_exc_tlb_pf    = dut.mem_stage_inst.ptw_fault;
    ev_exc_tlb_perm  = dut.mem_stage_inst.perm_fault;
    ev_trap_redirect = dut.mem_trap;

    // Cache & TLB events
    ev_dc_hit     = dut.mem_stage_inst.cache_req_valid && dut.mem_stage_inst.dcache_inst.hit &&
                    !dut.mem_stage_inst.dcache_inst.refill_just_done_q && !dut.mem_stall;
    ev_dc_miss    = dut.mem_stage_inst.cache_req_valid && !dut.mem_stage_inst.dcache_inst.hit &&
                    (dut.mem_stage_inst.dcache_inst.state_q == 2'd0);
    ev_dc_wb      = (dut.mem_stage_inst.dcache_inst.state_q == 2'd1);
    ev_dc_refill  = (dut.mem_stage_inst.dcache_inst.state_q == 2'd2);
    ev_tlb_hit    = dut.mem_stage_inst.req_active && dut.mem_stage_inst.tlb_hit &&
                    !dut.mem_stage_inst.ptw_just_done_q && !dut.mem_stall;
    ev_tlb_miss   = dut.mem_stage_inst.req_active && !dut.mem_stage_inst.tlb_hit &&
                    (dut.mem_stage_inst.ptw_state_q == 1'b0);
    ev_tlb_refill = dut.mem_stage_inst.tlb_refill_en;
    ev_mem_stall  = dut.mem_stall;
  end

  always_ff @(posedge clk or negedge rst_n) begin
    if (rst_n) begin
      // Hazards
      if (ev_fwd_a_exmem)   cov_fwd_a_exmem   <= cov_fwd_a_exmem + 1;
      if (ev_fwd_a_memwb)   cov_fwd_a_memwb   <= cov_fwd_a_memwb + 1;
      if (ev_fwd_b_exmem)   cov_fwd_b_exmem   <= cov_fwd_b_exmem + 1;
      if (ev_fwd_b_memwb)   cov_fwd_b_memwb   <= cov_fwd_b_memwb + 1;
      if (ev_fwd_prio_a)    cov_fwd_prio_a    <= cov_fwd_prio_a + 1;
      if (ev_fwd_prio_b)    cov_fwd_prio_b    <= cov_fwd_prio_b + 1;
      if (ev_load_use)      cov_load_use      <= cov_load_use + 1;
      c_fwd_a_exmem:   cover (ev_fwd_a_exmem);
      c_fwd_a_memwb:   cover (ev_fwd_a_memwb);
      c_fwd_b_exmem:   cover (ev_fwd_b_exmem);
      c_fwd_b_memwb:   cover (ev_fwd_b_memwb);
      c_fwd_prio_a:    cover (ev_fwd_prio_a);
      c_fwd_prio_b:    cover (ev_fwd_prio_b);
      c_load_use:      cover (ev_load_use);

      // Branches & Jumps
      if (ev_br_taken)      cov_br_taken     <= cov_br_taken + 1;
      if (ev_br_not_taken)  cov_br_not_taken <= cov_br_not_taken + 1;
      if (ev_br_correct)    cov_br_correct   <= cov_br_correct + 1;
      if (ev_br_miss)       cov_br_miss      <= cov_br_miss + 1;
      if (ev_jump_taken)    cov_jump_taken   <= cov_jump_taken + 1;
      c_br_taken:      cover (ev_br_taken);
      c_br_not_taken:  cover (ev_br_not_taken);
      c_br_correct:    cover (ev_br_correct);
      c_br_miss:       cover (ev_br_miss);
      c_jump_taken:    cover (ev_jump_taken);

      // Exceptions / Traps
      if (ev_exc_ecall)     cov_exc_ecall     <= cov_exc_ecall + 1;
      if (ev_exc_illegal)   cov_exc_illegal   <= cov_exc_illegal + 1;
      if (ev_exc_mis_ld)    cov_exc_mis_ld    <= cov_exc_mis_ld + 1;
      if (ev_exc_mis_st)    cov_exc_mis_st    <= cov_exc_mis_st + 1;
      if (ev_exc_tlb_pf)    cov_exc_tlb_pf    <= cov_exc_tlb_pf + 1;
      if (ev_exc_tlb_perm)  cov_exc_tlb_perm  <= cov_exc_tlb_perm + 1;
      if (ev_trap_redirect) cov_trap_redirect <= cov_trap_redirect + 1;
      c_exc_ecall:     cover (ev_exc_ecall);
      c_exc_illegal:   cover (ev_exc_illegal);
      c_exc_mis_ld:    cover (ev_exc_mis_ld);
      c_exc_mis_st:    cover (ev_exc_mis_st);
      c_exc_tlb_pf:    cover (ev_exc_tlb_pf);
      c_exc_tlb_perm:  cover (ev_exc_tlb_perm);
      c_trap_redirect: cover (ev_trap_redirect);

      // Cache & TLB events
      if (ev_dc_hit)        cov_dc_hit     <= cov_dc_hit + 1;
      if (ev_dc_miss)       cov_dc_miss    <= cov_dc_miss + 1;
      if (ev_dc_wb)         cov_dc_wb      <= cov_dc_wb + 1;
      if (ev_dc_refill)     cov_dc_refill  <= cov_dc_refill + 1;
      if (ev_tlb_hit)       cov_tlb_hit    <= cov_tlb_hit + 1;
      if (ev_tlb_miss)      cov_tlb_miss   <= cov_tlb_miss + 1;
      if (ev_tlb_refill)    cov_tlb_refill <= cov_tlb_refill + 1;
      if (ev_mem_stall)     cov_mem_stall  <= cov_mem_stall + 1;
      c_dc_hit:        cover (ev_dc_hit);
      c_dc_miss:       cover (ev_dc_miss);
      c_dc_wb:         cover (ev_dc_wb);
      c_dc_refill:     cover (ev_dc_refill);
      c_tlb_hit:       cover (ev_tlb_hit);
      c_tlb_miss:      cover (ev_tlb_miss);
      c_tlb_refill:    cover (ev_tlb_refill);
      c_mem_stall:     cover (ev_mem_stall);
    end
  end

`ifdef COVERAGE_ENABLED
  final begin
    $c("Verilated::threadContextp()->coveragep()->write(\"coverage.dat\");");
  end
`endif
endmodule : tb_core
