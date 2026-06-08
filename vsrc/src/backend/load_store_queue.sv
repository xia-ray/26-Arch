`ifndef BACKEND_LOAD_STORE_QUEUE_SV
`define BACKEND_LOAD_STORE_QUEUE_SV

`include "include/core/core_common_pkg.sv"
`include "include/core/core_backend_pkg.sv"
`include "include/core/core_conf_pkg.sv"

module load_store_queue
  import core_common_pkg::ls_instr_t;
  import core_common_pkg::LS_LOAD;
  import core_common_pkg::LS_STORE;
  import core_conf_pkg::LSQ_LOG_SIZE;
  import core_conf_pkg::LSQ_SIZE;
  import core_conf_pkg::LSU_CNT;
  import core_backend_pkg::lsq_idx_t;
  import core_backend_pkg::lsq_entry_t;
  import core_backend_pkg::lsq_sync_req_t;
  import core_backend_pkg::lsq_fwd_req_t;
  import core_backend_pkg::lsq_fwd_resp_t;
(
    input logic clk_i,
    input logic rst_i,
    // register
    input logic regist_i,
    input ls_instr_t instr_i,
    input core_backend_pkg::reorder_buffer_idx_t rob_idx_i,
    output lsq_idx_t nxt_lsq_idx_o,
    // status
    output logic full_o,
    output lsq_idx_t head_idx_o,
    // retire
    output logic head_valid_o,
    output lsq_entry_t head_o,
    input logic free_head_i,
    // from load store unit
    input lsq_sync_req_t sync_req_i[LSU_CNT - 1 : 0],
    input lsq_fwd_req_t fwd_req_i[LSU_CNT - 1 : 0],
    output lsq_fwd_resp_t fwd_resp_o[LSU_CNT - 1 : 0]
);

  lsq_entry_t entries[LSQ_SIZE - 1 : 0];
  logic [LSQ_LOG_SIZE : 0] st, ed;

  assign nxt_lsq_idx_o = lsq_idx_t'(ed);
  assign full_o = st[LSQ_LOG_SIZE] != ed[LSQ_LOG_SIZE] && lsq_idx_t'(st) == lsq_idx_t'(ed);
  assign head_idx_o = lsq_idx_t'(st);
  assign head_valid_o = st != ed;
  assign head_o = entries[lsq_idx_t'(st)];

  always_ff @(posedge clk_i) begin : register
    if (rst_i) begin
      st <= '0;
      ed <= '0;
    end else begin
      // register
      if (regist_i) begin
        entries[lsq_idx_t'(ed)].ls_type <= instr_i.ls_type;
        entries[lsq_idx_t'(ed)].size <= instr_i.size;
        entries[lsq_idx_t'(ed)].strobe <= '0;
        entries[lsq_idx_t'(ed)].sync <= 1'b0;
        entries[lsq_idx_t'(ed)].rob_idx <= rob_idx_i;
        ed <= ed + 1;
      end
      // update addr & data
      for (int i = 0; i < LSU_CNT; i++) begin
        if (sync_req_i[i].valid) begin
          entries[sync_req_i[i].entry_idx].addr   <= sync_req_i[i].addr;
          entries[sync_req_i[i].entry_idx].strobe <= sync_req_i[i].strobe;
          entries[sync_req_i[i].entry_idx].data   <= sync_req_i[i].data;
          entries[sync_req_i[i].entry_idx].sync   <= 1'b1;
        end
      end
      // retire
      if (free_head_i & head_valid_o) begin
        st <= st + 1;
      end
    end
  end

  always_comb begin : forward_driver
    for (int i = 0; i < LSU_CNT; i++) begin
      fwd_resp_o[i] = forward_resp(fwd_req_i[i]);
    end
  end

  function automatic common::strobe_t size_strobe(input common::msize_t size);
    case (size)
      common::MSIZE1: return 8'h01;
      common::MSIZE2: return 8'h03;
      common::MSIZE4: return 8'h0f;
      common::MSIZE8: return 8'hff;
      default: return '0;
    endcase
  endfunction

  function automatic common::strobe_t req_strobe(input lsq_fwd_req_t req);
    return size_strobe(req.size) << req.addr[2:0];
  endfunction

  function automatic common::word_t strobe_mask(input common::strobe_t strobe);
    common::word_t mask;
    mask = '0;
    for (int i = 0; i < 8; i++) begin
      if (strobe[i]) mask[i*8+:8] = 8'hff;
    end
    return mask;
  endfunction

  function automatic logic same_word(input common::addr_t lhs, input common::addr_t rhs);
    return lhs[63:3] == rhs[63:3];
  endfunction

  function automatic logic older_entry(input lsq_idx_t entry_idx, input lsq_idx_t req_idx);
    logic seen_entry;
    seen_entry  = 1'b0;
    older_entry = 1'b0;

    for (int i = 0; i < LSQ_SIZE; i++) begin
      lsq_idx_t idx;
      idx = lsq_idx_t'(st + (LSQ_LOG_SIZE + 1)'(i));
      if (idx == req_idx) return seen_entry || entry_idx == idx;
      if (idx == entry_idx) seen_entry = 1'b1;
    end
  endfunction

  function automatic lsq_fwd_resp_t forward_resp(input lsq_fwd_req_t req);
    common::strobe_t needed;
    common::strobe_t covered;
    common::word_t   data;
    common::word_t   mask;

    needed = req_strobe(req);
    covered = '0;
    data = '0;

    for (int i = 0; i < LSQ_SIZE; i++) begin
      lsq_idx_t idx;
      idx = lsq_idx_t'(st + (LSQ_LOG_SIZE + 1)'(i));
      if (idx == req.idx) break;

      if (entries[idx].ls_type == LS_STORE && entries[idx].sync && same_word(
              entries[idx].addr, req.addr
          )) begin
        mask = strobe_mask(entries[idx].strobe & needed);
        data = (data & ~mask) | (entries[idx].data & mask);
        covered |= entries[idx].strobe & needed;
      end
    end

    return '{valid: (covered & needed) == needed, data: data};
  endfunction

endmodule

`endif
