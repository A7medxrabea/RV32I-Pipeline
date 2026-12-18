module branch_predictor #(parameter int ENTRIES = 64) (
    input  logic clk, rst_n,
    input  logic [31:0] fetch_pc,       // the address being fetched now
    output logic        pred_taken,     // our guess: jump?
    output logic [31:0] pred_target,    // our guess: where to
    input  logic        update_en,      // a branch finished: learn from it
    input  logic [31:0] update_pc,
    input  logic        update_taken,
    input  logic [31:0] update_target
);
`ifdef STATIC_PRED
  // "always guess not taken" version, kept for comparing in Step 4
  assign pred_taken  = 1'b0;
  assign pred_target = fetch_pc + 32'd4;
`else
  localparam int IDX_W = $clog2(ENTRIES);   // bits used to pick a table row
  localparam int TAG_W = 30 - IDX_W;        // remaining bits, used to confirm a match

  logic [1:0]       bht        [ENTRIES];   // the 0..3 scores
  logic             btb_valid  [ENTRIES];
  logic [TAG_W-1:0] btb_tag    [ENTRIES];
  logic [31:0]      btb_target [ENTRIES];

  logic [IDX_W-1:0] f_idx, u_idx;
  assign f_idx = fetch_pc [IDX_W+1:2];
  assign u_idx = update_pc[IDX_W+1:2];

  logic btb_hit;
  assign btb_hit     = btb_valid[f_idx] && (btb_tag[f_idx] == fetch_pc[31:IDX_W+2]);
  assign pred_taken  = btb_hit && bht[f_idx][1];     // score 2 or 3 -> taken
  assign pred_target = btb_hit ? btb_target[f_idx] : fetch_pc + 32'd4;

  always_ff @(posedge clk or negedge rst_n) begin
    if (!rst_n) begin
      for (int i = 0; i < ENTRIES; i++) begin
        bht[i] <= 2'b01;  btb_valid[i] <= 1'b0;
        btb_tag[i] <= '0; btb_target[i] <= 32'd0;
      end
    end else if (update_en) begin
      if      ( update_taken && bht[u_idx] != 2'b11) bht[u_idx] <= bht[u_idx] + 2'd1;
      else if (!update_taken && bht[u_idx] != 2'b00) bht[u_idx] <= bht[u_idx] - 2'd1;
      if (update_taken) begin                         // remember where it went
        btb_valid[u_idx]  <= 1'b1;
        btb_tag[u_idx]    <= update_pc[31:IDX_W+2];
        btb_target[u_idx] <= update_target;
      end
    end
  end
`endif
endmodule : branch_predictor
