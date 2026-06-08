`ifndef BACKEND_SV
`define BACKEND_SV

`include "include/common.sv"
`include "include/core/core_conf_pkg.sv"
`include "include/core/core_common_pkg.sv"
`include "include/core/core_backend_pkg.sv"
`include "include/core/core_log_pkg.sv"

`include "src/backend/reg_alias_table.sv"
`include "src/backend/reorder_buffer.sv"
`include "src/backend/issue_queue.sv"
`include "src/backend/preg_file.sv"
`include "src/backend/reg_read.sv"
`include "src/backend/exec_buffer.sv"
`include "src/backend/load_store_queue.sv"
`include "src/backend/fn_unit/alu.sv"
`include "src/backend/fn_unit/mul.sv"
`include "src/backend/fn_unit/div.sv"
`include "src/backend/fn_unit/lsu.sv"
`include "src/backend/completion_buffer.sv"
`include "src/backend/write_back.sv"
`include "src/backend/commit.sv"
`include "src/backend/creg_file.sv"
`include "src/backend/mem_adapter.sv"

module backend
  import core_conf_pkg::ALU_CNT;
  import core_conf_pkg::MUL_CNT;
  import core_conf_pkg::DIV_CNT;
  import core_conf_pkg::LSU_CNT;
  import core_backend_pkg::issue_packet_t;
  import core_backend_pkg::fu_lane_t;
  import core_backend_pkg::alu_exec_packet_t;
  import core_backend_pkg::mul_exec_packet_t;
  import core_backend_pkg::div_exec_packet_t;
  import core_backend_pkg::lsu_exec_packet_t;
  import core_backend_pkg::completion_packet_t;
  import core_backend_pkg::preg_rreq_t;
  import core_backend_pkg::preg_rresp_t;
(
    input logic clk_i,
    input logic rst_i,
    // data bus
    input common::dbus_resp_t dbus_resp_i,
    output common::dbus_req_t dbus_req_o,
    // from frontend
    input core_common_pkg::decode_packet_t nxt_decode_packet_i,
    input logic nxt_decode_packet_valid_i,
    output logic nxt_decode_packet_ack_o,
    // status
    output logic busy_o
);

  logic dispatch_valid;
  logic dispatch_ready;
  logic rat_full, rob_full, issue_queue_full, completion_buffer_full, lsq_full;
  core_backend_pkg::preg_path_t dispatch_preg_path;
  issue_packet_t issue_packet;
  core_backend_pkg::preg_status_t preg_status;
  core_backend_pkg::preg_wreq_t preg_wreq;
  core_backend_pkg::preg_freq_t preg_freq;
  core_backend_pkg::preg_dst_t dispatch_stale_preg_dst;
  core_backend_pkg::reorder_buffer_idx_t nxt_rob_idx;
  core_backend_pkg::reorder_buffer_idx_t reorder_buffer_head;
  core_backend_pkg::reorder_buffer_entry_t rob_head;
  logic rob_head_valid, rob_head_ack;
  core_backend_pkg::lsq_idx_t   nxt_lsq_idx;
  core_backend_pkg::lsq_idx_t   lsq_head_idx;
  core_backend_pkg::lsq_entry_t lsq_head;
  logic lsq_head_valid, lsq_head_ack;
  core_backend_pkg::creg_wreq_t creg_wreq;
  issue_packet_t selected_issue_packet;
  fu_lane_t selected_issue_packet_lane;
  logic selected_issue_packet_valid, selected_issue_packet_ack;

  preg_rreq_t preg_rreq;
  preg_rresp_t preg_rresp;

  logic alu_exec_valid[ALU_CNT - 1 : 0];
  alu_exec_packet_t alu_exec_packet[ALU_CNT - 1 : 0];
  logic alu_exec_buffer_ack[ALU_CNT - 1 : 0];
  logic alu_buffered_exec_valid[ALU_CNT - 1 : 0];
  alu_exec_packet_t alu_buffered_exec_packet[ALU_CNT - 1 : 0];
  logic mul_exec_valid[MUL_CNT - 1 : 0];
  mul_exec_packet_t mul_exec_packet[MUL_CNT - 1 : 0];
  logic mul_exec_buffer_ack[MUL_CNT - 1 : 0];
  logic mul_buffered_exec_valid[MUL_CNT - 1 : 0];
  mul_exec_packet_t mul_buffered_exec_packet[MUL_CNT - 1 : 0];
  logic div_exec_valid[DIV_CNT - 1 : 0];
  div_exec_packet_t div_exec_packet[DIV_CNT - 1 : 0];
  logic div_exec_buffer_ack[DIV_CNT - 1 : 0];
  logic div_buffered_exec_valid[DIV_CNT - 1 : 0];
  div_exec_packet_t div_buffered_exec_packet[DIV_CNT - 1 : 0];
  logic lsu_exec_valid[LSU_CNT - 1 : 0];
  lsu_exec_packet_t lsu_exec_packet[LSU_CNT - 1 : 0];
  logic lsu_exec_buffer_ack[LSU_CNT - 1 : 0];
  logic lsu_buffered_exec_valid[LSU_CNT - 1 : 0];
  lsu_exec_packet_t lsu_buffered_exec_packet[LSU_CNT - 1 : 0];

  completion_packet_t alu_completion_packet[ALU_CNT - 1 : 0];
  logic alu_completion_valid[ALU_CNT - 1 : 0];
  logic alu_completion_ack[ALU_CNT - 1 : 0];
  completion_packet_t mul_completion_packet[MUL_CNT - 1 : 0];
  logic mul_completion_valid[MUL_CNT - 1 : 0];
  logic mul_completion_ack[MUL_CNT - 1 : 0];
  completion_packet_t div_completion_packet[DIV_CNT - 1 : 0];
  logic div_completion_valid[DIV_CNT - 1 : 0];
  logic div_completion_ack[DIV_CNT - 1 : 0];
  completion_packet_t lsu_completion_packet[LSU_CNT - 1 : 0];
  logic lsu_completion_valid[LSU_CNT - 1 : 0];
  logic lsu_completion_ack[LSU_CNT - 1 : 0];
  logic alu_exec_ack[ALU_CNT - 1 : 0];
  logic mul_exec_ack[MUL_CNT - 1 : 0];
  logic div_exec_ack[DIV_CNT - 1 : 0];
  logic lsu_exec_ack[LSU_CNT - 1 : 0];
  core_backend_pkg::lsq_sync_req_t lsu_lsq_sync_req[LSU_CNT - 1 : 0];
  core_backend_pkg::lsq_fwd_req_t lsu_lsq_fwd_req[LSU_CNT - 1 : 0];
  core_backend_pkg::lsq_fwd_resp_t lsu_lsq_fwd_resp[LSU_CNT - 1 : 0];
  core_backend_pkg::mem_adapter_rreq_t mem_rreq[LSU_CNT - 1 : 0];
  core_backend_pkg::mem_adapter_rresp_t mem_rresp[LSU_CNT - 1 : 0];
  core_backend_pkg::mem_adapter_wreq_t mem_wreq;
  core_backend_pkg::mem_adapter_wresp_t mem_wresp;

  completion_packet_t completion_buffer_head;
  logic completion_buffer_head_valid;
  logic completion_buffer_head_ack;
  completion_packet_t rob_completion_packet;
  logic rob_complete_valid;
  logic unused_backend_signals;

  assign dispatch_ready = !(rat_full || rob_full || issue_queue_full ||
  (nxt_decode_packet_i.generic_instr.instr_type == core_common_pkg::INSTR_LS &&
    lsq_full));
  assign nxt_decode_packet_ack_o = dispatch_ready;
  assign busy_o = !dispatch_ready || completion_buffer_full;
  assign dispatch_valid = nxt_decode_packet_valid_i && nxt_decode_packet_ack_o;
  assign issue_packet = '{
          reg_path: dispatch_preg_path,
          rs1_ready: 1'b0,
          rs2_ready: 1'b0,
          instr: nxt_decode_packet_i.generic_instr,
          reorder_buffer_idx: nxt_rob_idx,
          lsq_idx: nxt_lsq_idx
      };
  assign preg_freq = '{
          en: rob_head_ack && rob_head.stale_preg_dst.wen,
          addr: rob_head.stale_preg_dst.rd
      };
  assign unused_backend_signals = &{1'b0, lsq_head_idx, 1'b0};

  reg_alias_table reg_alias_table_i (
      .clk_i(clk_i),
      .rst_i(rst_i),
      .regist_i(dispatch_valid),
      .free_i(rob_head_ack),
      .full_o(rat_full),
      .regist_creg_path_i(nxt_decode_packet_i.reg_path),
      .regist_preg_path_o(dispatch_preg_path),
      .regist_stale_preg_dst_o(dispatch_stale_preg_dst),
      .free_preg_dst_i(rob_head.stale_preg_dst)
  );

  reorder_buffer reorder_buffer_i (
      .clk_i(clk_i),
      .rst_i(rst_i),
      .regist_i(dispatch_valid),
      .instr_word_i(nxt_decode_packet_i.instr_word),
      .pc_i(nxt_decode_packet_i.pc),
      .creg_dst_i(nxt_decode_packet_i.reg_path.dst),
      .preg_dst_i(dispatch_preg_path.dst),
      .stale_preg_dst_i(dispatch_stale_preg_dst),
      .is_ls_i(nxt_decode_packet_i.generic_instr.instr_type == core_common_pkg::INSTR_LS),
      .nxt_rob_idx_o(nxt_rob_idx),
      .reorder_buffer_head_o(reorder_buffer_head),
      .head_valid_o(rob_head_valid),
      .head_o(rob_head),
      .head_ack_i(rob_head_ack),
      .full_o(rob_full),
      .complete_i(rob_complete_valid),
      .completion_packet_i(rob_completion_packet)
  );

  load_store_queue load_store_queue_i (
      .clk_i(clk_i),
      .rst_i(rst_i),
      .regist_i(dispatch_valid &&
    nxt_decode_packet_i.generic_instr.instr_type == core_common_pkg::INSTR_LS),
      .instr_i(nxt_decode_packet_i.generic_instr.instr.ls_instr),
      .rob_idx_i(nxt_rob_idx),
      .nxt_lsq_idx_o(nxt_lsq_idx),
      .full_o(lsq_full),
      .head_idx_o(lsq_head_idx),
      .head_valid_o(lsq_head_valid),
      .head_o(lsq_head),
      .free_head_i(lsq_head_ack),
      .sync_req_i(lsu_lsq_sync_req),
      .fwd_req_i(lsu_lsq_fwd_req),
      .fwd_resp_o(lsu_lsq_fwd_resp)
  );

  issue_queue issue_queue_i (
      .clk_i(clk_i),
      .rst_i(rst_i),
      .preg_status_i(preg_status),
      .preg_wreq_i(preg_wreq),
      .reorder_buffer_head_i(reorder_buffer_head),
      .full_o(issue_queue_full),
      .regist_i(dispatch_valid),
      .new_packet_i(issue_packet),
      .issue_packet_ack_i(selected_issue_packet_ack),
      .issue_packet_o(selected_issue_packet),
      .issue_packet_lane_o(selected_issue_packet_lane),
      .issue_packet_valid_o(selected_issue_packet_valid),
      .alu_available_i(alu_exec_buffer_ack),
      .mul_available_i(mul_exec_buffer_ack),
      .div_available_i(div_exec_buffer_ack),
      .lsu_available_i(lsu_exec_buffer_ack)
  );

  reg_read reg_read_i (
      .clk_i(clk_i),
      .rst_i(rst_i),
      .issue_packet_i(selected_issue_packet),
      .issue_packet_lane_i(selected_issue_packet_lane),
      .issue_packet_valid_i(selected_issue_packet_valid),
      .issue_packet_ack_o(selected_issue_packet_ack),
      .alu_exec_valid_o(alu_exec_valid),
      .alu_exec_packet_o(alu_exec_packet),
      .alu_exec_ack_i(alu_exec_buffer_ack),
      .mul_exec_valid_o(mul_exec_valid),
      .mul_exec_packet_o(mul_exec_packet),
      .mul_exec_ack_i(mul_exec_buffer_ack),
      .div_exec_valid_o(div_exec_valid),
      .div_exec_packet_o(div_exec_packet),
      .div_exec_ack_i(div_exec_buffer_ack),
      .lsu_exec_valid_o(lsu_exec_valid),
      .lsu_exec_packet_o(lsu_exec_packet),
      .lsu_exec_ack_i(lsu_exec_buffer_ack),
      .rreq_o(preg_rreq),
      .rresp_i(preg_rresp)
  );

  preg_file preg_file_i (
      .clk_i(clk_i),
      .rst_i(rst_i),
      .status_o(preg_status),
      .rreq_i(preg_rreq),
      .rresp_o(preg_rresp),
      .wreq_i(preg_wreq),
      .freq_i(preg_freq)
  );

  for (genvar i = 0; i < ALU_CNT; i++) begin : gen_alu_path
    exec_buffer #(
        .exec_packet_t(alu_exec_packet_t)
    ) alu_exec_buffer_i (
        .clk_i(clk_i),
        .rst_i(rst_i),
        .packet_in_i(alu_exec_packet[i]),
        .valid_i(alu_exec_valid[i]),
        .ack_in_o(alu_exec_buffer_ack[i]),
        .packet_out_o(alu_buffered_exec_packet[i]),
        .ready_o(alu_buffered_exec_valid[i]),
        .ack_i(alu_exec_ack[i])
    );

    alu alu_i (
        .clk_i(clk_i),
        .rst_i(rst_i),
        .valid_i(alu_buffered_exec_valid[i]),
        .ack_o(alu_exec_ack[i]),
        .exec_packet_i(alu_buffered_exec_packet[i]),
        .completion_packet_ack_i(alu_completion_ack[i]),
        .ready_o(alu_completion_valid[i]),
        .completion_packet_o(alu_completion_packet[i])
    );
  end

  for (genvar i = 0; i < MUL_CNT; i++) begin : gen_mul_path
    exec_buffer #(
        .exec_packet_t(mul_exec_packet_t)
    ) mul_exec_buffer_i (
        .clk_i(clk_i),
        .rst_i(rst_i),
        .packet_in_i(mul_exec_packet[i]),
        .valid_i(mul_exec_valid[i]),
        .ack_in_o(mul_exec_buffer_ack[i]),
        .packet_out_o(mul_buffered_exec_packet[i]),
        .ready_o(mul_buffered_exec_valid[i]),
        .ack_i(mul_exec_ack[i])
    );

    mul mul_i (
        .clk_i(clk_i),
        .rst_i(rst_i),
        .valid_i(mul_buffered_exec_valid[i]),
        .ack_o(mul_exec_ack[i]),
        .exec_packet_i(mul_buffered_exec_packet[i]),
        .completion_packet_ack_i(mul_completion_ack[i]),
        .ready_o(mul_completion_valid[i]),
        .completion_packet_o(mul_completion_packet[i])
    );
  end

  for (genvar i = 0; i < DIV_CNT; i++) begin : gen_div_path
    exec_buffer #(
        .exec_packet_t(div_exec_packet_t)
    ) div_exec_buffer_i (
        .clk_i(clk_i),
        .rst_i(rst_i),
        .packet_in_i(div_exec_packet[i]),
        .valid_i(div_exec_valid[i]),
        .ack_in_o(div_exec_buffer_ack[i]),
        .packet_out_o(div_buffered_exec_packet[i]),
        .ready_o(div_buffered_exec_valid[i]),
        .ack_i(div_exec_ack[i])
    );

    div div_i (
        .clk_i(clk_i),
        .rst_i(rst_i),
        .valid_i(div_buffered_exec_valid[i]),
        .ack_o(div_exec_ack[i]),
        .exec_packet_i(div_buffered_exec_packet[i]),
        .completion_packet_ack_i(div_completion_ack[i]),
        .ready_o(div_completion_valid[i]),
        .completion_packet_o(div_completion_packet[i])
    );
  end

  for (genvar i = 0; i < LSU_CNT; i++) begin : gen_lsu_path
    exec_buffer #(
        .exec_packet_t(lsu_exec_packet_t)
    ) lsu_exec_buffer_i (
        .clk_i(clk_i),
        .rst_i(rst_i),
        .packet_in_i(lsu_exec_packet[i]),
        .valid_i(lsu_exec_valid[i]),
        .ack_in_o(lsu_exec_buffer_ack[i]),
        .packet_out_o(lsu_buffered_exec_packet[i]),
        .ready_o(lsu_buffered_exec_valid[i]),
        .ack_i(lsu_exec_ack[i])
    );

    lsu lsu_i (
        .clk_i(clk_i),
        .rst_i(rst_i),
        .valid_i(lsu_buffered_exec_valid[i]),
        .exec_packet_i(lsu_buffered_exec_packet[i]),
        .ack_o(lsu_exec_ack[i]),
        .lsq_sync_req_o(lsu_lsq_sync_req[i]),
        .lsq_fwd_req_o(lsu_lsq_fwd_req[i]),
        .lsq_fwd_resp_i(lsu_lsq_fwd_resp[i]),
        .rreq_o(mem_rreq[i]),
        .rresp_i(mem_rresp[i]),
        .completion_packet_ack_i(lsu_completion_ack[i]),
        .ready_o(lsu_completion_valid[i]),
        .completion_packet_o(lsu_completion_packet[i])
    );
  end

  completion_buffer completion_buffer_i (
      .clk_i(clk_i),
      .rst_i(rst_i),
      .full_o(completion_buffer_full),
      .alu_completion_packets_i(alu_completion_packet),
      .alu_completion_valid_i(alu_completion_valid),
      .alu_completion_ack_o(alu_completion_ack),
      .mul_completion_packets_i(mul_completion_packet),
      .mul_completion_valid_i(mul_completion_valid),
      .mul_completion_ack_o(mul_completion_ack),
      .div_completion_packets_i(div_completion_packet),
      .div_completion_valid_i(div_completion_valid),
      .div_completion_ack_o(div_completion_ack),
      .lsu_completion_packets_i(lsu_completion_packet),
      .lsu_completion_valid_i(lsu_completion_valid),
      .lsu_completion_ack_o(lsu_completion_ack),
      .head_o(completion_buffer_head),
      .head_valid_o(completion_buffer_head_valid),
      .head_ack_i(completion_buffer_head_ack)
  );

  write_back write_back_i (
      .clk_i(clk_i),
      .rst_i(rst_i),
      .completion_packet_valid_i(completion_buffer_head_valid),
      .completion_packet_i(completion_buffer_head),
      .completion_packet_ack_o(completion_buffer_head_ack),
      .rob_complete_valid_o(rob_complete_valid),
      .rob_completion_packet_o(rob_completion_packet),
      .preg_wreq_o(preg_wreq)
  );

  commit commit_i (
      .clk_i(clk_i),
      .rst_i(rst_i),
      .rob_head_valid_i(rob_head_valid),
      .rob_head_i(rob_head),
      .rob_head_ack_o(rob_head_ack),
      .lsq_head_valid_i(lsq_head_valid),
      .lsq_head_i(lsq_head),
      .lsq_head_ack_o(lsq_head_ack),
      .creg_wreq_o(creg_wreq),
      .mem_wreq_o(mem_wreq),
      .mem_wresp_i(mem_wresp)
  );

  creg_file creg_file_i (
      .clk_i (clk_i),
      .wreq_i(creg_wreq)
  );

  mem_adapter mem_adapter_i (
      .clk_i(clk_i),
      .rst_i(rst_i),
      .dbus_resp_i(dbus_resp_i),
      .dbus_req_o(dbus_req_o),
      .rreq_i(mem_rreq),
      .rresp_o(mem_rresp),
      .wreq_i(mem_wreq),
      .wresp_o(mem_wresp)
  );

endmodule

`endif
