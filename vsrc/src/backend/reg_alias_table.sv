`ifndef BACKEND_REG_ALIAS_TABLE_SV
`define BACKEND_REG_ALIAS_TABLE_SV

`include "include/common.sv"
`include "include/core/core_conf_pkg.sv"
`include "include/core/core_common_pkg.sv"
`include "include/core/core_backend_pkg.sv"

`include "src/backend/interface.sv"

module reg_alias_table
  import core_backend_pkg::preg_addr_t;
  import core_backend_pkg::rat_state_t;
(
    input logic clk_i,
    input logic rst_i,
    rat_dispatch.resp dispatch_i,
    rat_free.receive free_preg_dst_i,
    output rat_state_t state_o,
    rat_recover.receive recover_i
);

  localparam int CREG_SIZE = core_backend_pkg::CREG_SIZE;
  localparam int FREE_LIST_SIZE = core_backend_pkg::FREE_LIST_SIZE;
  localparam int FREE_LIST_CNT_WIDTH = core_backend_pkg::FREE_LIST_CNT_WIDTH;
  localparam int FREE_LIST_IDX_WIDTH = core_backend_pkg::FREE_LIST_IDX_WIDTH;

  typedef preg_addr_t rat_map_t[CREG_SIZE - 1 : 0];
  typedef preg_addr_t free_list_t[FREE_LIST_SIZE - 1 : 0];
  typedef logic [FREE_LIST_CNT_WIDTH - 1 : 0] free_list_ptr_t;
  typedef logic [FREE_LIST_CNT_WIDTH - 1 : 0] free_list_count_t;
  typedef logic [FREE_LIST_IDX_WIDTH - 1 : 0] free_list_idx_t;

  rat_map_t rat_d, rat_q;
  free_list_t free_list_d, free_list_q;
  free_list_ptr_t free_head_d, free_head_q;
  free_list_ptr_t free_tail_d, free_tail_q;

  assign state_o = '{
    rat: rat_q,
    free_list: free_list_q,
    free_head: free_head_q,
    free_tail: free_tail_q
  };
  assign dispatch_i.full = get_dispatch_full(
    dispatch_i.valid,
    dispatch_i.creg_path,
    get_free_count(free_head_q, free_tail_q)
  );
  assign dispatch_i.preg_path = get_preg_path(
    dispatch_i.creg_path,
    rat_q,
    free_list_q,
    free_head_q
  );
  assign dispatch_i.stale_reg = get_stale_reg(dispatch_i.creg_path, rat_q);

  always_comb begin
    // default
    rat_d = rat_q;
    free_list_d = free_list_q;
    free_head_d = free_head_q;
    free_tail_d = free_tail_q;

    // normal dataflow
    for (int i = 0; i < core_conf_pkg::ISSUE_WIDTH; i++) begin
      if (core_common_pkg::issue_size_t'(i) < free_preg_dst_i.valid_cnt) begin
        free_list_d[get_free_idx(free_tail_d)] = free_preg_dst_i.addr[i];
        free_tail_d++;
      end
    end

    if (dispatch_i.valid && !dispatch_i.full && dispatch_i.creg_path.dst.wen &&
        dispatch_i.creg_path.dst.rd != '0) begin
      rat_d[dispatch_i.creg_path.dst.rd] = free_list_q[get_free_idx(free_head_q)];
      free_head_d = free_head_q + 1'b1;
    end

    // control overwrite
    if (recover_i.valid) begin
      rat_d = recover_i.rat_state.rat;
      free_list_d = recover_i.rat_state.free_list;
      free_head_d = recover_i.rat_state.free_head;
      free_tail_d = recover_i.rat_state.free_tail;
    end
  end

  always_ff @(posedge clk_i) begin
    if (rst_i) begin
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

  function automatic logic get_dispatch_full(
    input logic valid,
    input core_common_pkg::creg_path_t creg_path,
    input free_list_count_t free_count
  );
    return valid && creg_path.dst.wen && creg_path.dst.rd != '0 && free_count == '0;
  endfunction

  function automatic core_backend_pkg::preg_path_t get_preg_path(
    input core_common_pkg::creg_path_t creg_path,
    input rat_map_t rat,
    input free_list_t free_list,
    input free_list_ptr_t free_head
  );
    core_backend_pkg::preg_path_t out;

    out.src.rs1 = rat[creg_path.src.rs1];
    out.src.rs2 = rat[creg_path.src.rs2];
    out.src.use_rs2 = creg_path.src.use_rs2;
    out.src.imm = creg_path.src.imm;
    out.dst.wen = creg_path.dst.wen && creg_path.dst.rd != '0;
    out.dst.rd = out.dst.wen ? free_list[get_free_idx(free_head)] : '0;
    return out;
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

endmodule

`endif
