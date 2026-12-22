// ============================================================
// cache.sv — Phase 3: Configurable Direct-Mapped / 2-Way
// Write-Back, Write-Allocate Data Cache
//   - NUM_SETS   = 16
//   - BLOCK_SIZE = 16 bytes (4 words per line)
//   - ASSOC      = 1 (direct-mapped) or 2 (2-way LRU)
// ============================================================
module cache #(
    parameter int NUM_SETS   = 16,
    parameter int BLOCK_SIZE = 16, // bytes per cache line
    parameter int ASSOC      = 1   // 1 = direct-mapped, 2 = 2-way LRU
) (
    input  logic        clk,
    input  logic        rst_n,

    // CPU-side request interface
    input  logic        req_valid,
    input  logic        req_we,
    input  logic [31:0] req_addr,
    input  logic [31:0] req_wdata,
    input  logic [1:0]  req_size,
    output logic [31:0] resp_rdata,
    output logic        resp_ready,

    // Backing-memory interface (32-bit word beats)
    output logic        mem_req_valid,
    output logic        mem_req_we,
    output logic [31:0] mem_req_addr,
    output logic [31:0] mem_req_wdata,
    input  logic [31:0] mem_resp_rdata,
    input  logic        mem_resp_ready
);

  localparam int WORDS_PER_LINE = BLOCK_SIZE / 4;
  localparam int OFFSET_BITS    = $clog2(BLOCK_SIZE);
  localparam int INDEX_BITS     = $clog2(NUM_SETS);
  localparam int WORD_BITS      = $clog2(WORDS_PER_LINE);
  localparam int TAG_BITS       = 32 - INDEX_BITS - OFFSET_BITS;

  typedef enum logic [1:0] {
    S_IDLE   = 2'd0,
    S_WB     = 2'd1,
    S_REFILL = 2'd2
  } state_e;

  state_e state_q;

  // Cache storage arrays
  logic                valid_arr [0:NUM_SETS-1][0:ASSOC-1];
  logic                dirty_arr [0:NUM_SETS-1][0:ASSOC-1];
  logic [TAG_BITS-1:0] tag_arr   [0:NUM_SETS-1][0:ASSOC-1];
  logic [31:0]         data_arr  [0:NUM_SETS-1][0:ASSOC-1][0:WORDS_PER_LINE-1];
  logic                lru_arr   [0:NUM_SETS-1]; // 0 = way 0 is LRU, 1 = way 1 is LRU

  // Performance counters (observed by tb_core.sv and GTKWave)
  logic [31:0] hit_count;
  logic [31:0] miss_count;

  // Latched miss transaction state
  logic [TAG_BITS-1:0]   req_tag_q;
  logic [INDEX_BITS-1:0] req_index_q;
  logic [TAG_BITS-1:0]   wb_tag_q;
  logic                  victim_way_q;
  logic [WORD_BITS-1:0]  word_cnt_q;
  logic                  refill_just_done_q;

  // Address breakdown
  logic [TAG_BITS-1:0]   req_tag;
  logic [INDEX_BITS-1:0] req_index;
  logic [WORD_BITS-1:0]  req_word_off;
  logic [1:0]            req_byte_off;

  assign req_tag      = req_addr[31 : INDEX_BITS + OFFSET_BITS];
  assign req_index    = req_addr[INDEX_BITS + OFFSET_BITS - 1 : OFFSET_BITS];
  assign req_word_off = req_addr[OFFSET_BITS - 1 : 2];
  assign req_byte_off = req_addr[1:0];

  // Tag comparison and victim selection
  logic hit;
  logic hit_way;
  logic victim_way;

  generate
    if (ASSOC == 1) begin : gen_dm
      always_comb begin
        hit        = valid_arr[req_index][0] && (tag_arr[req_index][0] == req_tag);
        hit_way    = 1'b0;
        victim_way = 1'b0;
      end
    end else begin : gen_2way
      logic hit0, hit1;
      always_comb begin
        hit0    = valid_arr[req_index][0] && (tag_arr[req_index][0] == req_tag);
        hit1    = valid_arr[req_index][1] && (tag_arr[req_index][1] == req_tag);
        hit     = hit0 || hit1;
        hit_way = hit1 ? 1'b1 : 1'b0;

        if (!valid_arr[req_index][0])      victim_way = 1'b0;
        else if (!valid_arr[req_index][1]) victim_way = 1'b1;
        else                               victim_way = lru_arr[req_index];
      end
    end
  endgenerate

  // Read data extraction (zero-extended; mem_stage applies sign/zero ext)
  logic [31:0] hit_word;
  assign hit_word = data_arr[req_index][hit_way][req_word_off];

  always_comb begin
    unique case (req_size)
      2'b00: begin
        unique case (req_byte_off)
          2'b00: resp_rdata = {24'd0, hit_word[7:0]};
          2'b01: resp_rdata = {24'd0, hit_word[15:8]};
          2'b10: resp_rdata = {24'd0, hit_word[23:16]};
          2'b11: resp_rdata = {24'd0, hit_word[31:24]};
        endcase
      end
      2'b01: begin
        resp_rdata = req_byte_off[1] ? {16'd0, hit_word[31:16]}
                                     : {16'd0, hit_word[15:0]};
      end
      default: resp_rdata = hit_word;
    endcase
  end

  // Sub-word store merge into existing cache word
  logic [31:0] merged_word;
  always_comb begin
    merged_word = hit_word;
    unique case (req_size)
      2'b00: begin
        unique case (req_byte_off)
          2'b00: merged_word[7:0]   = req_wdata[7:0];
          2'b01: merged_word[15:8]  = req_wdata[7:0];
          2'b10: merged_word[23:16] = req_wdata[7:0];
          2'b11: merged_word[31:24] = req_wdata[7:0];
        endcase
      end
      2'b01: begin
        if (req_byte_off[1]) merged_word[31:16] = req_wdata[15:0];
        else                 merged_word[15:0]  = req_wdata[15:0];
      end
      default: merged_word = req_wdata;
    endcase
  end

  // CPU ready and backing-memory request signals
  assign resp_ready = (state_q == S_IDLE) && (!req_valid || hit);

  always_comb begin
    mem_req_valid = 1'b0;
    mem_req_we    = 1'b0;
    mem_req_addr  = 32'd0;
    mem_req_wdata = 32'd0;

    unique case (state_q)
      S_WB: begin
        mem_req_valid = 1'b1;
        mem_req_we    = 1'b1;
        mem_req_addr  = {wb_tag_q, req_index_q, word_cnt_q, 2'b00};
        mem_req_wdata = data_arr[req_index_q][victim_way_q][word_cnt_q];
      end
      S_REFILL: begin
        mem_req_valid = 1'b1;
        mem_req_we    = 1'b0;
        mem_req_addr  = {req_tag_q, req_index_q, word_cnt_q, 2'b00};
        mem_req_wdata = 32'd0;
      end
      default: ;
    endcase
  end

  // Main cache controller FSM
  always_ff @(posedge clk or negedge rst_n) begin
    if (!rst_n) begin
      state_q            <= S_IDLE;
      req_tag_q          <= '0;
      req_index_q        <= '0;
      wb_tag_q           <= '0;
      victim_way_q       <= 1'b0;
      word_cnt_q         <= '0;
      refill_just_done_q <= 1'b0;
      hit_count          <= 32'd0;
      miss_count         <= 32'd0;
      for (int s = 0; s < NUM_SETS; s++) begin
        lru_arr[s] <= 1'b0;
        for (int w = 0; w < ASSOC; w++) begin
          valid_arr[s][w] <= 1'b0;
          dirty_arr[s][w] <= 1'b0;
          tag_arr[s][w]   <= '0;
          for (int k = 0; k < WORDS_PER_LINE; k++) begin
            data_arr[s][w][k] <= 32'd0;
          end
        end
      end
    end else begin
      unique case (state_q)
        S_IDLE: begin
          if (req_valid) begin
            if (hit) begin
              if (!refill_just_done_q) begin
                hit_count <= hit_count + 32'd1;
              end
              refill_just_done_q <= 1'b0;
              if (req_we) begin
                data_arr[req_index][hit_way][req_word_off] <= merged_word;
                dirty_arr[req_index][hit_way]              <= 1'b1;
              end
              if (ASSOC > 1) begin
                lru_arr[req_index] <= ~hit_way;
              end
            end else begin
              // Cache miss: record miss and start write-back (if dirty) or refill
              miss_count   <= miss_count + 32'd1;
              req_tag_q    <= req_tag;
              req_index_q  <= req_index;
              victim_way_q <= victim_way;
              wb_tag_q     <= tag_arr[req_index][victim_way];
              word_cnt_q   <= '0;
              if (valid_arr[req_index][victim_way] && dirty_arr[req_index][victim_way]) begin
                state_q <= S_WB;
              end else begin
                state_q <= S_REFILL;
              end
            end
          end else begin
            refill_just_done_q <= 1'b0;
          end
        end

        S_WB: begin
          if (mem_resp_ready) begin
            if (word_cnt_q == WORD_BITS'(WORDS_PER_LINE - 1)) begin
              word_cnt_q <= '0;
              state_q    <= S_REFILL;
            end else begin
              word_cnt_q <= word_cnt_q + WORD_BITS'(1);
            end
          end
        end

        S_REFILL: begin
          if (mem_resp_ready) begin
            data_arr[req_index_q][victim_way_q][word_cnt_q] <= mem_resp_rdata;
            if (word_cnt_q == WORD_BITS'(WORDS_PER_LINE - 1)) begin
              valid_arr[req_index_q][victim_way_q] <= 1'b1;
              dirty_arr[req_index_q][victim_way_q] <= 1'b0;
              tag_arr[req_index_q][victim_way_q]   <= req_tag_q;
              if (ASSOC > 1) begin
                lru_arr[req_index_q] <= ~victim_way_q;
              end
              word_cnt_q         <= '0;
              refill_just_done_q <= 1'b1;
              state_q            <= S_IDLE;
            end else begin
              word_cnt_q <= word_cnt_q + WORD_BITS'(1);
            end
          end
        end

        default: state_q <= S_IDLE;
      endcase
    end
  end

endmodule : cache
