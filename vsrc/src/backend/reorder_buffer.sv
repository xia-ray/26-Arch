`ifndef __BACKEND_REORDER_BUFFER_SV
`define __BACKEND_REORDER_BUFFER_SV

`include "include/common.sv"
`include "include/core/core_conf_pkg.sv"
`include "include/core/core_common_pkg.sv"
`include "include/core/core_backend_pkg.sv"
`include "include/core/core_log_pkg.sv"

module reorder_buffer
import core_conf_pkg::ROB_LOG_SIZE;
import core_conf_pkg::ROB_SIZE;
import core_backend_pkg::reorder_buffer_entry_t;
(
  input logic clk, rst,
  // register
  input regist,
  input core_common_pkg::instr_word_t instr_word,
  input common::addr_t pc,
  input core_common_pkg::creg_dst_t creg_dst,
  input core_backend_pkg::preg_dst_t preg_dst,
  input core_backend_pkg::preg_dst_t stale_preg_dst,
  input logic is_ls,
  output core_backend_pkg::reorder_buffer_idx_t nxt_rob_idx,
  output core_backend_pkg::reorder_buffer_idx_t reorder_buffer_head,
  // retire
  output logic head_valid,
  output reorder_buffer_entry_t head,
  input logic head_ack,
  // status
  output logic full,
  // complete
  input logic complete,
  input core_backend_pkg::completion_packet_t completion_packet
);

reorder_buffer_entry_t entries [ROB_SIZE - 1 : 0];
logic[ROB_LOG_SIZE : 0] head_idx, tail_idx;

assign nxt_rob_idx = tail_idx[ROB_LOG_SIZE - 1 : 0];
assign reorder_buffer_head = head_idx[ROB_LOG_SIZE - 1 : 0];
assign head_valid = head_idx != tail_idx;
assign head = entries[head_idx[ROB_LOG_SIZE - 1 : 0]];
assign full = head_idx[ROB_LOG_SIZE] != tail_idx[ROB_LOG_SIZE] &&
  head_idx[ROB_LOG_SIZE - 1 : 0] == tail_idx[ROB_LOG_SIZE - 1 : 0];

always_ff @(posedge clk) begin : rob_driver
  if (rst) begin
    head_idx <= '0;
    tail_idx <= '0;
  end else begin
    // register
    if (regist) begin
      entries[tail_idx[ROB_LOG_SIZE - 1 : 0]] <= '{
        complete:   1'b0,
        instr_word: instr_word,
        pc:         pc,
        creg_dst:   creg_dst,
        preg_dst:   preg_dst,
        stale_preg_dst: stale_preg_dst,
        dst_data:   '0,
        is_ls:      is_ls
      };
      tail_idx <= tail_idx + 1;
    end
    // complete
    if (complete) begin
      entries[completion_packet.reorder_buffer_idx].complete <= 1'b1;
      entries[completion_packet.reorder_buffer_idx].dst_data <=
        completion_packet.dst_data;
    end
    // retire
    if (head_ack)
      head_idx <= head_idx + 1;
  end
end

/* Log */
always_ff @(posedge clk) begin : log_driver
  core_log_pkg::file_log("rob", $sformatf(
    "rst=%0b regist=%0b complete=%0b head_ack=%0b full=%0b head_idx=%0d tail_idx=%0d head_valid=%0b head=%0d next=%0d\n",
    rst, regist, complete, head_ack, full, head_idx, tail_idx,
    head_valid, reorder_buffer_head, nxt_rob_idx));
  for (int i = 0; i < ROB_SIZE; i++)
    core_log_pkg::file_log("rob", $sformatf(
      "entry[%0d] complete=%0b is_ls=%0b pc=%016h instr=%08h creg_wen=%0b creg_rd=%0d preg_wen=%0b preg_rd=%0d stale_wen=%0b stale_rd=%0d data=%016h\n",
      i, entries[i].complete, entries[i].is_ls,
      entries[i].pc, entries[i].instr_word,
      entries[i].creg_dst.wen, entries[i].creg_dst.rd,
      entries[i].preg_dst.wen, entries[i].preg_dst.rd,
      entries[i].stale_preg_dst.wen, entries[i].stale_preg_dst.rd,
      entries[i].dst_data));
end

endmodule

`endif
