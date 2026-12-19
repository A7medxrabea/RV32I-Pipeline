// ============================================================
// tlb.sv — Phase 3: 8-Entry Fully-Associative TLB
//   - 4 KB pages (PAGE_BITS = 12, VPN = vaddr[31:12])
//   - Valid + R/W permission bits
//   - FIFO replacement on refill
// ============================================================
module tlb #(
    parameter int ENTRIES   = 8,
    parameter int PAGE_BITS = 12
) (
    input  logic                   clk,
    input  logic                   rst_n,

    // Translation lookup (combinational)
    input  logic                   lookup_valid,
    input  logic [31:0]            vaddr,
    output logic                   tlb_hit,
    output logic [31:0]            paddr,
    output logic                   perm_r,
    output logic                   perm_w,

    // Refill interface (from hardware page table walker)
    input  logic                   refill_en,
    input  logic [31-PAGE_BITS:0]  refill_vpn,
    input  logic [31-PAGE_BITS:0]  refill_ppn,
    input  logic                   refill_perm_r,
    input  logic                   refill_perm_w
);

  localparam int VPN_BITS = 32 - PAGE_BITS;
  localparam int PTR_BITS = $clog2(ENTRIES);

  logic                valid_arr  [0:ENTRIES-1];
  logic [VPN_BITS-1:0] vpn_arr    [0:ENTRIES-1];
  logic [VPN_BITS-1:0] ppn_arr    [0:ENTRIES-1];
  logic                perm_r_arr [0:ENTRIES-1];
  logic                perm_w_arr [0:ENTRIES-1];

  logic [PTR_BITS-1:0] fifo_ptr_q;

  logic [VPN_BITS-1:0]  req_vpn;
  logic [PAGE_BITS-1:0] req_off;
  assign req_vpn = vaddr[31:PAGE_BITS];
  assign req_off = vaddr[PAGE_BITS-1:0];

  // Fully-associative combinational lookup
  always_comb begin
    tlb_hit = 1'b0;
    paddr   = vaddr;
    perm_r  = 1'b0;
    perm_w  = 1'b0;
    if (lookup_valid) begin
      for (int i = 0; i < ENTRIES; i++) begin
        if (valid_arr[i] && (vpn_arr[i] == req_vpn)) begin
          tlb_hit = 1'b1;
          paddr   = {ppn_arr[i], req_off};
          perm_r  = perm_r_arr[i];
          perm_w  = perm_w_arr[i];
        end
      end
    end
  end

  // Sequential reset and FIFO refill
  always_ff @(posedge clk or negedge rst_n) begin
    if (!rst_n) begin
      fifo_ptr_q <= '0;
      for (int i = 0; i < ENTRIES; i++) begin
        valid_arr[i]  <= 1'b0;
        vpn_arr[i]    <= '0;
        ppn_arr[i]    <= '0;
        perm_r_arr[i] <= 1'b0;
        perm_w_arr[i] <= 1'b0;
      end
    end else if (refill_en) begin
      valid_arr[fifo_ptr_q]  <= 1'b1;
      vpn_arr[fifo_ptr_q]    <= refill_vpn;
      ppn_arr[fifo_ptr_q]    <= refill_ppn;
      perm_r_arr[fifo_ptr_q] <= refill_perm_r;
      perm_w_arr[fifo_ptr_q] <= refill_perm_w;
      fifo_ptr_q             <= fifo_ptr_q + PTR_BITS'(1);
    end
  end

endmodule : tlb
