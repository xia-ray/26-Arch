`ifndef BACKEND_SV
`define BACKEND_SV

`include "include/common.sv"
`include "include/core/core_conf_pkg.sv"
`include "include/core/core_common_pkg.sv"
`include "include/core/core_backend_pkg.sv"

`include "src/interface.sv"
`include "src/backend/interface.sv"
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
`include "src/backend/dcache.sv"

module backend
  import core_conf_pkg::ISSUE_WIDTH;
  import core_conf_pkg::ALU_CNT;
  import core_conf_pkg::MUL_CNT;
  import core_conf_pkg::DIV_CNT;
  import core_conf_pkg::BRU_CNT;
  import core_conf_pkg::LSU_CNT;
  import core_conf_pkg::ISSUE_QUEUE_SIZE;
  import core_conf_pkg::LSQ_SIZE;
  import core_backend_pkg::alu_exec_packet_t;
  import core_backend_pkg::mul_exec_packet_t;
  import core_backend_pkg::div_exec_packet_t;
  import core_backend_pkg::bru_exec_packet_t;
  import core_backend_pkg::lsu_exec_packet_t;
(
    input logic clk_i,
    input logic rst_i,
    dbus.req dbus_o,
    frontend_backend_reg.dst instr_packet_i,
    output logic busy_o
);

  dispatch_iq_reg dispatch_iq_io();
  iq_rr_reg iq_rr_io();
  iq_lsu_reg iq_lsu_io[LSU_CNT - 1 : 0]();
  iq_lsu_reg iq_lsu_buffered_io[LSU_CNT - 1 : 0]();
  rr_alu_reg rr_alu_io[ALU_CNT - 1 : 0]();
  rr_alu_reg rr_alu_buffered_io[ALU_CNT - 1 : 0]();
  rr_mul_reg rr_mul_io[MUL_CNT - 1 : 0]();
  rr_mul_reg rr_mul_buffered_io[MUL_CNT - 1 : 0]();
  rr_div_reg rr_div_io[DIV_CNT - 1 : 0]();
  rr_div_reg rr_div_buffered_io[DIV_CNT - 1 : 0]();
  rr_bru_reg rr_bru_io[BRU_CNT - 1 : 0]();
  rr_bru_reg rr_bru_buffered_io[BRU_CNT - 1 : 0]();
  fu_completion_reg alu_completion_io[ALU_CNT - 1 : 0]();
  fu_completion_reg mul_completion_io[MUL_CNT - 1 : 0]();
  fu_completion_reg div_completion_io[DIV_CNT - 1 : 0]();
  fu_completion_reg bru_completion_io[BRU_CNT - 1 : 0]();
  fu_completion_reg lsu_completion_io[LSU_CNT - 1 : 0]();
  completion_wb_reg completion_wb_io();

  rat_dispatch rat_dispatch_io();
  rob_dispatch rob_dispatch_io();
  lsq_dispatch lsq_dispatch_io();
  spec_step spec_step_io();
  br_exec br_exec_io[BRU_CNT - 1 : 0]();
  pipeline_ctrl pipeline_ctrl_io();
  rat_recover rat_recover_io();
  rob_recover rob_recover_io();
  lsq_recover lsq_recover_io();
  rat_free rat_free_io();
  prf_alloc prf_alloc_io();
  prf_free prf_free_io();
  prf_write prf_write_io[ISSUE_WIDTH - 1 : 0]();
  prf_read prf_read_io[ISSUE_WIDTH - 1 : 0]();
  prf_read addr_prf_read_io();
  rob_complete rob_complete_io();
  rob_cmt rob_cmt_io();
  lsq_cmt lsq_cmt_io();
  lsq_addr_update lsq_addr_update_io();
  lsq_data_update lsq_data_update_io[LSU_CNT - 1 : 0]();
  lsq_fwd lsq_fwd_io[LSU_CNT - 1 : 0]();
  crf_write crf_write_io[ISSUE_WIDTH - 1 : 0]();
  dcache_rbus dcache_read_io[LSU_CNT - 1 : 0]();
  dcache_wbus dcache_write_io[ISSUE_WIDTH - 1 : 0]();

  core_backend_pkg::spec_tag_t curr_spec_tag;
  core_backend_pkg::rat_state_t rat_state;
  core_backend_pkg::rob_ptr_t rob_head_ptr;
  core_backend_pkg::rob_ptr_t rob_tail_ptr;
  core_backend_pkg::lsq_ptr_t lsq_tail_ptr;
  core_backend_pkg::preg_status_t preg_status;
  core_backend_pkg::issue_queue_entry_t issue_queue_entries[ISSUE_QUEUE_SIZE];
  core_backend_pkg::lsq_issue_status_t lsq_issue_status[LSQ_SIZE];
  logic alu_available[ALU_CNT - 1 : 0];
  logic mul_available[MUL_CNT - 1 : 0];
  logic div_available[DIV_CNT - 1 : 0];
  logic bru_available[BRU_CNT - 1 : 0];
  logic lsu_available_raw[LSU_CNT - 1 : 0];
  logic lsu_available[LSU_CNT - 1 : 0];

  core_backend_pkg::rob_entry_t rob_head;
  core_backend_pkg::creg_wreq_t creg_wreq;
  logic rob_head_ack;

  assign busy_o = dispatch_iq_io.valid_cnt == core_common_pkg::issue_size_t'(ISSUE_WIDTH);
  assign prf_alloc_io.valid_cnt = get_alloc_cnt(rat_dispatch_io.valid, rat_dispatch_io.preg_path.dst);
  assign prf_alloc_io.rd[0] = rat_dispatch_io.preg_path.dst.rd;
  assign prf_free_io.valid_cnt = rat_free_io.valid_cnt;
  assign rob_head = rob_cmt_io.entries[0];
  assign rob_head_ack = rob_cmt_io.cmt_cnt != '0;
  assign creg_wreq = '{
    en: crf_write_io[0].valid,
    rd: crf_write_io[0].rd,
    data: crf_write_io[0].data
  };

  for (genvar i = 0; i < ISSUE_WIDTH; i++) begin : gen_prf_free
    assign prf_free_io.addr[i] = rat_free_io.addr[i];
  end

  for (genvar i = 1; i < ISSUE_WIDTH; i++) begin : gen_prf_alloc_zero
    assign prf_alloc_io.rd[i] = '0;
  end

  assign lsu_available[0] = lsu_available_raw[0];
  for (genvar i = 1; i < LSU_CNT; i++) begin : gen_unused_lsu_select
    assign lsu_available[i] = 1'b0;
    assign iq_lsu_io[i].valid = 1'b0;
    assign iq_lsu_io[i].exec_packet = '0;
  end

  dispatch dispatch_i (
    .clk(clk_i),
    .rst(rst_i),
    .instr_packet_i(instr_packet_i),
    .issue_packet_o(dispatch_iq_io),
    .rob_dispatch_io(rob_dispatch_io),
    .rat_dispatch_io(rat_dispatch_io),
    .lsq_dispatch_io(lsq_dispatch_io),
    .curr_spec_tag_o(curr_spec_tag),
    .step_io(spec_step_io)
  );

  reg_alias_table reg_alias_table_i (
    .clk_i(clk_i),
    .rst_i(rst_i),
    .dispatch_i(rat_dispatch_io),
    .free_preg_dst_i(rat_free_io),
    .state_o(rat_state),
    .recover_i(rat_recover_io)
  );

  reorder_buffer reorder_buffer_i (
    .clk(clk_i),
    .rst(rst_i),
    .dispatch_resp_io(rob_dispatch_io),
    .head_ptr(rob_head_ptr),
    .tail_ptr(rob_tail_ptr),
    .complete_i(rob_complete_io),
    .cmt_resp_io(rob_cmt_io),
    .recover_i(rob_recover_io)
  );

  load_store_queue load_store_queue_i (
    .clk(clk_i),
    .rst(rst_i),
    .dispatch_i(lsq_dispatch_io),
    .tail_ptr(lsq_tail_ptr),
    .issue_status_o(lsq_issue_status),
    .addr_update_i(lsq_addr_update_io),
    .data_update_i(lsq_data_update_io),
    .fwd_i(lsq_fwd_io),
    .cmt_resp_io(lsq_cmt_io),
    .recover_i(lsq_recover_io)
  );

  issue_queue issue_queue_i (
    .clk(clk_i),
    .rst(rst_i),
    .dispatch_i(dispatch_iq_io),
    .rr_packet_o(iq_rr_io),
    .lsu_packet_o(iq_lsu_io[0]),
    .preg_status_i(preg_status),
    .preg_wreq_i(prf_write_io),
    .entries_o(issue_queue_entries),
    .lsq_status_i(lsq_issue_status),
    .rob_head_idx_i(rob_head_ptr),
    .alu_available_i(alu_available),
    .mul_available_i(mul_available),
    .div_available_i(div_available),
    .bru_available_i(bru_available),
    .lsu_available_i(lsu_available)
  );

  addr_gen addr_gen_i (
    .clk(clk_i),
    .rst(rst_i),
    .entries_i(issue_queue_entries),
    .lsq_status_i(lsq_issue_status),
    .rob_head_idx_i(rob_head_ptr),
    .prf_rreq(addr_prf_read_io),
    .lsq_addr_update_o(lsq_addr_update_io)
  );

  preg_file preg_file_i (
    .clk_i(clk_i),
    .rst_i(rst_i),
    .status_o(preg_status),
    .read_i(prf_read_io),
    .addr_read_i(addr_prf_read_io),
    .alloc_i(prf_alloc_io),
    .write_i(prf_write_io),
    .free_i(prf_free_io)
  );

  reg_read reg_read_i (
    .clk(clk_i),
    .rst(rst_i),
    .issue_packet_i(iq_rr_io),
    .alu_exec_o(rr_alu_io),
    .mul_exec_o(rr_mul_io),
    .div_exec_o(rr_div_io),
    .bru_exec_o(rr_bru_io),
    .preg_read_o(prf_read_io)
  );

  spec_ctrl spec_ctrl_i (
    .clk(clk_i),
    .rst(rst_i),
    .curr_tag_o(curr_spec_tag),
    .step_io(spec_step_io),
    .rat_state_i(rat_state),
    .rob_tail_i(rob_tail_ptr),
    .lsq_tail_i(lsq_tail_ptr),
    .br_packet_i(br_exec_io),
    .pipeline_ctrl_o(pipeline_ctrl_io),
    .recover_rat_o(rat_recover_io),
    .recover_rob_o(rob_recover_io),
    .recover_lsq_o(lsq_recover_io)
  );

  for (genvar i = 0; i < ALU_CNT; i++) begin : gen_alu_path
    exec_buffer #(
      .ExecPacketT(alu_exec_packet_t)
    ) alu_exec_buffer_i (
      .clk(clk_i),
      .rst(rst_i),
      .valid_i(rr_alu_io[i].valid),
      .consume_o(rr_alu_io[i].consume),
      .exec_packet_i(rr_alu_io[i].exec_packet),
      .ctrl_i(rr_alu_buffered_io[i].ctrl),
      .ctrl_data_i(rr_alu_buffered_io[i].ctrl_data),
      .valid_o(rr_alu_buffered_io[i].valid),
      .consume_i(rr_alu_buffered_io[i].consume),
      .exec_packet_o(rr_alu_buffered_io[i].exec_packet),
      .ctrl_o(rr_alu_io[i].ctrl),
      .ctrl_data_o(rr_alu_io[i].ctrl_data),
      .avail_o(alu_available[i])
    );

    alu alu_i (
      .clk(clk_i),
      .rst(rst_i),
      .exec_packet_i(rr_alu_buffered_io[i]),
      .completion_packet_o(alu_completion_io[i])
    );
  end

  for (genvar i = 0; i < MUL_CNT; i++) begin : gen_mul_path
    exec_buffer #(
      .ExecPacketT(mul_exec_packet_t)
    ) mul_exec_buffer_i (
      .clk(clk_i),
      .rst(rst_i),
      .valid_i(rr_mul_io[i].valid),
      .consume_o(rr_mul_io[i].consume),
      .exec_packet_i(rr_mul_io[i].exec_packet),
      .ctrl_i(rr_mul_buffered_io[i].ctrl),
      .ctrl_data_i(rr_mul_buffered_io[i].ctrl_data),
      .valid_o(rr_mul_buffered_io[i].valid),
      .consume_i(rr_mul_buffered_io[i].consume),
      .exec_packet_o(rr_mul_buffered_io[i].exec_packet),
      .ctrl_o(rr_mul_io[i].ctrl),
      .ctrl_data_o(rr_mul_io[i].ctrl_data),
      .avail_o(mul_available[i])
    );

    mul mul_i (
      .clk(clk_i),
      .rst(rst_i),
      .exec_packet_i(rr_mul_buffered_io[i]),
      .completion_packet_o(mul_completion_io[i])
    );
  end

  for (genvar i = 0; i < DIV_CNT; i++) begin : gen_div_path
    exec_buffer #(
      .ExecPacketT(div_exec_packet_t)
    ) div_exec_buffer_i (
      .clk(clk_i),
      .rst(rst_i),
      .valid_i(rr_div_io[i].valid),
      .consume_o(rr_div_io[i].consume),
      .exec_packet_i(rr_div_io[i].exec_packet),
      .ctrl_i(rr_div_buffered_io[i].ctrl),
      .ctrl_data_i(rr_div_buffered_io[i].ctrl_data),
      .valid_o(rr_div_buffered_io[i].valid),
      .consume_i(rr_div_buffered_io[i].consume),
      .exec_packet_o(rr_div_buffered_io[i].exec_packet),
      .ctrl_o(rr_div_io[i].ctrl),
      .ctrl_data_o(rr_div_io[i].ctrl_data),
      .avail_o(div_available[i])
    );

    div div_i (
      .clk(clk_i),
      .rst(rst_i),
      .exec_packet_i(rr_div_buffered_io[i]),
      .completion_packet_o(div_completion_io[i])
    );
  end

  for (genvar i = 0; i < BRU_CNT; i++) begin : gen_bru_path
    exec_buffer #(
      .ExecPacketT(bru_exec_packet_t)
    ) bru_exec_buffer_i (
      .clk(clk_i),
      .rst(rst_i),
      .valid_i(rr_bru_io[i].valid),
      .consume_o(rr_bru_io[i].consume),
      .exec_packet_i(rr_bru_io[i].exec_packet),
      .ctrl_i(rr_bru_buffered_io[i].ctrl),
      .ctrl_data_i(rr_bru_buffered_io[i].ctrl_data),
      .valid_o(rr_bru_buffered_io[i].valid),
      .consume_i(rr_bru_buffered_io[i].consume),
      .exec_packet_o(rr_bru_buffered_io[i].exec_packet),
      .ctrl_o(rr_bru_io[i].ctrl),
      .ctrl_data_o(rr_bru_io[i].ctrl_data),
      .avail_o(bru_available[i])
    );

    bru bru_i (
      .clk(clk_i),
      .rst(rst_i),
      .exec_packet_i(rr_bru_buffered_io[i]),
      .completion_packet_o(bru_completion_io[i]),
      .br_packet_o(br_exec_io[i])
    );
  end

  for (genvar i = 0; i < LSU_CNT; i++) begin : gen_lsu_path
    exec_buffer #(
      .ExecPacketT(lsu_exec_packet_t)
    ) lsu_exec_buffer_i (
      .clk(clk_i),
      .rst(rst_i),
      .valid_i(iq_lsu_io[i].valid),
      .consume_o(iq_lsu_io[i].consume),
      .exec_packet_i(iq_lsu_io[i].exec_packet),
      .ctrl_i(iq_lsu_buffered_io[i].ctrl),
      .ctrl_data_i(iq_lsu_buffered_io[i].ctrl_data),
      .valid_o(iq_lsu_buffered_io[i].valid),
      .consume_i(iq_lsu_buffered_io[i].consume),
      .exec_packet_o(iq_lsu_buffered_io[i].exec_packet),
      .ctrl_o(iq_lsu_io[i].ctrl),
      .ctrl_data_o(iq_lsu_io[i].ctrl_data),
      .avail_o(lsu_available_raw[i])
    );

    lsu lsu_i (
      .clk(clk_i),
      .rst(rst_i),
      .exec_packet_i(iq_lsu_buffered_io[i]),
      .completion_packet_o(lsu_completion_io[i]),
      .lsq_data_update_o(lsq_data_update_io[i]),
      .lsq_fwd_o(lsq_fwd_io[i]),
      .dcache_rreq_io(dcache_read_io[i])
    );
  end

  completion_buffer completion_buffer_i (
    .clk(clk_i),
    .rst(rst_i),
    .alu_completion_i(alu_completion_io),
    .mul_completion_i(mul_completion_io),
    .div_completion_i(div_completion_io),
    .bru_completion_i(bru_completion_io),
    .lsu_completion_i(lsu_completion_io),
    .head_o(completion_wb_io)
  );

  write_back write_back_i (
    .clk(clk_i),
    .rst(rst_i),
    .pipeline_ctrl_i(pipeline_ctrl_io),
    .completion_packet_i(completion_wb_io),
    .rob_complete_o(rob_complete_io),
    .preg_wreq_o(prf_write_io)
  );

  commit commit_i (
    .clk(clk_i),
    .rst(rst_i),
    .rob_cmt_req_io(rob_cmt_io),
    .lsq_cmt_req_io(lsq_cmt_io),
    .creg_wreq_o(crf_write_io),
    .rat_free_o(rat_free_io),
    .dcache_wreq_io(dcache_write_io)
  );

  creg_file creg_file_i (
    .clk_i(clk_i),
    .wreq_i(crf_write_io)
  );

  dcache dcache_i (
    .clk_i(clk_i),
    .rst_i(rst_i),
    .read_i(dcache_read_io),
    .write_i(dcache_write_io),
    .dbus_o(dbus_o)
  );

  function automatic core_common_pkg::issue_size_t get_alloc_cnt(
    input logic valid,
    input core_backend_pkg::preg_dst_t dst
  );
    return valid && dst.wen ? core_common_pkg::issue_size_t'(1) : '0;
  endfunction

endmodule

`endif
