`ifndef BACKEND_REORDER_BUFFER_SV
`define BACKEND_REORDER_BUFFER_SV

`include "include/common.sv"
`include "include/core/core_conf_pkg.sv"
`include "include/core/core_common_pkg.sv"
`include "include/core/core_backend_pkg.sv"
`include "include/core/core_log_pkg.sv"
`include "src/bi_com.sv"
`include "src/sig_com.sv"
`include "src/uni_com.sv"

module reorder_buffer
  import core_conf_pkg::ROB_LOG_SIZE;
  import core_conf_pkg::ROB_SIZE;
  import core_backend_pkg::reorder_buffer_entry_t;
  import core_backend_pkg::rob_regist_req_t;
  import core_backend_pkg::rob_regist_resp_t;
  import core_backend_pkg::rob_head_req_t;
  import core_backend_pkg::rob_head_resp_t;
  import core_backend_pkg::completion_packet_t;
(
    input logic clk_i,
    input logic rst_i,
    bi_com.resp regist_i,
    bi_com.resp head_i,
    uni_com.dst complete_i,
    sig_com.src tail_o,
    uni_com.dst recover_i,
    sig_com.src reorder_buffer_head_o
);

  reorder_buffer_entry_t entries[ROB_SIZE - 1 : 0];
  logic [ROB_LOG_SIZE : 0] head_idx, tail_idx;
  rob_regist_req_t regist_req;
  rob_regist_resp_t regist_resp;
  rob_head_req_t head_req;
  rob_head_resp_t head_resp;
  completion_packet_t completion_packet;
  core_backend_pkg::reorder_buffer_ptr_t recover_tail;
  logic [ROB_LOG_SIZE - 1 : 0] completion_entry_idx;
  logic completion_match;
  logic full, head_valid;

  assign regist_req = rob_regist_req_t'(regist_i.req_data);
  assign head_req = rob_head_req_t'(head_i.req_data);
  assign completion_packet = completion_packet_t'(complete_i.data);
  assign recover_tail = core_backend_pkg::reorder_buffer_ptr_t'(recover_i.data);
  assign reorder_buffer_head_o.data = head_idx;
  assign completion_entry_idx = completion_packet.reorder_buffer_idx[ROB_LOG_SIZE-1 : 0];
  assign completion_match =
      entries[completion_entry_idx].idx == completion_packet.reorder_buffer_idx;
  assign tail_o.data = tail_idx;
  assign head_valid = head_idx != tail_idx;
  assign full = head_idx[ROB_LOG_SIZE] != tail_idx[ROB_LOG_SIZE] &&
  head_idx[ROB_LOG_SIZE - 1 : 0] == tail_idx[ROB_LOG_SIZE - 1 : 0];
  assign regist_i.accept = !full;
  assign regist_i.done = !full;
  assign regist_resp = '{idx: tail_idx};
  assign regist_i.resp_data = regist_resp;
  assign head_i.accept = head_valid;
  assign head_i.done = head_valid;
  assign head_resp = '{
          idx: head_idx,
          entry: head_valid ? entries[head_idx[ROB_LOG_SIZE-1 : 0]] : '0
      };
  assign head_i.resp_data = head_resp;
  assign complete_i.consume = complete_i.valid;
  assign recover_i.consume = recover_i.valid;

  always_ff @(posedge clk_i) begin : rob_driver
    if (rst_i) begin
      head_idx <= '0;
      tail_idx <= '0;
    end else if (recover_i.valid) begin
      tail_idx <= recover_tail;
      if (complete_i.valid && completion_match) begin
        entries[completion_entry_idx].complete <= 1'b1;
        entries[completion_entry_idx].dst_data <= completion_packet.dst_data;
      end
      if (head_i.valid && head_i.accept && head_req.consume) begin
        head_idx <= head_idx + 1;
      end
    end else begin
      // register
      if (regist_i.valid && regist_i.accept) begin
        entries[tail_idx[ROB_LOG_SIZE-1 : 0]] <= '{
            idx: tail_idx,
            complete: 1'b0,
            instr_word: regist_req.instr_word,
            pc: regist_req.pc,
            creg_dst: regist_req.creg_dst,
            preg_dst: regist_req.preg_dst,
            stale_preg_dst: regist_req.stale_preg_dst,
            dst_data: '0,
            is_ls: regist_req.is_ls
        };
        tail_idx <= tail_idx + 1;
      end
      // complete_i
      if (complete_i.valid && completion_match) begin
        entries[completion_entry_idx].complete <= 1'b1;
        entries[completion_entry_idx].dst_data <= completion_packet.dst_data;
      end
      // retire
      if (head_i.valid && head_i.accept && head_req.consume) head_idx <= head_idx + 1;
    end
  end

  /* Log */
  always_ff @(posedge clk_i) begin : log_driver
    core_log_pkg::file_log("rob", $sformatf(
                           "rst_i=%0b regist_i=%0b complete_i=%0b complete_match=%0b complete_idx=%0d head_ack_i=%0b full_o=%0b head_idx=%0d tail_idx=%0d head_valid_o=%0b head_o=%0d next=%0d\n",
                           rst_i,
                           regist_i.valid,
                           complete_i.valid,
                           completion_match,
                           completion_packet.reorder_buffer_idx,
                           head_i.valid && head_i.accept && head_req.consume,
                           full,
                           head_idx,
                           tail_idx,
                           head_valid,
                           reorder_buffer_head_o.data,
                           regist_resp.idx
                           ));
    for (int i = 0; i < ROB_SIZE; i++)
    core_log_pkg::file_log("rob", $sformatf(
                           "entry[%0d] idx=%0d complete_i=%0b is_ls_i=%0b pc_i=%016h instr=%08h creg_wen=%0b creg_rd=%0d preg_wen=%0b preg_rd=%0d stale_wen=%0b stale_rd=%0d data=%016h\n",
                           i,
                           entries[i].idx,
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
