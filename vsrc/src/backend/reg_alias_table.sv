`ifndef BACKEND_REG_ALIAS_TABLE_SV
`define BACKEND_REG_ALIAS_TABLE_SV

`ifdef VERILATOR
`include "include/common.sv"
`include "include/core/core_conf_pkg.sv"
`include "include/core/core_common_pkg.sv"
`include "include/core/core_backend_pkg.sv"
`include "include/core/core_log_pkg.sv"

`include "src/backend/interface.sv"
`endif

module reg_alias_table
  import core_backend_pkg::preg_addr_t;
  import core_backend_pkg::rat_state_t;
(
    input logic clk,
    input logic rst,
    // dispatch
    rat_dispatch.resp dispatch_i,
    prf_alloc.emit prf_alloc_o,
    // from commit
    rat_free.receive free_preg_dst_i,
    // for snapshot
    output rat_state_t state_o,
    // recover
    rat_recover.receive recover_i
);

  localparam int CREG_SIZE = core_backend_pkg::CREG_SIZE;
  localparam int FREE_LIST_SIZE = core_backend_pkg::FREE_LIST_SIZE;
  localparam int FREE_LIST_CNT_WIDTH = core_backend_pkg::FREE_LIST_CNT_WIDTH;
  localparam int FREE_LIST_IDX_WIDTH = core_backend_pkg::FREE_LIST_IDX_WIDTH;
  localparam int FREE_LIST_STORAGE_SIZE = core_backend_pkg::FREE_LIST_STORAGE_SIZE;

  typedef preg_addr_t rat_map_t[CREG_SIZE - 1 : 0];
  typedef preg_addr_t free_list_t[FREE_LIST_STORAGE_SIZE - 1 : 0];
  typedef logic [FREE_LIST_CNT_WIDTH - 1 : 0] free_list_ptr_t;
  typedef logic [FREE_LIST_CNT_WIDTH - 1 : 0] free_list_count_t;
  typedef logic [FREE_LIST_IDX_WIDTH - 1 : 0] free_list_idx_t;
  typedef logic [core_conf_pkg::ISSUE_LOG_WIDTH - 1 : 0] issue_array_idx_t;

  rat_map_t rat_d, rat_q;
  free_list_t free_list_d, free_list_q;
  free_list_ptr_t free_head_d, free_head_q;
  free_list_ptr_t free_tail_d, free_tail_q;

  assign state_o = '{
    rat: rat_d,
    free_list: free_list_d,
    free_head: free_head_d,
    free_tail: free_tail_d
  };
  assign dispatch_i.free_cnt = get_free_issue_cnt(get_free_count(free_head_q, free_tail_q));

  always_comb begin
    rat_map_t rename_rat;
    free_list_ptr_t rename_head;

    // default
    rename_rat = rat_q;
    rename_head = free_head_q;
    dispatch_i.preg_path = '{default: '0};
    dispatch_i.stale_reg = '{default: '0};

    // normal dataflow
    for (int i = 0; i < core_conf_pkg::ISSUE_WIDTH; i++) begin
      if (core_common_pkg::issue_size_t'(i) < dispatch_i.valid_cnt) begin
        dispatch_i.preg_path[i].src.rs1 = rename_rat[dispatch_i.creg_path[i].src.rs1];
        dispatch_i.preg_path[i].src.rs2 = rename_rat[dispatch_i.creg_path[i].src.rs2];
        dispatch_i.preg_path[i].src.use_rs2 = dispatch_i.creg_path[i].src.use_rs2;
        dispatch_i.preg_path[i].src.imm = dispatch_i.creg_path[i].src.imm;
        dispatch_i.preg_path[i].dst.wen =
            dispatch_i.creg_path[i].dst.wen && dispatch_i.creg_path[i].dst.rd != '0;
        dispatch_i.stale_reg[i] = get_stale_reg(dispatch_i.creg_path[i], rename_rat);
        if (dispatch_i.preg_path[i].dst.wen) begin
          dispatch_i.preg_path[i].dst.rd = free_list_q[get_free_idx(rename_head)];
          rename_rat[dispatch_i.creg_path[i].dst.rd] = dispatch_i.preg_path[i].dst.rd;
          rename_head++;
        end
      end
    end

    // control overwrite
  end

  always_comb begin
    core_common_pkg::issue_size_t alloc_cnt;
    issue_array_idx_t alloc_idx;

    // default
    rat_d = rat_q;
    free_list_d = free_list_q;
    free_head_d = free_head_q;
    free_tail_d = free_tail_q;
    alloc_cnt = '0;
    alloc_idx = '0;
    prf_alloc_o.valid_cnt = '0;
    prf_alloc_o.rd = '{default: '0};

    // normal dataflow
    for (int i = 0; i < core_conf_pkg::ISSUE_WIDTH; i++) begin
      if (core_common_pkg::issue_size_t'(i) < free_preg_dst_i.valid_cnt) begin
        free_list_d[get_free_idx(free_tail_d)] = free_preg_dst_i.addr[i];
        free_tail_d++;
      end
    end

    for (int i = 0; i < core_conf_pkg::ISSUE_WIDTH; i++) begin
      if (core_common_pkg::issue_size_t'(i) < dispatch_i.valid_cnt &&
          dispatch_i.preg_path[i].dst.wen) begin
        alloc_idx = alloc_cnt[core_conf_pkg::ISSUE_LOG_WIDTH - 1 : 0];
        rat_d[dispatch_i.creg_path[i].dst.rd] = dispatch_i.preg_path[i].dst.rd;
        free_head_d++;
        prf_alloc_o.rd[alloc_idx] = dispatch_i.preg_path[i].dst.rd;
        alloc_cnt++;
      end
    end
    prf_alloc_o.valid_cnt = alloc_cnt;

    // control overwrite
    if (recover_i.valid) begin
      rat_d = recover_i.rat_state.rat;
      free_head_d = recover_i.rat_state.free_head;
      prf_alloc_o.valid_cnt = '0;
      prf_alloc_o.rd = '{default: '0};
    end
  end

  always_ff @(posedge clk) begin
    if (rst) begin
      rat_q <= get_reset_rat();
      free_list_q <= get_reset_free_list();
      free_head_q <= '0;
      free_tail_q <= free_list_ptr_t'(FREE_LIST_SIZE);
    end else begin
      rat_q <= rat_d;
      free_list_q <= free_list_d;
      free_head_q <= free_head_d;
      free_tail_q <= free_tail_d;
    end
  end

  function automatic free_list_count_t get_free_count(
    input free_list_ptr_t free_head,
    input free_list_ptr_t free_tail
  );
    return free_list_count_t'(free_tail - free_head);
  endfunction

  function automatic free_list_idx_t get_free_idx(input free_list_ptr_t ptr);
    return free_list_idx_t'(ptr);
  endfunction

  function automatic core_common_pkg::issue_size_t get_free_issue_cnt(
    input free_list_count_t free_count
  );
    if (free_count < free_list_count_t'(core_conf_pkg::ISSUE_WIDTH)) begin
      return core_common_pkg::issue_size_t'(free_count);
    end
    return core_common_pkg::issue_size_t'(core_conf_pkg::ISSUE_WIDTH);
  endfunction

  function automatic core_backend_pkg::preg_dst_t get_stale_reg(
    input core_common_pkg::creg_path_t creg_path,
    input rat_map_t rat
  );
    return '{
      wen: creg_path.dst.wen && creg_path.dst.rd != '0,
      rd: rat[creg_path.dst.rd]
    };
  endfunction

  function automatic rat_map_t get_reset_rat();
    rat_map_t rat;

    rat = '{default: '0};
    for (int i = 0; i < core_backend_pkg::CREG_SIZE; i++) begin
      rat[i] = core_backend_pkg::preg_addr_t'(i);
    end
    return rat;
  endfunction

  function automatic free_list_t get_reset_free_list();
    free_list_t free_list;

    free_list = '{default: '0};
    for (int i = 0; i < core_backend_pkg::FREE_LIST_SIZE; i++) begin
      free_list[i] = core_backend_pkg::preg_addr_t'(i + core_backend_pkg::CREG_SIZE);
    end
    return free_list;
  endfunction

  always_ff @(posedge clk) begin
    if (!rst) begin
      core_log_pkg::perf_log(
        $sformatf("%m"),
        $sformatf(
          "dispatch_cnt=%0d alloc_cnt=%0d free_cnt=%0d free_available=%0d recover=%0b\n",
          dispatch_i.valid_cnt,
          prf_alloc_o.valid_cnt,
          free_preg_dst_i.valid_cnt,
          dispatch_i.free_cnt,
          recover_i.valid
        )
      );
      core_log_pkg::file_log(
        "reg_alias_table",
        $sformatf(
          "dispatch_cnt=%0d dispatch_free=%0d alloc_cnt=%0d free_cnt=%0d free_head=%0d free_tail=%0d recover=%0b\n",
          dispatch_i.valid_cnt,
          dispatch_i.free_cnt,
          prf_alloc_o.valid_cnt,
          free_preg_dst_i.valid_cnt,
          free_head_q,
          free_tail_q,
          recover_i.valid
        )
      );
    end
  end

endmodule

`endif
