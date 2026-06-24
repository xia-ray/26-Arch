`ifndef FRONTEND_PC_SV
`define FRONTEND_PC_SV

`ifdef VERILATOR
`include "include/common.sv"
`include "include/core/core_conf_pkg.sv"
`include "include/core/core_common_pkg.sv"
`include "include/core/core_frontend_pkg.sv"
`include "include/core/core_log_pkg.sv"

`include "src/frontend/interface.sv"
`endif

module pc
  import common::addr_t;
  import core_conf_pkg::ISSUE_LOG_WIDTH;
  import core_conf_pkg::ISSUE_WIDTH;
(
    input logic       clk, rst,
    br_pred.req       br_pred_req_io,
    pc_if_reg.src     pc_if_reg_src_o
);

typedef logic[ISSUE_LOG_WIDTH : 0] wide_issue_idx_t;
typedef core_common_pkg::pred_info_t pred_info_batch_t[ISSUE_WIDTH];

addr_t st_pc_q, st_pc_d;
addr_t pc_base_d;
logic[ISSUE_WIDTH - 1 : 0] mask_d;
logic valid_d;
pred_info_batch_t pred_info_d;

`ifndef SYNTHESIS
longint unsigned perf_packet_cnt;
longint unsigned perf_lane_cnt;
longint unsigned perf_flush_cnt;
longint unsigned perf_tail_branch_cnt;
longint unsigned perf_tail_taken_cnt;
longint unsigned perf_align_trunc_cnt;
`endif

assign br_pred_req_io.st_pc = pc_if_reg_src_o.flush ? pc_if_reg_src_o.flush_info.pc : st_pc_q;

/* Combination Block for the Register Values Next Cycle */
always_comb begin
  addr_t packet_st_pc;
  addr_t next_pc_base;
  logic[ISSUE_LOG_WIDTH - 1 : 0] base_idx;
  logic[ISSUE_LOG_WIDTH - 1 : 0] tail_idx;
  logic[ISSUE_LOG_WIDTH - 1 : 0] packet_tail_idx;
  logic pred_tail_fits;

  st_pc_d = st_pc_q;
  pc_base_d = pc_if_reg_src_o.pc_base;
  mask_d    = pc_if_reg_src_o.mask;
  valid_d   = pc_if_reg_src_o.valid;
  pred_info_d = pc_if_reg_src_o.pred_info;
  packet_st_pc = br_pred_req_io.st_pc;
  next_pc_base = pc_if_reg_src_o.pc_base;
  base_idx = '0;
  tail_idx = br_pred_req_io.tail_idx;
  packet_tail_idx = '0;
  pred_tail_fits = 1'b0;

  if (pc_if_reg_src_o.valid && pc_if_reg_src_o.consume) begin
    next_pc_base = align_pc_base(packet_st_pc);
    base_idx = get_base_idx(packet_st_pc);
    packet_tail_idx = get_tail_idx(packet_st_pc, tail_idx);
    pred_tail_fits = get_tail_fits(packet_st_pc, tail_idx);

    pc_base_d = next_pc_base;
    mask_d    = get_mask(base_idx, packet_tail_idx);
    st_pc_d   = get_next_start_pc(
        next_pc_base,
        packet_tail_idx,
        pred_tail_fits,
        br_pred_req_io.next_st
    );
    valid_d   = 1'b1;
    for (int i = 0; i < ISSUE_WIDTH; i++) begin
      pred_info_d[i] = '{
        predicted_taken: 1'b0,
        predicted_target: next_pc_base + (addr_t'(i) + addr_t'(1)) * addr_t'(4)
      };
    end
    if (pred_tail_fits && br_pred_req_io.tail_pc_br && br_pred_req_io.tail_pc_br_taken) begin
      pred_info_d[packet_tail_idx] = '{
        predicted_taken: 1'b1,
        predicted_target: br_pred_req_io.next_st
      };
    end
  end

  if (pc_if_reg_src_o.flush) begin
    packet_st_pc = pc_if_reg_src_o.flush_info.pc;
    tail_idx = br_pred_req_io.tail_idx;
    next_pc_base = align_pc_base(packet_st_pc);
    base_idx = get_base_idx(packet_st_pc);
    packet_tail_idx = get_tail_idx(packet_st_pc, tail_idx);
    pred_tail_fits = get_tail_fits(packet_st_pc, tail_idx);

    pc_base_d   = next_pc_base;
    mask_d      = get_mask(base_idx, packet_tail_idx);
    st_pc_d     = get_next_start_pc(
        next_pc_base,
        packet_tail_idx,
        pred_tail_fits,
        br_pred_req_io.next_st
    );
    valid_d     = 1'b1;
    for (int i = 0; i < ISSUE_WIDTH; i++) begin
      pred_info_d[i] = '{
        predicted_taken: 1'b0,
        predicted_target: pc_base_d + (addr_t'(i) + addr_t'(1)) * addr_t'(4)
      };
    end
    if (pred_tail_fits && br_pred_req_io.tail_pc_br && br_pred_req_io.tail_pc_br_taken) begin
      pred_info_d[packet_tail_idx] = '{
        predicted_taken: 1'b1,
        predicted_target: br_pred_req_io.next_st
      };
    end
  end
end

/* FF Block to Drive the Register */
always_ff @(posedge clk) begin
  if (rst) begin
    st_pc_q                 <= get_after_tail_pc(align_pc_base(common::PCINIT),
                                                get_full_tail_idx());
    pc_if_reg_src_o.valid   <= 1'b1;
    pc_if_reg_src_o.pc_base <= align_pc_base(common::PCINIT);
    pc_if_reg_src_o.mask    <= get_mask(get_base_idx(common::PCINIT),
                                        get_full_tail_idx());
    for (int i = 0; i < ISSUE_WIDTH; i++) begin
      pc_if_reg_src_o.pred_info[i] <= '{
        predicted_taken: 1'b0,
        predicted_target: align_pc_base(common::PCINIT) +
            (addr_t'(i) + addr_t'(1)) * addr_t'(4)
      };
    end
  end else begin
    st_pc_q                 <= st_pc_d;
    pc_if_reg_src_o.valid   <= valid_d;
    pc_if_reg_src_o.pc_base <= pc_base_d;
    pc_if_reg_src_o.mask    <= mask_d;
    pc_if_reg_src_o.pred_info <= pred_info_d;
  end
end

`ifndef SYNTHESIS
always_ff @(posedge clk) begin
  logic tail_fits;

  tail_fits = get_tail_fits(br_pred_req_io.st_pc, br_pred_req_io.tail_idx);
  if (rst) begin
    perf_packet_cnt <= '0;
    perf_lane_cnt <= '0;
    perf_flush_cnt <= '0;
    perf_tail_branch_cnt <= '0;
    perf_tail_taken_cnt <= '0;
    perf_align_trunc_cnt <= '0;
  end else begin
    if (pc_if_reg_src_o.flush || (pc_if_reg_src_o.valid && pc_if_reg_src_o.consume)) begin
      perf_packet_cnt <= perf_packet_cnt + 1;
      perf_lane_cnt <= perf_lane_cnt + longint'($countones(mask_d));
      perf_flush_cnt <= perf_flush_cnt + longint'(pc_if_reg_src_o.flush);
      perf_tail_branch_cnt <= perf_tail_branch_cnt +
          longint'(tail_fits && br_pred_req_io.tail_pc_br);
      perf_tail_taken_cnt <= perf_tail_taken_cnt +
          longint'(tail_fits && br_pred_req_io.tail_pc_br && br_pred_req_io.tail_pc_br_taken);
      perf_align_trunc_cnt <= perf_align_trunc_cnt + longint'(!tail_fits);
    end
  end
end
`endif

/* Function */
function automatic logic[ISSUE_WIDTH - 1 : 0] get_mask(
  input logic[ISSUE_LOG_WIDTH - 1 : 0] head_idx,
  input logic[ISSUE_LOG_WIDTH - 1 : 0] tail_idx
);
  logic[ISSUE_WIDTH - 1 : 0] mask;
  for (int i = 0; i < ISSUE_WIDTH; i++) begin
    mask[i] = ISSUE_LOG_WIDTH'(i) >= head_idx &&
              ISSUE_LOG_WIDTH'(i) <= tail_idx;
  end
  return mask;
endfunction

function automatic logic[ISSUE_LOG_WIDTH - 1 : 0] get_full_tail_idx();
  return '1;
endfunction

function automatic logic[ISSUE_LOG_WIDTH - 1 : 0] get_base_idx(
  input addr_t pc
);
  return pc[ISSUE_LOG_WIDTH + 1 : 2];
endfunction

function automatic logic[ISSUE_LOG_WIDTH - 1 : 0] get_tail_idx(
  input addr_t pc,
  input logic[ISSUE_LOG_WIDTH - 1 : 0] pred_tail_idx
);
  wide_issue_idx_t tail_idx;
  logic[ISSUE_LOG_WIDTH - 1 : 0] base_idx;
  logic[ISSUE_LOG_WIDTH - 1 : 0] full_tail_idx;

  base_idx = get_base_idx(pc);
  full_tail_idx = get_full_tail_idx();
  tail_idx = wide_issue_idx_t'(base_idx) + wide_issue_idx_t'(pred_tail_idx);
  if (tail_idx[ISSUE_LOG_WIDTH]) begin
    return full_tail_idx;
  end
  return tail_idx[ISSUE_LOG_WIDTH - 1 : 0];
endfunction

function automatic logic get_tail_fits(
  input addr_t pc,
  input logic[ISSUE_LOG_WIDTH - 1 : 0] pred_tail_idx
);
  wide_issue_idx_t tail_idx;

  tail_idx = wide_issue_idx_t'(get_base_idx(pc)) + wide_issue_idx_t'(pred_tail_idx);
  return !tail_idx[ISSUE_LOG_WIDTH];
endfunction

function automatic addr_t align_pc_base(input addr_t pc);
  logic[ISSUE_LOG_WIDTH - 1 : 0] base_idx;

  base_idx = get_base_idx(pc);
  return pc - addr_t'(base_idx) * addr_t'(4);
endfunction

function automatic addr_t get_after_tail_pc(
  input addr_t pc_base,
  input logic[ISSUE_LOG_WIDTH - 1 : 0] tail_idx
);
  return pc_base + (addr_t'(tail_idx) + addr_t'(1)) * addr_t'(4);
endfunction

function automatic addr_t get_next_start_pc(
  input addr_t pc_base,
  input logic[ISSUE_LOG_WIDTH - 1 : 0] tail_idx,
  input logic pred_tail_fits,
  input addr_t pred_next_st
);
  return pred_tail_fits ? pred_next_st : get_after_tail_pc(pc_base, tail_idx);
endfunction

always_ff @(posedge clk) begin
  if (!rst) begin
    core_log_pkg::file_log(
      "pc",
      $sformatf(
        "st_pc=%016h st_pc_d=%016h req_st=%016h pred_next_st=%016h tail_idx=%0d tail_br=%0b tail_taken=%0b pc_base=%016h mask=%b valid=%0b consume=%0b flush=%0b flush_pc=%016h\n",
        st_pc_q,
        st_pc_d,
        br_pred_req_io.st_pc,
        br_pred_req_io.next_st,
        br_pred_req_io.tail_idx,
        br_pred_req_io.tail_pc_br,
        br_pred_req_io.tail_pc_br_taken,
        pc_base_d,
        mask_d,
        valid_d,
        pc_if_reg_src_o.consume,
        pc_if_reg_src_o.flush,
        pc_if_reg_src_o.flush_info.pc
      )
    );
    core_log_pkg::perf_log(
      $sformatf("%m"),
      $sformatf(
        "packets=%0d lanes=%0d flushes=%0d tail_branches=%0d tail_taken=%0d align_trunc=%0d valid_cnt=%0d consume=%0b flush=%0b tail_br=%0b tail_taken=%0b\n",
`ifndef SYNTHESIS
        perf_packet_cnt,
        perf_lane_cnt,
        perf_flush_cnt,
        perf_tail_branch_cnt,
        perf_tail_taken_cnt,
        perf_align_trunc_cnt,
`else
        0, 0, 0, 0, 0, 0,
`endif
        pc_if_reg_src_o.valid ? $countones(pc_if_reg_src_o.mask) : 0,
        pc_if_reg_src_o.consume,
        pc_if_reg_src_o.flush,
        br_pred_req_io.tail_pc_br,
        br_pred_req_io.tail_pc_br_taken
      )
    );
  end
end

endmodule

`endif
