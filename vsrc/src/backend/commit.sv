`ifndef BACKEND_COMMIT_SV
`define BACKEND_COMMIT_SV

`ifdef VERILATOR
`include "include/common.sv"
`include "include/core/core_conf_pkg.sv"
`include "include/core/core_common_pkg.sv"
`include "include/core/core_backend_pkg.sv"
`include "include/core/core_log_pkg.sv"

`include "src/backend/interface.sv"
`endif

module commit
(
    input logic clk, rst,
    // rob & lsq head
    rob_cmt.req rob_cmt_req_io,
    lsq_cmt.req lsq_cmt_req_io,
    // architecture register file
    crf_write.emit creg_wreq_o,
    // for store instructions
    dcache_wbus.req dcache_wreq_io,
    // free rat & prf
    rat_free.emit rat_free_o,
    prf_free.emit prf_free_o
);

  typedef struct packed {
    logic valid;
    common::addr_t addr;
    logic [core_conf_pkg::DCACHE_LINE_SIZE - 1 : 0] strobe;
    logic [core_conf_pkg::DCACHE_LINE_SIZE * 8 - 1 : 0] data;
  } store_req_t;

  store_req_t store_req_d, store_req_q;

`ifndef SYNTHESIS
  longint unsigned perf_commit_cnt;
  longint unsigned perf_commit_cycle_cnt;
  longint unsigned perf_no_commit_cnt;
  longint unsigned perf_head_incomplete_cnt;
  longint unsigned perf_head_spec_cnt;
  longint unsigned perf_store_wait_cnt;
`endif

  always_comb begin
    // default
    for (int i = 0; i < core_conf_pkg::ISSUE_WIDTH; i++) begin
      dcache_wreq_io.valid[i] = 1'b0;
      dcache_wreq_io.addr[i] = '0;
      dcache_wreq_io.strobe[i] = '0;
      dcache_wreq_io.data[i] = '0;
    end

    // normal dataflow
    if (store_req_q.valid) begin
      dcache_wreq_io.valid[0] = 1'b1;
      dcache_wreq_io.addr[0] = store_req_q.addr;
      dcache_wreq_io.strobe[0] = store_req_q.strobe;
      dcache_wreq_io.data[0] = store_req_q.data;
    end

    // control overwrite
  end

  always_comb begin
    core_common_pkg::issue_size_t cmt_cnt;
    core_common_pkg::issue_size_t ready_cnt;
    core_common_pkg::issue_size_t lsq_cmt_cnt;
    core_common_pkg::issue_size_t rat_free_cnt;
    int rat_free_idx;
    logic store_done[core_conf_pkg::ISSUE_WIDTH];
    logic latch_store;

    // default
    cmt_cnt = '0;
    ready_cnt = '0;
    lsq_cmt_cnt = '0;
    rat_free_cnt = '0;
    rat_free_idx = 0;
    store_done = '{default: 1'b0};
    store_req_d = store_req_q;
    latch_store = 1'b0;
    rob_cmt_req_io.cmt_cnt = '0;
    lsq_cmt_req_io.cmt_cnt = '0;
    rat_free_o.valid_cnt = '0;
    rat_free_o.addr = '{default: '0};
    prf_free_o.valid_cnt = '0;
    prf_free_o.addr = '{default: '0};
    for (int i = 0; i < core_conf_pkg::ISSUE_WIDTH; i++) begin
      creg_wreq_o.valid[i] = 1'b0;
      creg_wreq_o.rd[i] = rob_cmt_req_io.entries[i].creg_dst.rd;
      creg_wreq_o.data[i] = rob_cmt_req_io.entries[i].dst_data;
      dcache_wreq_io.ack[i] = 1'b0;
    end

    // normal dataflow
    if (store_req_q.valid && dcache_wreq_io.done[0]) begin
      store_done[0] = 1'b1;
      store_req_d = '0;
    end

    ready_cnt = get_ready_commit_cnt(
      rob_cmt_req_io.valid_cnt,
      rob_cmt_req_io.entries,
      lsq_cmt_req_io.valid_cnt
    );
    latch_store = !store_req_q.valid && get_head_store_commit_req(
      ready_cnt,
      rob_cmt_req_io.entries,
      lsq_cmt_req_io.valid_cnt,
      lsq_cmt_req_io.entries
    );
    if (latch_store) begin
      store_req_d = make_store_req(lsq_cmt_req_io.entries[0]);
    end

    cmt_cnt = get_commit_cnt(
      ready_cnt,
      rob_cmt_req_io.entries,
      lsq_cmt_req_io.entries,
      store_done
    );
    lsq_cmt_cnt = get_lsq_commit_cnt(cmt_cnt, rob_cmt_req_io.entries, lsq_cmt_req_io.valid_cnt);
    rob_cmt_req_io.cmt_cnt = cmt_cnt;
    lsq_cmt_req_io.cmt_cnt = lsq_cmt_cnt;

    for (int i = 0; i < core_conf_pkg::ISSUE_WIDTH; i++) begin
      creg_wreq_o.valid[i] = get_creg_commit(i, cmt_cnt, rob_cmt_req_io.entries);
      creg_wreq_o.rd[i] = rob_cmt_req_io.entries[i].creg_dst.rd;
      creg_wreq_o.data[i] = rob_cmt_req_io.entries[i].dst_data;
    end

    for (int i = 0; i < core_conf_pkg::ISSUE_WIDTH; i++) begin
      if (get_rat_free_commit(i, cmt_cnt, rob_cmt_req_io.entries)) begin
        rat_free_o.addr[rat_free_idx] = rob_cmt_req_io.entries[i].stale_preg_dst.rd;
        rat_free_cnt++;
        rat_free_idx++;
      end
    end
    rat_free_o.valid_cnt = rat_free_cnt;
    prf_free_o.valid_cnt = rat_free_cnt;
    prf_free_o.addr = rat_free_o.addr;

    dcache_wreq_io.ack[0] = store_req_q.valid && dcache_wreq_io.done[0];

    // control overwrite
  end

  always_ff @(posedge clk) begin
    if (rst) begin
      store_req_q <= '0;
    end else begin
      store_req_q <= store_req_d;
    end
  end

  function automatic core_common_pkg::issue_size_t get_ready_commit_cnt(
    input core_common_pkg::issue_size_t valid_cnt,
    input core_backend_pkg::rob_entry_t entries[core_conf_pkg::ISSUE_WIDTH],
    input core_common_pkg::issue_size_t lsq_valid_cnt
  );
    core_common_pkg::issue_size_t cnt;
    core_common_pkg::issue_size_t lsq_cnt;

    cnt = '0;
    lsq_cnt = '0;
    for (int i = 0; i < core_conf_pkg::ISSUE_WIDTH; i++) begin
      if (core_common_pkg::issue_size_t'(i) >= valid_cnt ||
          !entries[i].complete ||
          entries[i].instr_mask != '0) begin
        return cnt;
      end
      if (entries[i].is_ls) begin
        if (lsq_cnt >= lsq_valid_cnt) begin
          return cnt;
        end
        lsq_cnt++;
      end
      cnt++;
    end
    return cnt;
  endfunction

  function automatic core_common_pkg::issue_size_t get_commit_cnt(
    input core_common_pkg::issue_size_t ready_cnt,
    input core_backend_pkg::rob_entry_t rob_entries[core_conf_pkg::ISSUE_WIDTH],
    input core_backend_pkg::lsq_entry_t lsq_entries[core_conf_pkg::ISSUE_WIDTH],
    input logic store_done[core_conf_pkg::ISSUE_WIDTH]
  );
    core_common_pkg::issue_size_t cnt;
    core_common_pkg::issue_size_t lsq_cnt;

    cnt = '0;
    lsq_cnt = '0;
    for (int i = 0; i < core_conf_pkg::ISSUE_WIDTH; i++) begin
      int lsq_idx;

      if (core_common_pkg::issue_size_t'(i) >= ready_cnt) begin
        return cnt;
      end
      if (rob_entries[i].is_ls) begin
        lsq_idx = int'(lsq_cnt);
        if (lsq_entries[lsq_idx].ls_type == core_common_pkg::LS_STORE &&
            !store_done[lsq_idx]) begin
          return cnt;
        end
        lsq_cnt++;
      end
      cnt++;
    end
    return cnt;
  endfunction

  function automatic core_common_pkg::issue_size_t get_lsq_commit_cnt(
    input core_common_pkg::issue_size_t rob_cmt_cnt,
    input core_backend_pkg::rob_entry_t rob_entries[core_conf_pkg::ISSUE_WIDTH],
    input core_common_pkg::issue_size_t lsq_valid_cnt
  );
    core_common_pkg::issue_size_t cnt;

    cnt = '0;
    for (int i = 0; i < core_conf_pkg::ISSUE_WIDTH; i++) begin
      if (core_common_pkg::issue_size_t'(i) < rob_cmt_cnt && rob_entries[i].is_ls &&
          cnt < lsq_valid_cnt) begin
        cnt++;
      end
    end
    return cnt;
  endfunction

  function automatic logic get_creg_commit(
    input int idx,
    input core_common_pkg::issue_size_t cmt_cnt,
    input core_backend_pkg::rob_entry_t entries[core_conf_pkg::ISSUE_WIDTH]
  );
    return core_common_pkg::issue_size_t'(idx) < cmt_cnt && entries[idx].creg_dst.wen;
  endfunction

  function automatic logic get_rat_free_commit(
    input int idx,
    input core_common_pkg::issue_size_t cmt_cnt,
    input core_backend_pkg::rob_entry_t entries[core_conf_pkg::ISSUE_WIDTH]
  );
    return core_common_pkg::issue_size_t'(idx) < cmt_cnt && entries[idx].stale_preg_dst.wen;
  endfunction

  function automatic logic get_head_store_commit_req(
    input core_common_pkg::issue_size_t ready_cnt,
    input core_backend_pkg::rob_entry_t rob_entries[core_conf_pkg::ISSUE_WIDTH],
    input core_common_pkg::issue_size_t lsq_valid_cnt,
    input core_backend_pkg::lsq_entry_t lsq_entries[core_conf_pkg::ISSUE_WIDTH]
  );
    return ready_cnt != '0 &&
        lsq_valid_cnt != '0 &&
        rob_entries[0].is_ls &&
        lsq_entries[0].ls_type == core_common_pkg::LS_STORE;
  endfunction

  function automatic store_req_t make_store_req(input core_backend_pkg::lsq_entry_t entry);
    return '{
      valid: 1'b1,
      addr: entry.addr,
      strobe: entry.strobe,
      data: entry.data
    };
  endfunction

  function automatic logic get_head_store_wait(
    input core_backend_pkg::rob_entry_t rob_entries[core_conf_pkg::ISSUE_WIDTH],
    input core_backend_pkg::lsq_entry_t lsq_entries[core_conf_pkg::ISSUE_WIDTH],
    input logic store_done[core_conf_pkg::ISSUE_WIDTH]
  );
    return rob_entries[0].complete &&
        rob_entries[0].instr_mask == '0 &&
        rob_entries[0].is_ls &&
        lsq_entries[0].ls_type == core_common_pkg::LS_STORE &&
        !store_done[0];
  endfunction

`ifndef SYNTHESIS
  always_ff @(posedge clk) begin
    logic store_done[core_conf_pkg::ISSUE_WIDTH];

    store_done = '{default: 1'b0};
    store_done[0] = store_req_q.valid && dcache_wreq_io.done[0];

    if (rst) begin
      perf_commit_cnt <= '0;
      perf_commit_cycle_cnt <= '0;
      perf_no_commit_cnt <= '0;
      perf_head_incomplete_cnt <= '0;
      perf_head_spec_cnt <= '0;
      perf_store_wait_cnt <= '0;
    end else begin
      perf_commit_cnt <= perf_commit_cnt + longint'(rob_cmt_req_io.cmt_cnt);
      perf_commit_cycle_cnt <= perf_commit_cycle_cnt + longint'(rob_cmt_req_io.cmt_cnt != '0);
      perf_no_commit_cnt <= perf_no_commit_cnt +
          longint'(rob_cmt_req_io.valid_cnt != '0 && rob_cmt_req_io.cmt_cnt == '0);
      perf_head_incomplete_cnt <= perf_head_incomplete_cnt +
          longint'(rob_cmt_req_io.valid_cnt != '0 &&
              rob_cmt_req_io.cmt_cnt == '0 &&
              !rob_cmt_req_io.entries[0].complete);
      perf_head_spec_cnt <= perf_head_spec_cnt +
          longint'(rob_cmt_req_io.valid_cnt != '0 &&
              rob_cmt_req_io.cmt_cnt == '0 &&
              rob_cmt_req_io.entries[0].complete &&
              rob_cmt_req_io.entries[0].instr_mask != '0);
      perf_store_wait_cnt <= perf_store_wait_cnt +
          longint'(rob_cmt_req_io.valid_cnt != '0 &&
              rob_cmt_req_io.cmt_cnt == '0 &&
              get_head_store_wait(rob_cmt_req_io.entries, lsq_cmt_req_io.entries, store_done));
    end
  end
`endif

  always_ff @(posedge clk) begin
    if (!rst) begin
      core_log_pkg::perf_log(
        $sformatf("%m"),
        $sformatf(
          "committed=%0d commit_cycles=%0d no_commit=%0d head_incomplete=%0d head_spec=%0d store_wait=%0d rob_valid=%0d rob_cmt=%0d lsq_valid=%0d lsq_cmt=%0d creg0=%0b rat_free=%0d store0=%0b store_pending=%0b\n",
`ifndef SYNTHESIS
          perf_commit_cnt,
          perf_commit_cycle_cnt,
          perf_no_commit_cnt,
          perf_head_incomplete_cnt,
          perf_head_spec_cnt,
          perf_store_wait_cnt,
`else
          0, 0, 0, 0, 0, 0,
`endif
          rob_cmt_req_io.valid_cnt,
          rob_cmt_req_io.cmt_cnt,
          lsq_cmt_req_io.valid_cnt,
          lsq_cmt_req_io.cmt_cnt,
          creg_wreq_o.valid[0],
          rat_free_o.valid_cnt,
          dcache_wreq_io.valid[0],
          store_req_q.valid
        )
      );
      core_log_pkg::file_log(
        "commit",
        $sformatf(
          "rob_valid=%0d rob_cmt=%0d rob0=%0d pc0=%016h instr0=%08h lsq_valid=%0d lsq_cmt=%0d creg0=%0b rd0=%0d data0=%016h rat_free=%0d store0=%0b store_done0=%0b store_pending=%0b\n",
          rob_cmt_req_io.valid_cnt,
          rob_cmt_req_io.cmt_cnt,
          rob_cmt_req_io.entries[0].idx,
          rob_cmt_req_io.entries[0].pc,
          rob_cmt_req_io.entries[0].instr_word,
          lsq_cmt_req_io.valid_cnt,
          lsq_cmt_req_io.cmt_cnt,
          creg_wreq_o.valid[0],
          creg_wreq_o.rd[0],
          creg_wreq_o.data[0],
          rat_free_o.valid_cnt,
          dcache_wreq_io.valid[0],
          dcache_wreq_io.done[0],
          store_req_q.valid
        )
      );
    end
  end

endmodule

`endif
