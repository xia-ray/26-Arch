`ifndef __BACKEND_SV
`define __BACKEND_SV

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
  input clk, rst,
  // data bus
  input common::dbus_resp_t dbus_resp,
  output common::dbus_req_t dbus_req,
  // from frontend
  input core_common_pkg::decode_packet_t nxt_decode_packet,
  input logic nxt_decode_packet_valid,
  output logic nxt_decode_packet_ack,
  // status
  output logic busy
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
core_backend_pkg::lsq_idx_t nxt_lsq_idx;
core_backend_pkg::lsq_idx_t lsq_head_idx;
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
  (nxt_decode_packet.generic_instr.instr_type == core_common_pkg::INSTR_LS &&
    lsq_full));
assign nxt_decode_packet_ack = dispatch_ready;
assign busy = !dispatch_ready || completion_buffer_full;
assign dispatch_valid = nxt_decode_packet_valid && nxt_decode_packet_ack;
assign issue_packet = '{
  reg_path:           dispatch_preg_path,
  rs1_ready:          1'b0,
  rs2_ready:          1'b0,
  instr:              nxt_decode_packet.generic_instr,
  reorder_buffer_idx: nxt_rob_idx,
  lsq_idx:            nxt_lsq_idx
};
assign preg_freq = '{
  en:   rob_head_ack && rob_head.stale_preg_dst.wen,
  addr: rob_head.stale_preg_dst.rd
};
assign unused_backend_signals = &{1'b0, lsq_head_idx, 1'b0};

reg_alias_table reg_alias_table_inst(
  .clk(clk),
  .rst(rst),
  .regist(dispatch_valid),
  .free(rob_head_ack),
  .full(rat_full),
  .regist_creg_path(nxt_decode_packet.reg_path),
  .regist_preg_path(dispatch_preg_path),
  .regist_stale_preg_dst(dispatch_stale_preg_dst),
  .free_preg_dst(rob_head.stale_preg_dst)
);

reorder_buffer reorder_buffer_inst(
  .clk(clk),
  .rst(rst),
  .regist(dispatch_valid),
  .instr_word(nxt_decode_packet.instr_word),
  .pc(nxt_decode_packet.pc),
  .creg_dst(nxt_decode_packet.reg_path.dst),
  .preg_dst(dispatch_preg_path.dst),
  .stale_preg_dst(dispatch_stale_preg_dst),
  .is_ls(nxt_decode_packet.generic_instr.instr_type == core_common_pkg::INSTR_LS),
  .nxt_rob_idx(nxt_rob_idx),
  .reorder_buffer_head(reorder_buffer_head),
  .head_valid(rob_head_valid),
  .head(rob_head),
  .head_ack(rob_head_ack),
  .full(rob_full),
  .complete(rob_complete_valid),
  .completion_packet(rob_completion_packet)
);

load_store_queue load_store_queue_inst(
  .clk(clk),
  .rst(rst),
  .regist(dispatch_valid &&
    nxt_decode_packet.generic_instr.instr_type == core_common_pkg::INSTR_LS),
  .instr(nxt_decode_packet.generic_instr.instr.ls_instr),
  .rob_idx(nxt_rob_idx),
  .nxt_lsq_idx(nxt_lsq_idx),
  .full(lsq_full),
  .head_idx(lsq_head_idx),
  .head_valid(lsq_head_valid),
  .head(lsq_head),
  .free_head(lsq_head_ack),
  .sync_req(lsu_lsq_sync_req),
  .fwd_req(lsu_lsq_fwd_req),
  .fwd_resp(lsu_lsq_fwd_resp)
);

issue_queue issue_queue_inst(
  .clk(clk),
  .rst(rst),
  .preg_status(preg_status),
  .preg_wreq(preg_wreq),
  .reorder_buffer_head(reorder_buffer_head),
  .full(issue_queue_full),
  .regist(dispatch_valid),
  .new_packet(issue_packet),
  .issue_packet_ack(selected_issue_packet_ack),
  .issue_packet(selected_issue_packet),
  .issue_packet_lane(selected_issue_packet_lane),
  .issue_packet_valid(selected_issue_packet_valid),
  .alu_available(alu_exec_buffer_ack),
  .mul_available(mul_exec_buffer_ack),
  .div_available(div_exec_buffer_ack),
  .lsu_available(lsu_exec_buffer_ack)
);

reg_read reg_read_inst(
  .clk(clk),
  .rst(rst),
  .issue_packet(selected_issue_packet),
  .issue_packet_lane(selected_issue_packet_lane),
  .issue_packet_valid(selected_issue_packet_valid),
  .issue_packet_ack(selected_issue_packet_ack),
  .alu_exec_valid(alu_exec_valid),
  .alu_exec_packet(alu_exec_packet),
  .alu_exec_ack(alu_exec_buffer_ack),
  .mul_exec_valid(mul_exec_valid),
  .mul_exec_packet(mul_exec_packet),
  .mul_exec_ack(mul_exec_buffer_ack),
  .div_exec_valid(div_exec_valid),
  .div_exec_packet(div_exec_packet),
  .div_exec_ack(div_exec_buffer_ack),
  .lsu_exec_valid(lsu_exec_valid),
  .lsu_exec_packet(lsu_exec_packet),
  .lsu_exec_ack(lsu_exec_buffer_ack),
  .rreq(preg_rreq),
  .rresp(preg_rresp)
);

preg_file preg_file_inst(
  .clk(clk),
  .rst(rst),
  .status(preg_status),
  .rreq(preg_rreq),
  .rresp(preg_rresp),
  .wreq(preg_wreq),
  .freq(preg_freq)
);

for (genvar i = 0; i < ALU_CNT; i++) begin : alu_path
  exec_buffer #(
    .exec_packet_t(alu_exec_packet_t)
  ) alu_exec_buffer_inst(
    .clk(clk),
    .rst(rst),
    .packet_in(alu_exec_packet[i]),
    .valid(alu_exec_valid[i]),
    .ack_in(alu_exec_buffer_ack[i]),
    .packet_out(alu_buffered_exec_packet[i]),
    .ready(alu_buffered_exec_valid[i]),
    .ack(alu_exec_ack[i])
  );

  alu alu_inst(
    .clk(clk),
    .rst(rst),
    .valid(alu_buffered_exec_valid[i]),
    .ack(alu_exec_ack[i]),
    .exec_packet(alu_buffered_exec_packet[i]),
    .completion_packet_ack(alu_completion_ack[i]),
    .ready(alu_completion_valid[i]),
    .completion_packet(alu_completion_packet[i])
  );
end

for (genvar i = 0; i < MUL_CNT; i++) begin : mul_path
  exec_buffer #(
    .exec_packet_t(mul_exec_packet_t)
  ) mul_exec_buffer_inst(
    .clk(clk),
    .rst(rst),
    .packet_in(mul_exec_packet[i]),
    .valid(mul_exec_valid[i]),
    .ack_in(mul_exec_buffer_ack[i]),
    .packet_out(mul_buffered_exec_packet[i]),
    .ready(mul_buffered_exec_valid[i]),
    .ack(mul_exec_ack[i])
  );

  mul mul_inst(
    .clk(clk),
    .rst(rst),
    .valid(mul_buffered_exec_valid[i]),
    .ack(mul_exec_ack[i]),
    .exec_packet(mul_buffered_exec_packet[i]),
    .completion_packet_ack(mul_completion_ack[i]),
    .ready(mul_completion_valid[i]),
    .completion_packet(mul_completion_packet[i])
  );
end

for (genvar i = 0; i < DIV_CNT; i++) begin : div_path
  exec_buffer #(
    .exec_packet_t(div_exec_packet_t)
  ) div_exec_buffer_inst(
    .clk(clk),
    .rst(rst),
    .packet_in(div_exec_packet[i]),
    .valid(div_exec_valid[i]),
    .ack_in(div_exec_buffer_ack[i]),
    .packet_out(div_buffered_exec_packet[i]),
    .ready(div_buffered_exec_valid[i]),
    .ack(div_exec_ack[i])
  );

  div div_inst(
    .clk(clk),
    .rst(rst),
    .valid(div_buffered_exec_valid[i]),
    .ack(div_exec_ack[i]),
    .exec_packet(div_buffered_exec_packet[i]),
    .completion_packet_ack(div_completion_ack[i]),
    .ready(div_completion_valid[i]),
    .completion_packet(div_completion_packet[i])
  );
end

for (genvar i = 0; i < LSU_CNT; i++) begin : lsu_path
  exec_buffer #(
    .exec_packet_t(lsu_exec_packet_t)
  ) lsu_exec_buffer_inst(
    .clk(clk),
    .rst(rst),
    .packet_in(lsu_exec_packet[i]),
    .valid(lsu_exec_valid[i]),
    .ack_in(lsu_exec_buffer_ack[i]),
    .packet_out(lsu_buffered_exec_packet[i]),
    .ready(lsu_buffered_exec_valid[i]),
    .ack(lsu_exec_ack[i])
  );

  lsu lsu_inst(
    .clk(clk),
    .rst(rst),
    .valid(lsu_buffered_exec_valid[i]),
    .exec_packet(lsu_buffered_exec_packet[i]),
    .ack(lsu_exec_ack[i]),
    .lsq_sync_req(lsu_lsq_sync_req[i]),
    .lsq_fwd_req(lsu_lsq_fwd_req[i]),
    .lsq_fwd_resp(lsu_lsq_fwd_resp[i]),
    .rreq(mem_rreq[i]),
    .rresp(mem_rresp[i]),
    .completion_packet_ack(lsu_completion_ack[i]),
    .ready(lsu_completion_valid[i]),
    .completion_packet(lsu_completion_packet[i])
  );
end

completion_buffer completion_buffer_inst(
  .clk(clk),
  .rst(rst),
  .full(completion_buffer_full),
  .alu_completion_packets(alu_completion_packet),
  .alu_completion_valid(alu_completion_valid),
  .alu_completion_ack(alu_completion_ack),
  .mul_completion_packets(mul_completion_packet),
  .mul_completion_valid(mul_completion_valid),
  .mul_completion_ack(mul_completion_ack),
  .div_completion_packets(div_completion_packet),
  .div_completion_valid(div_completion_valid),
  .div_completion_ack(div_completion_ack),
  .lsu_completion_packets(lsu_completion_packet),
  .lsu_completion_valid(lsu_completion_valid),
  .lsu_completion_ack(lsu_completion_ack),
  .head(completion_buffer_head),
  .head_valid(completion_buffer_head_valid),
  .head_ack(completion_buffer_head_ack)
);

write_back write_back_inst(
  .clk(clk),
  .rst(rst),
  .completion_packet_valid(completion_buffer_head_valid),
  .completion_packet(completion_buffer_head),
  .completion_packet_ack(completion_buffer_head_ack),
  .rob_complete_valid(rob_complete_valid),
  .rob_completion_packet(rob_completion_packet),
  .preg_wreq(preg_wreq)
);

commit commit_inst(
  .clk(clk),
  .rst(rst),
  .rob_head_valid(rob_head_valid),
  .rob_head(rob_head),
  .rob_head_ack(rob_head_ack),
  .lsq_head_valid(lsq_head_valid),
  .lsq_head(lsq_head),
  .lsq_head_ack(lsq_head_ack),
  .creg_wreq(creg_wreq),
  .mem_wreq(mem_wreq),
  .mem_wresp(mem_wresp)
);

creg_file creg_file_inst(
  .clk(clk),
  .wreq(creg_wreq)
);

mem_adapter mem_adapter_inst(
  .clk(clk),
  .rst(rst),
  .dbus_resp(dbus_resp),
  .dbus_req(dbus_req),
  .rreq(mem_rreq),
  .rresp(mem_rresp),
  .wreq(mem_wreq),
  .wresp(mem_wresp)
);

endmodule

`endif
