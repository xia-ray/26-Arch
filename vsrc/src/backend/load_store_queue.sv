`ifndef BACKEND_LOAD_STORE_QUEUE_SV
`define BACKEND_LOAD_STORE_QUEUE_SV

`include "include/core/core_common_pkg.sv"
`include "include/core/core_backend_pkg.sv"
`include "include/core/core_conf_pkg.sv"
`include "include/core/core_log_pkg.sv"
`include "src/bi_com.sv"
`include "src/sig_com.sv"
`include "src/uni_com.sv"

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
  import core_backend_pkg::lsq_head_req_t;
  import core_backend_pkg::lsq_issue_status_t;
  import core_backend_pkg::lsq_regist_req_t;
  import core_backend_pkg::lsq_regist_resp_t;
(
    input logic clk_i,
    input logic rst_i,
    bi_com.resp regist_i,
    sig_com.src tail_o,
    uni_com.dst recover_i,
    bi_com.resp head_i,
    uni_com.dst free_i,
    uni_com.dst addr_sync_req_i,
    uni_com.dst sync_req_i[LSU_CNT - 1 : 0],
    sig_com.src issue_status_o,
    bi_com.resp fwd_i[LSU_CNT - 1 : 0]
);

  lsq_entry_t entries[LSQ_SIZE - 1 : 0];
  lsq_issue_status_t [LSQ_SIZE - 1 : 0] issue_status;
  logic [LSQ_LOG_SIZE : 0] st, ed;
  lsq_regist_req_t regist_req;
  lsq_regist_resp_t regist_resp;
  core_backend_pkg::lsq_ptr_t recover_tail;
  lsq_head_req_t head_req;
  lsq_sync_req_t addr_sync_req;
  lsq_sync_req_t sync_req[LSU_CNT - 1 : 0];
  lsq_fwd_req_t fwd_req[LSU_CNT - 1 : 0];
  lsq_fwd_resp_t fwd_resp[LSU_CNT - 1 : 0];
  logic addr_sync_valid;
  logic sync_valid[LSU_CNT - 1 : 0];
  logic fwd_valid[LSU_CNT - 1 : 0];
  logic fwd_done[LSU_CNT - 1 : 0];
  logic full, head_valid, head_match;
  logic [63:0] regist_cnt_q;
  logic [63:0] free_cnt_q;
  logic [63:0] addr_sync_cnt_q;
  logic [63:0] data_sync_cnt_q;
  logic [63:0] fwd_req_cnt_q;
  logic [63:0] fwd_hit_cnt_q;

  assign regist_req = lsq_regist_req_t'(regist_i.req_data);
  assign recover_tail = core_backend_pkg::lsq_ptr_t'(recover_i.data);
  assign head_req = lsq_head_req_t'(head_i.req_data);
  assign tail_o.data = ed;
  assign full = st[LSQ_LOG_SIZE] != ed[LSQ_LOG_SIZE] && lsq_idx_t'(st) == lsq_idx_t'(ed);
  assign head_valid = st != ed;
  assign head_match = head_valid && entries[lsq_idx_t'(st)].rob_idx == head_req.rob_idx;
  assign regist_i.accept = !full;
  assign regist_i.done = !full;
  assign regist_resp = '{idx: lsq_idx_t'(ed)};
  assign regist_i.resp_data = regist_resp;
  assign head_i.accept = head_match;
  assign head_i.done = head_match;
  assign head_i.resp_data = head_match ? entries[lsq_idx_t'(st)] : '0;
  assign free_i.consume = free_i.valid && head_match;
  assign recover_i.consume = recover_i.valid;
  assign addr_sync_req = lsq_sync_req_t'(addr_sync_req_i.data);
  assign addr_sync_valid = addr_sync_req_i.valid;
  assign addr_sync_req_i.consume = addr_sync_req_i.valid;
  assign issue_status_o.data = issue_status;

  for (genvar i = 0; i < LSU_CNT; i++) begin : gen_lsq_com
    assign sync_req[i] = lsq_sync_req_t'(sync_req_i[i].data);
    assign sync_valid[i] = sync_req_i[i].valid;
    assign sync_req_i[i].consume = sync_req_i[i].valid;
    assign fwd_req[i] = lsq_fwd_req_t'(fwd_i[i].req_data);
    assign fwd_valid[i] = fwd_i[i].valid;
    assign fwd_i[i].accept = fwd_i[i].valid;
    assign fwd_i[i].done = fwd_done[i];
    assign fwd_i[i].resp_data = fwd_resp[i];
  end

  always_ff @(posedge clk_i) begin : register
    if (rst_i) begin
      st <= '0;
      ed <= '0;
      regist_cnt_q <= '0;
      free_cnt_q <= '0;
      addr_sync_cnt_q <= '0;
      data_sync_cnt_q <= '0;
      fwd_req_cnt_q <= '0;
      fwd_hit_cnt_q <= '0;
    end else if (recover_i.valid) begin
      ed <= recover_tail;
      if (addr_sync_valid) begin
        addr_sync_cnt_q <= addr_sync_cnt_q + 64'd1;
      end
      if (addr_sync_valid) update_entry(addr_sync_req);
      for (int i = 0; i < LSU_CNT; i++) begin
        if (sync_valid[i]) begin
          data_sync_cnt_q <= data_sync_cnt_q + 64'd1;
        end
        if (sync_valid[i]) update_entry(sync_req[i]);
      end
      if (free_i.valid && free_i.consume) begin
        free_cnt_q <= free_cnt_q + 64'd1;
        st <= st + 1;
      end
    end else begin
      // register
      if (regist_i.valid && regist_i.accept) begin
        regist_cnt_q <= regist_cnt_q + 64'd1;
        entries[lsq_idx_t'(ed)].ls_type <= regist_req.instr.ls_type;
        entries[lsq_idx_t'(ed)].size <= regist_req.instr.size;
        entries[lsq_idx_t'(ed)].strobe <= '0;
        entries[lsq_idx_t'(ed)].addr_sync <= 1'b0;
        entries[lsq_idx_t'(ed)].data_sync <= 1'b0;
        entries[lsq_idx_t'(ed)].rob_idx <= regist_req.rob_idx;
        ed <= ed + 1;
      end
      // update addr & data
      if (addr_sync_valid) begin
        addr_sync_cnt_q <= addr_sync_cnt_q + 64'd1;
        update_entry(addr_sync_req);
      end
      for (int i = 0; i < LSU_CNT; i++) begin
        if (sync_valid[i]) begin
          data_sync_cnt_q <= data_sync_cnt_q + 64'd1;
          update_entry(sync_req[i]);
        end
      end
      // retire
      if (free_i.valid && free_i.consume) begin
        free_cnt_q <= free_cnt_q + 64'd1;
        st <= st + 1;
      end
    end

    if (!rst_i) begin
      for (int i = 0; i < LSU_CNT; i++) begin
        if (fwd_valid[i] && fwd_done[i]) begin
          fwd_req_cnt_q <= fwd_req_cnt_q + 64'd1;
          if (fwd_resp[i].hit) begin
            fwd_hit_cnt_q <= fwd_hit_cnt_q + 64'd1;
          end
        end
      end
    end
  end

  always_comb begin : forward_driver
    for (int i = 0; i < LSU_CNT; i++) begin
      fwd_done[i] = 1'b0;
      fwd_resp[i] = '0;
      if (fwd_valid[i]) begin
        fwd_done[i] = forward_valid(fwd_req[i]);
        fwd_resp[i] = forward_data(fwd_req[i]);
      end
    end
  end

  always_comb begin : issue_status_driver
    for (int i = 0; i < LSQ_SIZE; i++) begin
      issue_status[i] = '{
          addr_ready: entry_live(lsq_idx_t'(i)) && entries[i].addr_sync,
          possible_hazard: possible_hazard(lsq_idx_t'(i))
      };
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
    core_backend_pkg::lsq_ptr_t count;
    logic seen_entry;
    count = ed - st;
    seen_entry  = 1'b0;
    older_entry = 1'b0;

    for (int i = 0; i < LSQ_SIZE; i++) begin
      lsq_idx_t idx;
      if (core_backend_pkg::lsq_ptr_t'(i) >= count) break;
      idx = lsq_idx_t'(st + (LSQ_LOG_SIZE + 1)'(i));
      if (idx == req_idx) return seen_entry || entry_idx == idx;
      if (idx == entry_idx) seen_entry = 1'b1;
    end
  endfunction

  function automatic logic entry_live(input lsq_idx_t entry_idx);
    core_backend_pkg::lsq_ptr_t count;
    count = ed - st;
    entry_live = 1'b0;

    for (int i = 0; i < LSQ_SIZE; i++) begin
      if (core_backend_pkg::lsq_ptr_t'(i) < count &&
          lsq_idx_t'(st + (LSQ_LOG_SIZE + 1)'(i)) == entry_idx) begin
        entry_live = 1'b1;
      end
    end
  endfunction

  function automatic logic possible_hazard(input lsq_idx_t req_idx);
    core_backend_pkg::lsq_ptr_t count;
    common::strobe_t needed;
    common::strobe_t covered;
    possible_hazard = 1'b0;
    count = ed - st;
    needed = entries[req_idx].strobe;
    covered = '0;

    if (!entry_live(req_idx) || !entries[req_idx].addr_sync) begin
      return 1'b1;
    end

    if (entries[req_idx].ls_type != LS_LOAD) begin
      return 1'b0;
    end

    for (int i = 0; i < LSQ_SIZE; i++) begin
      lsq_idx_t idx;
      if (core_backend_pkg::lsq_ptr_t'(i) >= count) break;
      idx = lsq_idx_t'(st + (LSQ_LOG_SIZE + 1)'(i));
      if (idx == req_idx) break;

      if (entries[idx].ls_type == LS_STORE) begin
        if (!entries[idx].addr_sync) return 1'b1;
        if (same_word(entries[idx].addr, entries[req_idx].addr) &&
            |(entries[idx].strobe & needed)) begin
          if (!entries[idx].data_sync) return 1'b1;
          covered |= entries[idx].strobe & needed;
        end
      end
    end

    return covered != '0 && (covered & needed) != needed;
  endfunction

  function automatic logic forward_valid(input lsq_fwd_req_t req);
    core_backend_pkg::lsq_ptr_t count;
    common::strobe_t needed;
    common::strobe_t covered;

    count   = ed - st;
    needed  = req_strobe(req);
    covered = '0;

    for (int i = 0; i < LSQ_SIZE; i++) begin
      lsq_idx_t idx;
      if (core_backend_pkg::lsq_ptr_t'(i) >= count) break;
      idx = lsq_idx_t'(st + (LSQ_LOG_SIZE + 1)'(i));
      if (idx == req.idx) break;

      if (entries[idx].ls_type == LS_STORE) begin
        if (!entries[idx].addr_sync) return 1'b0;
        if (same_word(entries[idx].addr, req.addr) && |(entries[idx].strobe & needed)) begin
          if (!entries[idx].data_sync) return 1'b0;
          covered |= entries[idx].strobe & needed;
        end
      end
    end

    return covered == '0 || (covered & needed) == needed;
  endfunction

  function automatic lsq_fwd_resp_t forward_data(input lsq_fwd_req_t req);
    core_backend_pkg::lsq_ptr_t count;
    common::strobe_t needed;
    common::word_t   data;
    common::word_t   mask;
    common::strobe_t covered;

    count = ed - st;
    needed  = req_strobe(req);
    data = '0;
    covered = '0;

    for (int i = 0; i < LSQ_SIZE; i++) begin
      lsq_idx_t idx;
      if (core_backend_pkg::lsq_ptr_t'(i) >= count) break;
      idx = lsq_idx_t'(st + (LSQ_LOG_SIZE + 1)'(i));
      if (idx == req.idx) break;

      if (entries[idx].ls_type == LS_STORE &&
          entries[idx].addr_sync &&
          entries[idx].data_sync &&
          same_word(
              entries[idx].addr, req.addr
          )) begin
        mask = strobe_mask(entries[idx].strobe & needed);
        data = (data & ~mask) | (entries[idx].data & mask);
        covered |= entries[idx].strobe & needed;
      end
    end

    return '{hit: (covered & needed) == needed, data: data};
  endfunction

  task automatic update_entry(input lsq_sync_req_t req);
    if (req.addr_sync) begin
      entries[req.entry_idx].addr <= req.addr;
      entries[req.entry_idx].strobe <= req.strobe;
      entries[req.entry_idx].addr_sync <= 1'b1;
    end
    if (req.data_sync) begin
      entries[req.entry_idx].data <= req.data;
      entries[req.entry_idx].data_sync <= 1'b1;
    end
  endtask

  /* Log */
  always_ff @(posedge clk_i) begin : log_driver
    core_log_pkg::perf_log("load_store_queue", $sformatf(
                           "regist=%0d free=%0d addr_sync=%0d data_sync=%0d fwd_req=%0d fwd_hit=%0d full=%0b head_valid=%0b head_match=%0b occupancy=%0d recover=%0b\n",
                           regist_cnt_q,
                           free_cnt_q,
                           addr_sync_cnt_q,
                           data_sync_cnt_q,
                           fwd_req_cnt_q,
                           fwd_hit_cnt_q,
                           full,
                           head_valid,
                           head_match,
                           ed - st,
                           recover_i.valid
                           ));
  end

endmodule

`endif
