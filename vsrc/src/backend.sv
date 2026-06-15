`ifndef BACKEND_SV
`define BACKEND_SV

`include "include/common.sv"
`include "include/core/core_conf_pkg.sv"
`include "include/core/core_common_pkg.sv"
`include "include/core/core_backend_pkg.sv"
`include "include/core/core_log_pkg.sv"
`include "src/bi_com.sv"
`include "src/sig_com.sv"
`include "src/uni_com.sv"
`include "src/pipeline_com.sv"

`include "src/backend/dispatch.sv"
`include "src/backend/reg_alias_table.sv"
`include "src/backend/reorder_buffer.sv"
`include "src/backend/issue_queue.sv"
`include "src/backend/addr_gen.sv"
`include "src/backend/preg_file.sv"
`include "src/backend/reg_read.sv"
`include "src/backend/exec_buffer.sv"
`include "src/backend/load_store_queue.sv"
`include "src/backend/spec_ctrl.sv"
`include "src/backend/fn_unit/alu.sv"
`include "src/backend/fn_unit/mul.sv"
`include "src/backend/fn_unit/div.sv"
`include "src/backend/fn_unit/lsu.sv"
`include "src/backend/fn_unit/bru.sv"
`include "src/backend/completion_buffer.sv"
`include "src/backend/write_back.sv"
`include "src/backend/commit.sv"
`include "src/backend/creg_file.sv"

module backend
  import core_conf_pkg::ALU_CNT;
  import core_conf_pkg::MUL_CNT;
  import core_conf_pkg::DIV_CNT;
  import core_conf_pkg::BRU_CNT;
  import core_conf_pkg::LSU_CNT;
  import core_conf_pkg::ISSUE_QUEUE_SIZE;
  import core_conf_pkg::LSQ_SIZE;
  import core_backend_pkg::issue_packet_t;
  import core_backend_pkg::issue_queue_entry_t;
  import core_backend_pkg::fu_lane_t;
  import core_backend_pkg::alu_exec_packet_t;
  import core_backend_pkg::mul_exec_packet_t;
  import core_backend_pkg::div_exec_packet_t;
  import core_backend_pkg::bru_exec_packet_t;
  import core_backend_pkg::lsu_exec_packet_t;
  import core_backend_pkg::completion_packet_t;
  import core_backend_pkg::preg_rreq_t;
  import core_backend_pkg::preg_rresp_t;
(
    input logic clk_i,
    input logic rst_i,
    bi_com.req mem_read_o[LSU_CNT],
    bi_com.req mem_write_o,
    // from frontend
    pipeline_com.dst instr_packet_i,
    // status
    output logic busy_o
);

  logic dispatch_busy;
  core_backend_pkg::rob_head_req_t rob_head_req;
  core_backend_pkg::rob_head_resp_t rob_head_resp;
  core_backend_pkg::reorder_buffer_entry_t rob_head;
  logic rob_head_ack;
  core_backend_pkg::creg_wreq_t creg_wreq;

  bi_com #(
      .ReqT (core_common_pkg::creg_path_t),
      .RespT(core_backend_pkg::rat_dispatch_resp_t)
  ) rat_dispatch_com ();
  bi_com #(
      .ReqT (logic),
      .RespT(core_backend_pkg::spec_mask_t)
  ) spec_step_com ();
  sig_com #(.DataT(core_backend_pkg::spec_tag_t)) curr_spec_tag_com ();
  uni_com #(.DataT(core_backend_pkg::ctrl_t)) pipeline_ctrl_com ();
  uni_com #(.DataT(core_backend_pkg::ctrl_t)) write_back_pipeline_ctrl_com ();
  uni_com #(.DataT(core_backend_pkg::ctrl_t)) reg_read_pipeline_ctrl_com ();
  uni_com #(.DataT(core_backend_pkg::ctrl_t)) issue_queue_pipeline_ctrl_com ();
  uni_com #(.DataT(core_backend_pkg::preg_dst_t)) rat_free_com ();
  uni_com #(.DataT(core_backend_pkg::preg_dst_t)) rat_snapshot_free_com ();
  sig_com #(.DataT(core_backend_pkg::rat_state_t)) rat_state_com ();
  uni_com #(.DataT(core_backend_pkg::rat_state_t)) rat_recover_com ();
  bi_com #(
      .ReqT (core_backend_pkg::rob_regist_req_t),
      .RespT(core_backend_pkg::rob_regist_resp_t)
  ) rob_regist_com ();
  bi_com #(
      .ReqT (core_backend_pkg::rob_head_req_t),
      .RespT(core_backend_pkg::rob_head_resp_t)
  ) rob_head_com ();
  uni_com #(.DataT(core_backend_pkg::completion_packet_t)) rob_complete_com ();
  sig_com #(.DataT(core_backend_pkg::reorder_buffer_idx_t)) reorder_buffer_head_com ();
  sig_com #(.DataT(core_backend_pkg::reorder_buffer_ptr_t)) rob_tail_com ();
  uni_com #(.DataT(core_backend_pkg::reorder_buffer_ptr_t)) rob_recover_com ();
  bi_com #(
      .ReqT (core_backend_pkg::lsq_regist_req_t),
      .RespT(core_backend_pkg::lsq_regist_resp_t)
  ) lsq_regist_com ();
  sig_com #(.DataT(core_backend_pkg::lsq_ptr_t)) lsq_tail_com ();
  uni_com #(.DataT(core_backend_pkg::lsq_ptr_t)) lsq_recover_com ();
  bi_com #(
      .ReqT (core_backend_pkg::lsq_head_req_t),
      .RespT(core_backend_pkg::lsq_entry_t)
  ) lsq_head_com ();
  uni_com #(.DataT(core_backend_pkg::reorder_buffer_idx_t)) lsq_free_com ();
  sig_com #(.DataT(core_backend_pkg::preg_status_t)) preg_status_com ();
  bi_com #(
      .ReqT (core_backend_pkg::preg_rreq_t),
      .RespT(core_backend_pkg::preg_rresp_t)
  ) preg_read_com ();
  bi_com #(
      .ReqT (core_backend_pkg::preg_rreq_t),
      .RespT(core_backend_pkg::preg_rresp_t)
  ) addr_preg_read_com ();
  uni_com #(.DataT(core_backend_pkg::preg_wreq_t)) preg_wreq_wb_com ();
  uni_com #(.DataT(core_backend_pkg::preg_wreq_t)) preg_wreq_issue_com ();
  uni_com #(.DataT(core_backend_pkg::preg_wreq_t)) preg_wreq_file_com ();
  uni_com #(.DataT(core_backend_pkg::preg_dst_t)) preg_alloc_com ();
  uni_com #(.DataT(core_backend_pkg::preg_freq_t)) preg_free_com ();
  uni_com #(.DataT(issue_packet_t)) issue_regist_com ();
  uni_com #(.DataT(core_backend_pkg::issue_select_packet_t)) issue_select_com ();
  sig_com #(.DataT(core_backend_pkg::lsq_issue_status_t[LSQ_SIZE-1 : 0])) lsq_status_com ();
  sig_com #(.DataT(issue_queue_entry_t[ISSUE_QUEUE_SIZE-1 : 0])) issue_queue_entries_com ();
  sig_com #(.DataT(logic)) issue_packet_available_com ();
  sig_com #(.DataT(logic)) completion_buffer_full_com ();
  uni_com #(.DataT(core_backend_pkg::creg_wreq_t)) creg_wreq_com ();
  uni_com #(.DataT(core_backend_pkg::lsq_sync_req_t)) addr_lsq_sync_com ();
  uni_com #(.DataT(core_backend_pkg::lsq_sync_req_t)) lsu_lsq_sync_com[LSU_CNT] ();
  bi_com #(
      .ReqT (core_backend_pkg::lsq_fwd_req_t),
      .RespT(core_backend_pkg::lsq_fwd_resp_t)
  ) lsu_lsq_fwd_com[LSU_CNT] ();
  sig_com #(.DataT(logic)) alu_available_com[ALU_CNT] ();
  sig_com #(.DataT(logic)) mul_available_com[MUL_CNT] ();
  sig_com #(.DataT(logic)) div_available_com[DIV_CNT] ();
  sig_com #(.DataT(logic)) bru_available_com[BRU_CNT] ();
  sig_com #(.DataT(logic)) lsu_available_com[LSU_CNT] ();
  sig_com #(.DataT(logic)) issue_regist_available_com ();
  uni_com #(.DataT(alu_exec_packet_t)) alu_exec_com[ALU_CNT] ();
  uni_com #(.DataT(alu_exec_packet_t)) alu_buffered_exec_com[ALU_CNT] ();
  uni_com #(.DataT(mul_exec_packet_t)) mul_exec_com[MUL_CNT] ();
  uni_com #(.DataT(mul_exec_packet_t)) mul_buffered_exec_com[MUL_CNT] ();
  uni_com #(.DataT(div_exec_packet_t)) div_exec_com[DIV_CNT] ();
  uni_com #(.DataT(div_exec_packet_t)) div_buffered_exec_com[DIV_CNT] ();
  uni_com #(.DataT(bru_exec_packet_t)) bru_exec_com[BRU_CNT] ();
  uni_com #(.DataT(bru_exec_packet_t)) bru_buffered_exec_com[BRU_CNT] ();
  uni_com #(.DataT(lsu_exec_packet_t)) lsu_exec_com[LSU_CNT] ();
  uni_com #(.DataT(lsu_exec_packet_t)) lsu_buffered_exec_com[LSU_CNT] ();
  uni_com #(.DataT(completion_packet_t)) alu_completion_com[ALU_CNT] ();
  uni_com #(.DataT(completion_packet_t)) mul_completion_com[MUL_CNT] ();
  uni_com #(.DataT(completion_packet_t)) div_completion_com[DIV_CNT] ();
  uni_com #(.DataT(completion_packet_t)) bru_completion_com[BRU_CNT] ();
  uni_com #(.DataT(completion_packet_t)) lsu_completion_com[LSU_CNT] ();
  uni_com #(.DataT(core_backend_pkg::ctrl_t)) alu_fu_pipeline_ctrl_com[ALU_CNT] ();
  uni_com #(.DataT(core_backend_pkg::ctrl_t)) mul_fu_pipeline_ctrl_com[MUL_CNT] ();
  uni_com #(.DataT(core_backend_pkg::ctrl_t)) div_fu_pipeline_ctrl_com[DIV_CNT] ();
  uni_com #(.DataT(core_backend_pkg::ctrl_t)) bru_fu_pipeline_ctrl_com[BRU_CNT] ();
  uni_com #(.DataT(core_backend_pkg::ctrl_t)) lsu_fu_pipeline_ctrl_com[LSU_CNT] ();
  uni_com #(.DataT(core_backend_pkg::ctrl_t)) alu_exec_pipeline_ctrl_com[ALU_CNT] ();
  uni_com #(.DataT(core_backend_pkg::ctrl_t)) mul_exec_pipeline_ctrl_com[MUL_CNT] ();
  uni_com #(.DataT(core_backend_pkg::ctrl_t)) div_exec_pipeline_ctrl_com[DIV_CNT] ();
  uni_com #(.DataT(core_backend_pkg::ctrl_t)) bru_exec_pipeline_ctrl_com[BRU_CNT] ();
  uni_com #(.DataT(core_backend_pkg::ctrl_t)) lsu_exec_pipeline_ctrl_com[LSU_CNT] ();
  uni_com #(.DataT(core_backend_pkg::ctrl_t)) alu_reg_read_pipeline_ctrl_com[ALU_CNT] ();
  uni_com #(.DataT(core_backend_pkg::ctrl_t)) mul_reg_read_pipeline_ctrl_com[MUL_CNT] ();
  uni_com #(.DataT(core_backend_pkg::ctrl_t)) div_reg_read_pipeline_ctrl_com[DIV_CNT] ();
  uni_com #(.DataT(core_backend_pkg::ctrl_t)) bru_reg_read_pipeline_ctrl_com[BRU_CNT] ();
  uni_com #(.DataT(core_backend_pkg::ctrl_t)) lsu_reg_read_pipeline_ctrl_com[LSU_CNT] ();
  uni_com #(.DataT(core_backend_pkg::br_packet_t)) br_packet_com[BRU_CNT] ();
  uni_com #(.DataT(completion_packet_t)) completion_buffer_head_com ();

  logic unused_backend_signals;

  assign busy_o = dispatch_busy || completion_buffer_full_com.data;
  assign rob_head_req = core_backend_pkg::rob_head_req_t'(rob_head_com.req_data);
  assign rob_head_resp = core_backend_pkg::rob_head_resp_t'(rob_head_com.resp_data);
  assign rob_head = rob_head_resp.entry;
  assign rob_head_ack = rob_head_com.valid && rob_head_com.accept && rob_head_req.consume;
  assign creg_wreq = core_backend_pkg::creg_wreq_t'(creg_wreq_com.data);
  assign preg_wreq_issue_com.valid = preg_wreq_wb_com.valid;
  assign preg_wreq_issue_com.data = preg_wreq_wb_com.data;
  assign preg_wreq_file_com.valid = preg_wreq_wb_com.valid;
  assign preg_wreq_file_com.data = preg_wreq_wb_com.data;
  assign preg_wreq_wb_com.consume = preg_wreq_issue_com.consume & preg_wreq_file_com.consume;
  assign unused_backend_signals = &{
      1'b0, rat_dispatch_com.done, rob_regist_com.done, lsq_regist_com.done, 1'b0
  };

  dispatch dispatch_i (
      .clk_i(clk_i),
      .rst_i(rst_i),
      .instr_packet_i(instr_packet_i),
      .rat_dispatch_o(rat_dispatch_com),
      .spec_step_o(spec_step_com),
      .curr_spec_tag_i(curr_spec_tag_com),
      .pipeline_ctrl_i(issue_queue_pipeline_ctrl_com),
      .rob_regist_o(rob_regist_com),
      .lsq_regist_o(lsq_regist_com),
      .preg_alloc_o(preg_alloc_com),
      .issue_packet_o(issue_regist_com),
      .issue_regist_available_i(issue_regist_available_com),
      .busy_o(dispatch_busy)
  );

  reg_alias_table reg_alias_table_i (
      .clk_i(clk_i),
      .rst_i(rst_i),
      .dispatch_i(rat_dispatch_com),
      .free_preg_dst_i(rat_free_com),
      .state_o(rat_state_com),
      .recover_i(rat_recover_com)
  );

  reorder_buffer reorder_buffer_i (
      .clk_i(clk_i),
      .rst_i(rst_i),
      .regist_i(rob_regist_com),
      .head_i(rob_head_com),
      .complete_i(rob_complete_com),
      .tail_o(rob_tail_com),
      .recover_i(rob_recover_com),
      .reorder_buffer_head_o(reorder_buffer_head_com)
  );

  load_store_queue load_store_queue_i (
      .clk_i(clk_i),
      .rst_i(rst_i),
      .regist_i(lsq_regist_com),
      .tail_o(lsq_tail_com),
      .recover_i(lsq_recover_com),
      .head_i(lsq_head_com),
      .free_i(lsq_free_com),
      .addr_sync_req_i(addr_lsq_sync_com),
      .sync_req_i(lsu_lsq_sync_com),
      .issue_status_o(lsq_status_com),
      .fwd_i(lsu_lsq_fwd_com)
  );

  issue_queue issue_queue_i (
      .clk_i(clk_i),
      .rst_i(rst_i),
      .pipeline_ctrl_i(reg_read_pipeline_ctrl_com),
      .pipeline_ctrl_o(issue_queue_pipeline_ctrl_com),
      .preg_status_i(preg_status_com),
      .preg_wreq_i(preg_wreq_issue_com),
      .lsq_status_i(lsq_status_com),
      .reorder_buffer_head_i(reorder_buffer_head_com),
      .issue_packet_available_i(issue_packet_available_com),
      .regist_i(issue_regist_com),
      .regist_available_o(issue_regist_available_com),
      .entries_o(issue_queue_entries_com),
      .issue_packet_o(issue_select_com),
      .alu_available_i(alu_available_com),
      .mul_available_i(mul_available_com),
      .div_available_i(div_available_com),
      .bru_available_i(bru_available_com),
      .lsu_available_i(lsu_available_com)
  );

  addr_gen addr_gen_i (
      .clk_i(clk_i),
      .rst_i(rst_i),
      .entries_i(issue_queue_entries_com),
      .lsq_status_i(lsq_status_com),
      .reorder_buffer_head_i(reorder_buffer_head_com),
      .preg_read_o(addr_preg_read_com),
      .lsq_sync_req_o(addr_lsq_sync_com)
  );

  reg_read reg_read_i (
      .clk_i(clk_i),
      .rst_i(rst_i),
      .alu_pipeline_ctrl_i(alu_reg_read_pipeline_ctrl_com),
      .mul_pipeline_ctrl_i(mul_reg_read_pipeline_ctrl_com),
      .div_pipeline_ctrl_i(div_reg_read_pipeline_ctrl_com),
      .bru_pipeline_ctrl_i(bru_reg_read_pipeline_ctrl_com),
      .lsu_pipeline_ctrl_i(lsu_reg_read_pipeline_ctrl_com),
      .pipeline_ctrl_o(reg_read_pipeline_ctrl_com),
      .issue_packet_i(issue_select_com),
      .issue_packet_available_o(issue_packet_available_com),
      .alu_exec_o(alu_exec_com),
      .mul_exec_o(mul_exec_com),
      .div_exec_o(div_exec_com),
      .bru_exec_o(bru_exec_com),
      .lsu_exec_o(lsu_exec_com),
      .preg_read_o(preg_read_com)
  );

  spec_ctrl spec_ctrl_i (
      .clk_i(clk_i),
      .rst_i(rst_i),
      .curr_tag_o(curr_spec_tag_com),
      .step_i(spec_step_com),
      .rat_state_i(rat_state_com),
      .rob_tail_i(rob_tail_com),
      .lsq_tail_i(lsq_tail_com),
      .rat_free_i(rat_snapshot_free_com),
      .br_packet_i(br_packet_com),
      .pipeline_ctrl_o(pipeline_ctrl_com),
      .recover_rat_o(rat_recover_com),
      .recover_rob_o(rob_recover_com),
      .recover_lsq_o(lsq_recover_com)
  );

  preg_file preg_file_i (
      .clk_i(clk_i),
      .rst_i(rst_i),
      .status_o(preg_status_com),
      .read_i(preg_read_com),
      .addr_read_i(addr_preg_read_com),
      .alloc_i(preg_alloc_com),
      .write_i(preg_wreq_file_com),
      .free_i(preg_free_com)
  );

  for (genvar i = 0; i < ALU_CNT; i++) begin : gen_alu_path
    exec_buffer #(
        .exec_packet_t(alu_exec_packet_t)
    ) alu_exec_buffer_i (
        .clk_i(clk_i),
        .rst_i(rst_i),
        .pipeline_ctrl_i(alu_exec_pipeline_ctrl_com[i]),
        .pipeline_ctrl_o(alu_reg_read_pipeline_ctrl_com[i]),
        .available_o(alu_available_com[i]),
        .packet_in_i(alu_exec_com[i]),
        .packet_out_o(alu_buffered_exec_com[i])
    );

    alu alu_i (
        .clk_i(clk_i),
        .rst_i(rst_i),
        .pipeline_ctrl_i(alu_fu_pipeline_ctrl_com[i]),
        .pipeline_ctrl_o(alu_exec_pipeline_ctrl_com[i]),
        .exec_packet_i(alu_buffered_exec_com[i]),
        .completion_packet_o(alu_completion_com[i])
    );
  end

  for (genvar i = 0; i < MUL_CNT; i++) begin : gen_mul_path
    exec_buffer #(
        .exec_packet_t(mul_exec_packet_t)
    ) mul_exec_buffer_i (
        .clk_i(clk_i),
        .rst_i(rst_i),
        .pipeline_ctrl_i(mul_exec_pipeline_ctrl_com[i]),
        .pipeline_ctrl_o(mul_reg_read_pipeline_ctrl_com[i]),
        .available_o(mul_available_com[i]),
        .packet_in_i(mul_exec_com[i]),
        .packet_out_o(mul_buffered_exec_com[i])
    );

    mul mul_i (
        .clk_i(clk_i),
        .rst_i(rst_i),
        .pipeline_ctrl_i(mul_fu_pipeline_ctrl_com[i]),
        .pipeline_ctrl_o(mul_exec_pipeline_ctrl_com[i]),
        .exec_packet_i(mul_buffered_exec_com[i]),
        .completion_packet_o(mul_completion_com[i])
    );
  end

  for (genvar i = 0; i < DIV_CNT; i++) begin : gen_div_path
    exec_buffer #(
        .exec_packet_t(div_exec_packet_t)
    ) div_exec_buffer_i (
        .clk_i(clk_i),
        .rst_i(rst_i),
        .pipeline_ctrl_i(div_exec_pipeline_ctrl_com[i]),
        .pipeline_ctrl_o(div_reg_read_pipeline_ctrl_com[i]),
        .available_o(div_available_com[i]),
        .packet_in_i(div_exec_com[i]),
        .packet_out_o(div_buffered_exec_com[i])
    );

    div div_i (
        .clk_i(clk_i),
        .rst_i(rst_i),
        .pipeline_ctrl_i(div_fu_pipeline_ctrl_com[i]),
        .pipeline_ctrl_o(div_exec_pipeline_ctrl_com[i]),
        .exec_packet_i(div_buffered_exec_com[i]),
        .completion_packet_o(div_completion_com[i])
    );
  end

  for (genvar i = 0; i < BRU_CNT; i++) begin : gen_bru_path
    exec_buffer #(
        .exec_packet_t(bru_exec_packet_t)
    ) bru_exec_buffer_i (
        .clk_i(clk_i),
        .rst_i(rst_i),
        .pipeline_ctrl_i(bru_exec_pipeline_ctrl_com[i]),
        .pipeline_ctrl_o(bru_reg_read_pipeline_ctrl_com[i]),
        .available_o(bru_available_com[i]),
        .packet_in_i(bru_exec_com[i]),
        .packet_out_o(bru_buffered_exec_com[i])
    );

    bru bru_i (
        .clk_i(clk_i),
        .rst_i(rst_i),
        .pipeline_ctrl_i(bru_fu_pipeline_ctrl_com[i]),
        .pipeline_ctrl_o(bru_exec_pipeline_ctrl_com[i]),
        .exec_packet_i(bru_buffered_exec_com[i]),
        .completion_packet_o(bru_completion_com[i]),
        .br_packet_o(br_packet_com[i])
    );
  end

  for (genvar i = 0; i < LSU_CNT; i++) begin : gen_lsu_path
    exec_buffer #(
        .exec_packet_t(lsu_exec_packet_t)
    ) lsu_exec_buffer_i (
        .clk_i(clk_i),
        .rst_i(rst_i),
        .pipeline_ctrl_i(lsu_exec_pipeline_ctrl_com[i]),
        .pipeline_ctrl_o(lsu_reg_read_pipeline_ctrl_com[i]),
        .available_o(lsu_available_com[i]),
        .packet_in_i(lsu_exec_com[i]),
        .packet_out_o(lsu_buffered_exec_com[i])
    );

    lsu lsu_i (
        .clk_i(clk_i),
        .rst_i(rst_i),
        .pipeline_ctrl_i(lsu_fu_pipeline_ctrl_com[i]),
        .pipeline_ctrl_o(lsu_exec_pipeline_ctrl_com[i]),
        .exec_packet_i(lsu_buffered_exec_com[i]),
        .lsq_sync_req_o(lsu_lsq_sync_com[i]),
        .lsq_fwd_o(lsu_lsq_fwd_com[i]),
        .mem_read_o(mem_read_o[i]),
        .completion_packet_o(lsu_completion_com[i])
    );
  end

  completion_buffer completion_buffer_i (
      .clk_i(clk_i),
      .rst_i(rst_i),
      .pipeline_ctrl_i(write_back_pipeline_ctrl_com),
      .alu_pipeline_ctrl_o(alu_fu_pipeline_ctrl_com),
      .mul_pipeline_ctrl_o(mul_fu_pipeline_ctrl_com),
      .div_pipeline_ctrl_o(div_fu_pipeline_ctrl_com),
      .bru_pipeline_ctrl_o(bru_fu_pipeline_ctrl_com),
      .lsu_pipeline_ctrl_o(lsu_fu_pipeline_ctrl_com),
      .full_o(completion_buffer_full_com),
      .alu_completion_i(alu_completion_com),
      .mul_completion_i(mul_completion_com),
      .div_completion_i(div_completion_com),
      .bru_completion_i(bru_completion_com),
      .lsu_completion_i(lsu_completion_com),
      .head_o(completion_buffer_head_com)
  );

  write_back write_back_i (
      .clk_i(clk_i),
      .rst_i(rst_i),
      .pipeline_ctrl_i(pipeline_ctrl_com),
      .pipeline_ctrl_o(write_back_pipeline_ctrl_com),
      .completion_packet_i(completion_buffer_head_com),
      .rob_complete_o(rob_complete_com),
      .preg_wreq_o(preg_wreq_wb_com)
  );

  commit commit_i (
      .clk_i(clk_i),
      .rst_i(rst_i),
      .rob_head_o(rob_head_com),
      .lsq_head_o(lsq_head_com),
      .lsq_free_o(lsq_free_com),
      .creg_wreq_o(creg_wreq_com),
      .preg_free_o(preg_free_com),
      .rat_free_o(rat_free_com),
      .rat_snapshot_free_o(rat_snapshot_free_com),
      .mem_write_o(mem_write_o)
  );

  creg_file creg_file_i (
      .clk_i (clk_i),
      .wreq_i(creg_wreq_com)
  );

endmodule

`endif
