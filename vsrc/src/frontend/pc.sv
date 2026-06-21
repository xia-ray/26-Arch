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

/* Combination Block for the Register Values Next Cycle */
always_comb begin
  curr_pc_d = curr_pc_q;
  pc_base_d = pc_if_reg_src_o.pc_base;
  mask_d    = pc_if_reg_src_o.mask;
  valid_d   = pc_if_reg_src_o.valid;
  pred_info_d = pc_if_reg_src_o.pred_info;

  if (pc_if_reg_src_o.valid && pc_if_reg_src_o.consume) begin
    pc_base_d = align_pc_base(br_pred_req_io.next_pc);
    mask_d    = get_mask(
      get_base_idx(br_pred_req_io.next_pc),
      get_tail_idx(br_pred_req_io.next_pc, br_pred_req_io.tail_idx)
    );
    curr_pc_d = get_tail_pc(
      align_pc_base(br_pred_req_io.next_pc),
      get_tail_idx(br_pred_req_io.next_pc, br_pred_req_io.tail_idx)
    );
    valid_d   = 1'b1;
    pred_info_d = get_pred_info(
      align_pc_base(br_pred_req_io.next_pc),
      get_tail_idx(br_pred_req_io.next_pc, br_pred_req_io.tail_idx),
      br_pred_req_io.tail_pc_br,
      br_pred_req_io.tail_pc_br_target
    );
  end

  if (pc_if_reg_src_o.flush) begin
    pc_base_d   = align_pc_base(pc_if_reg_src_o.flush_info.pc);
    mask_d      = get_mask(get_base_idx(pc_if_reg_src_o.flush_info.pc),
                           get_full_tail_idx());
    curr_pc_d   = get_tail_pc(pc_base_d, get_full_tail_idx());
    valid_d     = 1'b1;
    pred_info_d = get_not_taken_pred_info(pc_base_d);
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
    pc_if_reg_src_o.pred_info <= get_not_taken_pred_info(align_pc_base(common::PCINIT));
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
  tail_idx = wide_issue_idx_t'(get_base_idx(pc)) +
             wide_issue_idx_t'(pred_tail_idx);
  return tail_idx[ISSUE_LOG_WIDTH] ? get_full_tail_idx() :
                                     tail_idx[ISSUE_LOG_WIDTH - 1 : 0];
endfunction

function automatic addr_t align_pc_base(input addr_t pc);
  return pc - addr_t'(get_base_idx(pc)) * addr_t'(4);
endfunction

function automatic addr_t get_tail_pc(
  input addr_t pc_base,
  input logic[ISSUE_LOG_WIDTH - 1 : 0] tail_idx
);
  return pc_base + addr_t'(tail_idx) * addr_t'(4);
endfunction

function automatic pred_info_batch_t get_pred_info(
  input addr_t pc_base,
  input logic[ISSUE_LOG_WIDTH - 1 : 0] tail_idx,
  input logic tail_pc_br,
  input addr_t tail_pc_br_target
);
  pred_info_batch_t pred_info;

  pred_info = get_not_taken_pred_info(pc_base);
  if (tail_pc_br) begin
    pred_info[tail_idx] = '{
      predicted_taken: 1'b1,
      predicted_target: tail_pc_br_target
    };
  end
  return pred_info;
endfunction

function automatic pred_info_batch_t get_not_taken_pred_info(input addr_t pc_base);
  pred_info_batch_t pred_info;

  for (int i = 0; i < ISSUE_WIDTH; i++) begin
    pred_info[i] = '{
      predicted_taken: 1'b0,
      predicted_target: pc_base + (addr_t'(i) + addr_t'(1)) * addr_t'(4)
    };
  end
  return pred_info;
endfunction

always_ff @(posedge clk) begin
  if (!rst) begin
    core_log_pkg::file_log(
      "pc",
      $sformatf(
        "curr_pc=%016h next_pc=%016h pc_base=%016h mask=%b valid=%0b consume=%0b flush=%0b flush_pc=%016h\n",
        curr_pc_q,
        curr_pc_d,
        pc_base_d,
        mask_d,
        valid_d,
        pc_if_reg_src_o.consume,
        pc_if_reg_src_o.flush,
        pc_if_reg_src_o.flush_info.pc
      )
    );
  end
end

endmodule

`endif
