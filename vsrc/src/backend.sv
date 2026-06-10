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
  core_common_pkg::decode_packet_t decode_packet;
  core_backend_pkg::rat_dispatch_resp_t rat_dispatch_resp;
  core_backend_pkg::preg_path_t dispatch_preg_path;
  core_backend_pkg::preg_dst_t dispatch_stale_preg_dst;
  core_backend_pkg::reorder_buffer_idx_t nxt_rob_idx;
  core_backend_pkg::lsq_idx_t nxt_lsq_idx;
  issue_packet_t issue_packet;
  core_backend_pkg::rob_regist_req_t rob_regist_req;
  core_backend_pkg::lsq_regist_req_t lsq_regist_req;
  common::word_t dbus_resp_data;
  core_backend_pkg::rob_head_req_t rob_head_req;
  core_backend_pkg::rob_head_resp_t rob_head_resp;
  core_backend_pkg::reorder_buffer_entry_t rob_head;
  logic rob_head_ack;
  core_backend_pkg::creg_wreq_t creg_wreq;

  bi_com #(
      .ReqT (common::dbus_req_t),
      .RespT(common::word_t)
  ) dbus_com ();
  bi_com #(
      .ReqT (core_common_pkg::creg_path_t),
      .RespT(core_backend_pkg::rat_dispatch_resp_t)
  ) rat_dispatch_com ();
  uni_com #(.DataT(core_backend_pkg::preg_dst_t)) rat_free_com ();
  uni_com #(.DataT(core_backend_pkg::rob_regist_req_t)) rob_regist_com ();
  bi_com #(
      .ReqT (core_backend_pkg::rob_head_req_t),
      .RespT(core_backend_pkg::rob_head_resp_t)
  ) rob_head_com ();
  uni_com #(.DataT(core_backend_pkg::completion_packet_t)) rob_complete_com ();
  sig_com #(.DataT(core_backend_pkg::reorder_buffer_idx_t)) nxt_rob_idx_com ();
  sig_com #(.DataT(core_backend_pkg::reorder_buffer_idx_t)) reorder_buffer_head_com ();
  uni_com #(.DataT(core_backend_pkg::lsq_regist_req_t)) lsq_regist_com ();
  sig_com #(.DataT(core_backend_pkg::lsq_idx_t)) nxt_lsq_idx_com ();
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
  uni_com #(.DataT(core_backend_pkg::preg_wreq_t)) preg_wreq_wb_com ();
  uni_com #(.DataT(core_backend_pkg::preg_wreq_t)) preg_wreq_issue_com ();
  uni_com #(.DataT(core_backend_pkg::preg_wreq_t)) preg_wreq_file_com ();
  uni_com #(.DataT(core_backend_pkg::preg_freq_t)) preg_free_com ();
  uni_com #(.DataT(issue_packet_t)) issue_regist_com ();
  uni_com #(.DataT(core_backend_pkg::issue_select_packet_t)) issue_select_com ();
  sig_com #(.DataT(logic)) completion_buffer_full_com ();
  uni_com #(.DataT(core_backend_pkg::creg_wreq_t)) creg_wreq_com ();
  bi_com #(
      .ReqT (core_backend_pkg::mem_adapter_wreq_t),
      .RespT(core_backend_pkg::mem_adapter_wresp_t)
  ) mem_write_com ();
  bi_com #(
      .ReqT (core_backend_pkg::mem_adapter_rreq_t),
      .RespT(core_backend_pkg::mem_adapter_rresp_t)
  ) mem_read_com[LSU_CNT] ();
  uni_com #(.DataT(core_backend_pkg::lsq_sync_req_t)) lsu_lsq_sync_com[LSU_CNT] ();
  bi_com #(
      .ReqT (core_backend_pkg::lsq_fwd_req_t),
      .RespT(core_backend_pkg::lsq_fwd_resp_t)
  ) lsu_lsq_fwd_com[LSU_CNT] ();
  sig_com #(.DataT(logic)) alu_available_com[ALU_CNT] ();
  sig_com #(.DataT(logic)) mul_available_com[MUL_CNT] ();
  sig_com #(.DataT(logic)) div_available_com[DIV_CNT] ();
  sig_com #(.DataT(logic)) lsu_available_com[LSU_CNT] ();
  uni_com #(.DataT(alu_exec_packet_t)) alu_exec_com[ALU_CNT] ();
  uni_com #(.DataT(alu_exec_packet_t)) alu_buffered_exec_com[ALU_CNT] ();
  uni_com #(.DataT(mul_exec_packet_t)) mul_exec_com[MUL_CNT] ();
  uni_com #(.DataT(mul_exec_packet_t)) mul_buffered_exec_com[MUL_CNT] ();
  uni_com #(.DataT(div_exec_packet_t)) div_exec_com[DIV_CNT] ();
  uni_com #(.DataT(div_exec_packet_t)) div_buffered_exec_com[DIV_CNT] ();
  uni_com #(.DataT(lsu_exec_packet_t)) lsu_exec_com[LSU_CNT] ();
  uni_com #(.DataT(lsu_exec_packet_t)) lsu_buffered_exec_com[LSU_CNT] ();
  uni_com #(.DataT(completion_packet_t)) alu_completion_com[ALU_CNT] ();
  uni_com #(.DataT(completion_packet_t)) mul_completion_com[MUL_CNT] ();
  uni_com #(.DataT(completion_packet_t)) div_completion_com[DIV_CNT] ();
  uni_com #(.DataT(completion_packet_t)) lsu_completion_com[LSU_CNT] ();
  uni_com #(.DataT(completion_packet_t)) completion_buffer_head_com ();

  logic unused_backend_signals;

  for (genvar i = 0; i < ALU_CNT; i++) begin : gen_alu_available
    assign alu_available_com[i].data = alu_exec_com[i].ack;
  end
  for (genvar i = 0; i < MUL_CNT; i++) begin : gen_mul_available
    assign mul_available_com[i].data = mul_exec_com[i].ack;
  end
  for (genvar i = 0; i < DIV_CNT; i++) begin : gen_div_available
    assign div_available_com[i].data = div_exec_com[i].ack;
  end
  for (genvar i = 0; i < LSU_CNT; i++) begin : gen_lsu_available
    assign lsu_available_com[i].data = lsu_exec_com[i].ack;
  end

  assign decode_packet = core_common_pkg::decode_packet_t'(nxt_decode_packet_i);
  assign rat_dispatch_resp = core_backend_pkg::rat_dispatch_resp_t'(rat_dispatch_com.resp_data);
  assign dispatch_preg_path = rat_dispatch_resp.preg_path;
  assign dispatch_stale_preg_dst = rat_dispatch_resp.stale_preg_dst;
  assign nxt_rob_idx = core_backend_pkg::reorder_buffer_idx_t'(nxt_rob_idx_com.data);
  assign nxt_lsq_idx = core_backend_pkg::lsq_idx_t'(nxt_lsq_idx_com.data);
  assign dispatch_ready = rat_dispatch_com.accept && rob_regist_com.ack && issue_regist_com.ack &&
      (decode_packet.generic_instr.instr_type != core_common_pkg::INSTR_LS || lsq_regist_com.ack);
  assign nxt_decode_packet_ack_o = dispatch_ready;
  assign busy_o = !dispatch_ready || completion_buffer_full_com.data;
  assign dispatch_valid = nxt_decode_packet_valid_i && dispatch_ready;
  assign dbus_req_o = common::dbus_req_t'(dbus_com.req_data);
  assign dbus_com.accept = dbus_resp_i.addr_ok;
  assign dbus_com.done = dbus_resp_i.data_ok;
  assign dbus_resp_data = common::word_t'(dbus_resp_i.data);
  assign dbus_com.resp_data = dbus_resp_data;
  assign rob_head_req = core_backend_pkg::rob_head_req_t'(rob_head_com.req_data);
  assign rob_head_resp = core_backend_pkg::rob_head_resp_t'(rob_head_com.resp_data);
  assign rob_head = rob_head_resp.entry;
  assign rob_head_ack = rob_head_com.valid && rob_head_com.accept && rob_head_req.consume;
  assign creg_wreq = core_backend_pkg::creg_wreq_t'(creg_wreq_com.data);
  assign rat_dispatch_com.valid = dispatch_valid;
  assign rat_dispatch_com.req_data = decode_packet.reg_path;
  assign issue_packet = '{
          reg_path: dispatch_preg_path,
          rs1_ready: 1'b0,
          rs2_ready: 1'b0,
          instr: decode_packet.generic_instr,
          reorder_buffer_idx: nxt_rob_idx,
          lsq_idx: nxt_lsq_idx
      };
  assign rob_regist_req = '{
          instr_word: decode_packet.instr_word,
          pc: decode_packet.pc,
          creg_dst: decode_packet.reg_path.dst,
          preg_dst: dispatch_preg_path.dst,
          stale_preg_dst: dispatch_stale_preg_dst,
          is_ls: decode_packet.generic_instr.instr_type == core_common_pkg::INSTR_LS
      };
  assign rob_regist_com.valid = dispatch_valid;
  assign rob_regist_com.data = rob_regist_req;
  assign lsq_regist_req = '{
          instr: decode_packet.generic_instr.instr.ls_instr,
          rob_idx: nxt_rob_idx
      };
  assign lsq_regist_com.valid = dispatch_valid &&
      decode_packet.generic_instr.instr_type == core_common_pkg::INSTR_LS;
  assign lsq_regist_com.data = lsq_regist_req;
  assign issue_regist_com.valid = dispatch_valid;
  assign issue_regist_com.data = issue_packet;
  assign preg_wreq_issue_com.valid = preg_wreq_wb_com.valid;
  assign preg_wreq_issue_com.data = preg_wreq_wb_com.data;
  assign preg_wreq_file_com.valid = preg_wreq_wb_com.valid;
  assign preg_wreq_file_com.data = preg_wreq_wb_com.data;
  assign preg_wreq_wb_com.ack = preg_wreq_issue_com.ack & preg_wreq_file_com.ack;
  assign unused_backend_signals = &{1'b0, rat_dispatch_com.done, dbus_com.valid, 1'b0};

  reg_alias_table reg_alias_table_i (
      .clk_i(clk_i),
      .rst_i(rst_i),
      .dispatch_i(rat_dispatch_com),
      .free_preg_dst_i(rat_free_com)
  );

  reorder_buffer reorder_buffer_i (
      .clk_i(clk_i),
      .rst_i(rst_i),
      .regist_i(rob_regist_com),
      .head_i(rob_head_com),
      .complete_i(rob_complete_com),
      .nxt_rob_idx_o(nxt_rob_idx_com),
      .reorder_buffer_head_o(reorder_buffer_head_com)
  );

  load_store_queue load_store_queue_i (
      .clk_i(clk_i),
      .rst_i(rst_i),
      .regist_i(lsq_regist_com),
      .nxt_lsq_idx_o(nxt_lsq_idx_com),
      .head_i(lsq_head_com),
      .free_i(lsq_free_com),
      .sync_req_i(lsu_lsq_sync_com),
      .fwd_i(lsu_lsq_fwd_com)
  );

  issue_queue issue_queue_i (
      .clk_i(clk_i),
      .rst_i(rst_i),
      .preg_status_i(preg_status_com),
      .preg_wreq_i(preg_wreq_issue_com),
      .reorder_buffer_head_i(reorder_buffer_head_com),
      .regist_i(issue_regist_com),
      .issue_packet_o(issue_select_com),
      .alu_available_i(alu_available_com),
      .mul_available_i(mul_available_com),
      .div_available_i(div_available_com),
      .lsu_available_i(lsu_available_com)
  );

  reg_read reg_read_i (
      .clk_i(clk_i),
      .rst_i(rst_i),
      .issue_packet_i(issue_select_com),
      .alu_exec_o(alu_exec_com),
      .mul_exec_o(mul_exec_com),
      .div_exec_o(div_exec_com),
      .lsu_exec_o(lsu_exec_com),
      .preg_read_o(preg_read_com)
  );

  preg_file preg_file_i (
      .clk_i(clk_i),
      .rst_i(rst_i),
      .status_o(preg_status_com),
      .read_i(preg_read_com),
      .write_i(preg_wreq_file_com),
      .free_i(preg_free_com)
  );

  for (genvar i = 0; i < ALU_CNT; i++) begin : gen_alu_path
    exec_buffer #(
        .exec_packet_t(alu_exec_packet_t)
    ) alu_exec_buffer_i (
        .clk_i(clk_i),
        .rst_i(rst_i),
        .packet_in_i(alu_exec_com[i]),
        .packet_out_o(alu_buffered_exec_com[i])
    );

    alu alu_i (
        .clk_i(clk_i),
        .rst_i(rst_i),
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
        .packet_in_i(mul_exec_com[i]),
        .packet_out_o(mul_buffered_exec_com[i])
    );

    mul mul_i (
        .clk_i(clk_i),
        .rst_i(rst_i),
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
        .packet_in_i(div_exec_com[i]),
        .packet_out_o(div_buffered_exec_com[i])
    );

    div div_i (
        .clk_i(clk_i),
        .rst_i(rst_i),
        .exec_packet_i(div_buffered_exec_com[i]),
        .completion_packet_o(div_completion_com[i])
    );
  end

  for (genvar i = 0; i < LSU_CNT; i++) begin : gen_lsu_path
    exec_buffer #(
        .exec_packet_t(lsu_exec_packet_t)
    ) lsu_exec_buffer_i (
        .clk_i(clk_i),
        .rst_i(rst_i),
        .packet_in_i(lsu_exec_com[i]),
        .packet_out_o(lsu_buffered_exec_com[i])
    );

    lsu lsu_i (
        .clk_i(clk_i),
        .rst_i(rst_i),
        .exec_packet_i(lsu_buffered_exec_com[i]),
        .lsq_sync_req_o(lsu_lsq_sync_com[i]),
        .lsq_fwd_o(lsu_lsq_fwd_com[i]),
        .mem_read_o(mem_read_com[i]),
        .completion_packet_o(lsu_completion_com[i])
    );
  end

  completion_buffer completion_buffer_i (
      .clk_i(clk_i),
      .rst_i(rst_i),
      .full_o(completion_buffer_full_com),
      .alu_completion_i(alu_completion_com),
      .mul_completion_i(mul_completion_com),
      .div_completion_i(div_completion_com),
      .lsu_completion_i(lsu_completion_com),
      .head_o(completion_buffer_head_com)
  );

  write_back write_back_i (
      .clk_i(clk_i),
      .rst_i(rst_i),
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
      .mem_write_o(mem_write_com)
  );

  creg_file creg_file_i (
      .clk_i (clk_i),
      .wreq_i(creg_wreq_com)
  );

  mem_adapter mem_adapter_i (
      .clk_i  (clk_i),
      .rst_i  (rst_i),
      .dbus_o (dbus_com),
      .read_i (mem_read_com),
      .write_i(mem_write_com)
  );

endmodule

`endif
