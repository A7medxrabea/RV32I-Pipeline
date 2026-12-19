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

endmodule : tb_core
