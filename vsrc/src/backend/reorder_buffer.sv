`ifndef BACKEND_REORDER_BUFFER_SV
`define BACKEND_REORDER_BUFFER_SV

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
    input logic clk_i,
    input logic rst_i,
    // register
    input regist_i,
    input core_common_pkg::instr_word_t instr_word_i,
    input common::addr_t pc_i,
    input core_common_pkg::creg_dst_t creg_dst_i,
    input core_backend_pkg::preg_dst_t preg_dst_i,
    input core_backend_pkg::preg_dst_t stale_preg_dst_i,
    input logic is_ls_i,
    output core_backend_pkg::reorder_buffer_idx_t nxt_rob_idx_o,
    output core_backend_pkg::reorder_buffer_idx_t reorder_buffer_head_o,
    // retire
    output logic head_valid_o,
    output reorder_buffer_entry_t head_o,
    input logic head_ack_i,
    // status
    output logic full_o,
    // complete_i
    input logic complete_i,
    input core_backend_pkg::completion_packet_t completion_packet_i
);

  reorder_buffer_entry_t entries[ROB_SIZE - 1 : 0];
  logic [ROB_LOG_SIZE : 0] head_idx, tail_idx;

  assign nxt_rob_idx_o = tail_idx[ROB_LOG_SIZE-1 : 0];
  assign reorder_buffer_head_o = head_idx[ROB_LOG_SIZE-1 : 0];
  assign head_valid_o = head_idx != tail_idx;
  assign head_o = entries[head_idx[ROB_LOG_SIZE-1 : 0]];
  assign full_o = head_idx[ROB_LOG_SIZE] != tail_idx[ROB_LOG_SIZE] &&
  head_idx[ROB_LOG_SIZE - 1 : 0] == tail_idx[ROB_LOG_SIZE - 1 : 0];

  always_ff @(posedge clk_i) begin : rob_driver
    if (rst_i) begin
      head_idx <= '0;
      tail_idx <= '0;
    end else begin
      // register
      if (regist_i) begin
        entries[tail_idx[ROB_LOG_SIZE-1 : 0]] <= '{
            complete: 1'b0,
            instr_word: instr_word_i,
            pc: pc_i,
            creg_dst: creg_dst_i,
            preg_dst: preg_dst_i,
            stale_preg_dst: stale_preg_dst_i,
            dst_data: '0,
            is_ls: is_ls_i
        };
        tail_idx <= tail_idx + 1;
      end
      // complete_i
      if (complete_i) begin
        entries[completion_packet_i.reorder_buffer_idx].complete <= 1'b1;
        entries[completion_packet_i.reorder_buffer_idx].dst_data <= completion_packet_i.dst_data;
      end
      // retire
      if (head_ack_i) head_idx <= head_idx + 1;
    end
  end

  /* Log */
  always_ff @(posedge clk_i) begin : log_driver
    core_log_pkg::file_log("rob", $sformatf(
                           "rst_i=%0b regist_i=%0b complete_i=%0b head_ack_i=%0b full_o=%0b head_idx=%0d tail_idx=%0d head_valid_o=%0b head_o=%0d next=%0d\n",
                           rst_i,
                           regist_i,
                           complete_i,
                           head_ack_i,
                           full_o,
                           head_idx,
                           tail_idx,
                           head_valid_o,
                           reorder_buffer_head_o,
                           nxt_rob_idx_o
                           ));
    for (int i = 0; i < ROB_SIZE; i++)
    core_log_pkg::file_log("rob", $sformatf(
                           "entry[%0d] complete_i=%0b is_ls_i=%0b pc_i=%016h instr=%08h creg_wen=%0b creg_rd=%0d preg_wen=%0b preg_rd=%0d stale_wen=%0b stale_rd=%0d data=%016h\n",
                           i,
                           entries[i].complete,
                           entries[i].is_ls,
                           entries[i].pc,
                           entries[i].instr_word,
                           entries[i].creg_dst.wen,
                           entries[i].creg_dst.rd,
                           entries[i].preg_dst.wen,
                           entries[i].preg_dst.rd,
                           entries[i].stale_preg_dst.wen,
                           entries[i].stale_preg_dst.rd,
                           entries[i].dst_data
                           ));
  end

endmodule

`endif
