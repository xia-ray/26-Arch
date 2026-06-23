`ifndef FRONTEND_PC_SV
`define FRONTEND_PC_SV

`include "include/common.sv"
`include "include/core/core_conf_pkg.sv"
`include "include/core/core_common_pkg.sv"
`include "include/core/core_frontend_pkg.sv"
`include "include/core/core_log_pkg.sv"

`include "src/frontend/interface.sv"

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

addr_t curr_pc_q, curr_pc_d;
addr_t pc_base_d;
logic[ISSUE_WIDTH - 1 : 0] mask_d;
logic valid_d;
pred_info_batch_t pred_info_d;

assign br_pred_req_io.curr_pc = curr_pc_q;
assign br_pred_req_io.rd_pc = pc_if_reg_src_o.flush_info.pc;
assign br_pred_req_io.use_rd = pc_if_reg_src_o.flush;

/* Combination Block for the Register Values Next Cycle */
always_comb begin
  addr_t next_pc;
  addr_t next_pc_base;
  logic[ISSUE_LOG_WIDTH - 1 : 0] base_idx;
  logic[ISSUE_LOG_WIDTH - 1 : 0] tail_idx;
  logic[ISSUE_LOG_WIDTH - 1 : 0] packet_tail_idx;
  logic pred_tail_fits;

  curr_pc_d = curr_pc_q;
  pc_base_d = pc_if_reg_src_o.pc_base;
  mask_d    = pc_if_reg_src_o.mask;
  valid_d   = pc_if_reg_src_o.valid;
  pred_info_d = pc_if_reg_src_o.pred_info;
  next_pc = br_pred_req_io.next_pc;
  next_pc_base = pc_if_reg_src_o.pc_base;
  base_idx = '0;
  tail_idx = br_pred_req_io.tail_idx;
  packet_tail_idx = '0;
  pred_tail_fits = 1'b0;

  if (pc_if_reg_src_o.valid && pc_if_reg_src_o.consume) begin
    next_pc_base = align_pc_base(next_pc);
    base_idx = get_base_idx(next_pc);
    packet_tail_idx = get_tail_idx(next_pc, tail_idx);
    pred_tail_fits = get_tail_fits(next_pc, tail_idx);

    pc_base_d = next_pc_base;
    mask_d    = get_mask(base_idx, packet_tail_idx);
    curr_pc_d = get_tail_pc(next_pc_base, packet_tail_idx);
    valid_d   = 1'b1;
    for (int i = 0; i < ISSUE_WIDTH; i++) begin
      pred_info_d[i] = '{
        predicted_taken: 1'b0,
        predicted_target: next_pc_base + (addr_t'(i) + addr_t'(1)) * addr_t'(4)
      };
    end
    if (pred_tail_fits && br_pred_req_io.tail_pc_br) begin
      pred_info_d[packet_tail_idx] = '{
        predicted_taken: 1'b1,
        predicted_target: br_pred_req_io.tail_pc_br_target
      };
    end
  end

  if (pc_if_reg_src_o.flush) begin
    next_pc = br_pred_req_io.next_pc;
    tail_idx = br_pred_req_io.tail_idx;
    next_pc_base = align_pc_base(next_pc);
    base_idx = get_base_idx(next_pc);
    packet_tail_idx = get_tail_idx(next_pc, tail_idx);
    pred_tail_fits = get_tail_fits(next_pc, tail_idx);

    pc_base_d   = next_pc_base;
    mask_d      = get_mask(base_idx, packet_tail_idx);
    curr_pc_d   = get_tail_pc(next_pc_base, packet_tail_idx);
    valid_d     = 1'b1;
    for (int i = 0; i < ISSUE_WIDTH; i++) begin
      pred_info_d[i] = '{
        predicted_taken: 1'b0,
        predicted_target: pc_base_d + (addr_t'(i) + addr_t'(1)) * addr_t'(4)
      };
    end
    if (pred_tail_fits && br_pred_req_io.tail_pc_br) begin
      pred_info_d[packet_tail_idx] = '{
        predicted_taken: 1'b1,
        predicted_target: br_pred_req_io.tail_pc_br_target
      };
    end
  end
end

/* FF Block to Drive the Register */
always_ff @(posedge clk) begin
  if (rst) begin
    curr_pc_q               <= get_tail_pc(align_pc_base(common::PCINIT),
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
    curr_pc_q               <= curr_pc_d;
    pc_if_reg_src_o.valid   <= valid_d;
    pc_if_reg_src_o.pc_base <= pc_base_d;
    pc_if_reg_src_o.mask    <= mask_d;
    pc_if_reg_src_o.pred_info <= pred_info_d;
  end
end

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

function automatic addr_t get_tail_pc(
  input addr_t pc_base,
  input logic[ISSUE_LOG_WIDTH - 1 : 0] tail_idx
);
  return pc_base + addr_t'(tail_idx) * addr_t'(4);
endfunction

always_ff @(posedge clk) begin
  if (!rst) begin
    core_log_pkg::file_log(
      "pc",
      $sformatf(
        "curr_pc=%016h next_pc=%016h pc_base=%016h mask=%b valid=%0b consume=%0b flush=%0b flush_pc=%016h use_rd=%0b\n",
        curr_pc_q,
        curr_pc_d,
        pc_base_d,
        mask_d,
        valid_d,
        pc_if_reg_src_o.consume,
        pc_if_reg_src_o.flush,
        pc_if_reg_src_o.flush_info.pc,
        br_pred_req_io.use_rd
      )
    );
    core_log_pkg::perf_log(
      $sformatf("%m"),
      $sformatf(
        "valid_cnt=%0d consume=%0b flush=%0b use_rd=%0b\n",
        pc_if_reg_src_o.valid ? $countones(pc_if_reg_src_o.mask) : 0,
        pc_if_reg_src_o.consume,
        pc_if_reg_src_o.flush,
        br_pred_req_io.use_rd
      )
    );
  end
end

endmodule

`endif
