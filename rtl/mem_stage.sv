// ============================================================
// mem_stage.sv — Phase 3: TLB + Hardware Page Table Walker
//   + Data Cache + Fixed-Latency Backing dmem
// ============================================================
module mem_stage import rv32i_pkg::*; #(
    parameter int CACHE_ASSOC = 1, // 1 = direct-mapped, 2 = 2-way LRU
    parameter int MEM_LATENCY = 2, // backing dmem cycles per 32-bit word beat
    parameter int PTW_LATENCY = 4  // cycles for single-level page table walk
) (
    input  logic        clk,
    input  logic        rst_n,
    input  logic        valid,
    input  ctrl_t       ctrl,
    input  logic        kill,        // pre-MEM trap (ECALL / illegal / misaligned)
    input  logic [31:0] alu_result,  // virtual byte address
    input  logic [31:0] store_data,
    output logic [31:0] mem_rdata,
    output logic        mem_stall,   // 1 = freeze pipeline during TLB/cache miss
    output logic        mem_fault    // 1 = page fault or permission fault
);

  localparam int PAGE_BITS = 12;
  localparam int VPN_BITS  = 32 - PAGE_BITS;

  logic req_active;
  assign req_active = valid && (ctrl.mem_read || ctrl.mem_write) && !kill;

  // ---------------- TLB ----------------
  logic        tlb_hit;
  logic [31:0] tlb_paddr;
  logic        tlb_perm_r, tlb_perm_w;
  logic        tlb_refill_en;
  logic [VPN_BITS-1:0] tlb_refill_vpn, tlb_refill_ppn;
  logic        tlb_refill_r, tlb_refill_w;

  tlb #(
      .ENTRIES  (8),
      .PAGE_BITS(PAGE_BITS)
  ) tlb_inst (
      .clk          (clk),
      .rst_n        (rst_n),
      .lookup_valid (req_active),
      .vaddr        (alu_result),
      .tlb_hit      (tlb_hit),
      .paddr        (tlb_paddr),
      .perm_r       (tlb_perm_r),
      .perm_w       (tlb_perm_w),
      .refill_en    (tlb_refill_en),
      .refill_vpn   (tlb_refill_vpn),
      .refill_ppn   (tlb_refill_ppn),
      .refill_perm_r(tlb_refill_r),
      .refill_perm_w(tlb_refill_w)
  );

  // ---------------- Single-Level Page Table + Walker ----------------
  // Pages 0..3  (0x0000-0x3FFF): identity-mapped R/W to 16 KB dmem
  // Pages 4..11 (0x4000-0xBFFF): aliased R/W to physical pages 0..3
  // Page  12    (0xC000-0xCFFF): read-only (R=1, W=0) -> PPN 0 (write fault test)
  // Pages 13+   (0xD000+)      : unmapped (valid=0 -> page fault test)
  logic [VPN_BITS-1:0] req_vpn;
  assign req_vpn = alu_result[31:PAGE_BITS];

  logic                pte_valid;
  logic                pte_r, pte_w;
  logic [VPN_BITS-1:0] pte_ppn;

  always_comb begin
    pte_valid = 1'b0;
    pte_r     = 1'b0;
    pte_w     = 1'b0;
    pte_ppn   = '0;

    if (req_vpn < VPN_BITS'(12)) begin
      pte_valid = 1'b1;
      pte_r     = 1'b1;
      pte_w     = 1'b1;
      pte_ppn   = {18'd0, req_vpn[1:0]};
    end else if (req_vpn == VPN_BITS'(12)) begin
      pte_valid = 1'b1;
      pte_r     = 1'b1;
      pte_w     = 1'b0;
      pte_ppn   = 20'd0;
    end
  end

  typedef enum logic {
    PTW_IDLE = 1'b0,
    PTW_WALK = 1'b1
  } ptw_state_e;

  ptw_state_e ptw_state_q;
  logic [$clog2(PTW_LATENCY+1)-1:0] ptw_cnt_q;
  logic ptw_just_done_q;

  logic [31:0] tlb_hit_count;
  logic [31:0] tlb_miss_count;

  logic ptw_done_now;
  logic ptw_fault;
  logic perm_fault;

  assign ptw_done_now   = (ptw_state_q == PTW_WALK) &&
                          (ptw_cnt_q == $clog2(PTW_LATENCY+1)'(PTW_LATENCY - 1));
  assign ptw_fault      = req_active && !tlb_hit && ptw_done_now && !pte_valid;
  assign perm_fault     = req_active && tlb_hit &&
                          ((ctrl.mem_read && !tlb_perm_r) || (ctrl.mem_write && !tlb_perm_w));
  assign mem_fault      = ptw_fault || perm_fault;

  assign tlb_refill_en  = req_active && !tlb_hit && ptw_done_now && pte_valid;
  assign tlb_refill_vpn = req_vpn;
  assign tlb_refill_ppn = pte_ppn;
  assign tlb_refill_r   = pte_r;
  assign tlb_refill_w   = pte_w;

  always_ff @(posedge clk or negedge rst_n) begin
    if (!rst_n) begin
      ptw_state_q     <= PTW_IDLE;
      ptw_cnt_q       <= '0;
      ptw_just_done_q <= 1'b0;
      tlb_hit_count   <= 32'd0;
      tlb_miss_count  <= 32'd0;
    end else begin
      // Page table walker FSM
      unique case (ptw_state_q)
        PTW_IDLE: begin
          if (req_active && !tlb_hit) begin
            ptw_state_q    <= PTW_WALK;
            ptw_cnt_q      <= '0;
            tlb_miss_count <= tlb_miss_count + 32'd1;
          end
        end
        PTW_WALK: begin
          if (!req_active || ptw_done_now) begin
            ptw_state_q <= PTW_IDLE;
            ptw_cnt_q   <= '0;
          end else begin
            ptw_cnt_q <= ptw_cnt_q + 1'b1;
          end
        end
      endcase

      // Track TLB hit accounting once per completed non-PTW access
      if (tlb_refill_en) begin
        ptw_just_done_q <= 1'b1;
      end else if (!mem_stall) begin
        if (req_active && tlb_hit && !mem_fault && !ptw_just_done_q) begin
          tlb_hit_count <= tlb_hit_count + 32'd1;
        end
        ptw_just_done_q <= 1'b0;
      end
    end
  end

  // ---------------- Data Cache ----------------
  logic        cache_req_valid;
  logic [31:0] cache_rdata;
  logic        cache_ready;

  logic        bm_req_valid;
  logic        bm_req_we;
  logic [31:0] bm_req_addr;
  logic [31:0] bm_req_wdata;
  logic [31:0] bm_resp_rdata;
  logic        bm_resp_ready;

  assign cache_req_valid = req_active && tlb_hit && !mem_fault;

  cache #(
      .NUM_SETS  (16),
      .BLOCK_SIZE(16),
      .ASSOC     (CACHE_ASSOC)
  ) dcache_inst (
      .clk           (clk),
      .rst_n         (rst_n),
      .req_valid     (cache_req_valid),
      .req_we        (ctrl.mem_write),
      .req_addr      (tlb_paddr),
      .req_wdata     (store_data),
      .req_size      (ctrl.mem_size),
      .resp_rdata    (cache_rdata),
      .resp_ready    (cache_ready),
      .mem_req_valid (bm_req_valid),
      .mem_req_we    (bm_req_we),
      .mem_req_addr  (bm_req_addr),
      .mem_req_wdata (bm_req_wdata),
      .mem_resp_rdata(bm_resp_rdata),
      .mem_resp_ready(bm_resp_ready)
  );

  // ---------------- Fixed-Latency Backing dmem ----------------
  logic [$clog2(MEM_LATENCY+1)-1:0] mem_lat_cnt_q;
  logic dmem_we;

  always_ff @(posedge clk or negedge rst_n) begin
    if (!rst_n) begin
      mem_lat_cnt_q <= '0;
    end else if (!bm_req_valid) begin
      mem_lat_cnt_q <= '0;
    end else if (mem_lat_cnt_q == $clog2(MEM_LATENCY+1)'(MEM_LATENCY - 1)) begin
      mem_lat_cnt_q <= '0;
    end else begin
      mem_lat_cnt_q <= mem_lat_cnt_q + 1'b1;
    end
  end

  assign bm_resp_ready = bm_req_valid &&
                         (mem_lat_cnt_q == $clog2(MEM_LATENCY+1)'(MEM_LATENCY - 1));
  assign dmem_we       = bm_req_valid && bm_req_we && bm_resp_ready;

  dmem #(.BYTES(16384)) dmem_inst (
      .clk        (clk),
      .addr       (bm_req_addr),
      .wdata      (bm_req_wdata),
      .we         (dmem_we),
      .size       (2'b10),  // cache transfers full 32-bit words
      .is_unsigned(1'b0),
      .rdata      (bm_resp_rdata)
  );

  // ---------------- Load Sign/Zero Extension & Stall ----------------
  always_comb begin
    unique case (ctrl.mem_size)
      2'b00:   mem_rdata = ctrl.mem_unsigned ? {24'd0, cache_rdata[7:0]}
                                             : {{24{cache_rdata[7]}},  cache_rdata[7:0]};
      2'b01:   mem_rdata = ctrl.mem_unsigned ? {16'd0, cache_rdata[15:0]}
                                             : {{16{cache_rdata[15]}}, cache_rdata[15:0]};
      default: mem_rdata = cache_rdata;
    endcase
  end

  assign mem_stall = req_active && !mem_fault && (!tlb_hit || !cache_ready);

endmodule : mem_stage
