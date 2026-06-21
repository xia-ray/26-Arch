`ifndef BACKEND_REORDER_BUFFER_SV
`define BACKEND_REORDER_BUFFER_SV

`include "include/core/core_conf_pkg.sv"
`include "include/core/core_common_pkg.sv"
`include "include/core/core_backend_pkg.sv"
`include "include/core/core_log_pkg.sv"

`include "src/backend/interface.sv"

module reorder_buffer
  import core_conf_pkg::ROB_SIZE;
  import core_backend_pkg::rob_entry_t;
(
    input logic clk, rst,
    rob_dispatch.resp dispatch_resp_io,
    output core_backend_pkg::rob_ptr_t head_ptr,
    output core_backend_pkg::rob_ptr_t tail_ptr,
    rob_complete.receive complete_i,
    rob_cmt.resp cmt_resp_io,
    rob_recover.receive recover_i
);

  rob_entry_t entries_d[ROB_SIZE];
  rob_entry_t entries_q[ROB_SIZE];
  core_backend_pkg::rob_ptr_t head_ptr_d, head_ptr_q;
  core_backend_pkg::rob_ptr_t tail_ptr_d, tail_ptr_q;
  core_backend_pkg::rob_size_t count_d, count_q;

  assign head_ptr = head_ptr_q;
  assign tail_ptr = tail_ptr_q;
  assign dispatch_resp_io.free_cnt = core_backend_pkg::rob_size_t'(ROB_SIZE) - count_q;
  assign dispatch_resp_io.next_idx = tail_ptr_q[core_conf_pkg::ROB_LOG_SIZE - 1 : 0];

  always_comb begin
    // default
    entries_d = entries_q;
    head_ptr_d = head_ptr_q;
    tail_ptr_d = tail_ptr_q;
    count_d = count_q;
    cmt_resp_io.valid_cnt = '0;
    cmt_resp_io.entries = '{default: '0};

    // normal dataflow
    cmt_resp_io.valid_cnt = get_head_cnt(count_q);
    for (int i = 0; i < core_conf_pkg::ISSUE_WIDTH; i++) begin
      if (core_backend_pkg::rob_size_t'(i) < count_q) begin
        cmt_resp_io.entries[i] =
            entries_q[head_ptr_q[core_conf_pkg::ROB_LOG_SIZE - 1 : 0] + core_backend_pkg::rob_idx_t'(i)];
      end
    end

    for (int i = 0; i < core_conf_pkg::ISSUE_WIDTH; i++) begin
      if (dispatch_resp_io.valid[i]) begin
        entries_d[tail_ptr_d[core_conf_pkg::ROB_LOG_SIZE - 1 : 0]] =
            make_entry(
              tail_ptr_d[core_conf_pkg::ROB_LOG_SIZE - 1 : 0],
              dispatch_resp_io.instr_packet[i],
              dispatch_resp_io.preg_dst[i],
              dispatch_resp_io.stale_preg_dst[i]
            );
        tail_ptr_d++;
        count_d++;
      end
    end

    for (int i = 0; i < core_conf_pkg::ISSUE_WIDTH; i++) begin
      if (core_common_pkg::issue_size_t'(i) < complete_i.valid_cnt) begin
        entries_d[complete_i.rob_indices[i]].complete = 1'b1;
        entries_d[complete_i.rob_indices[i]].dst_data = complete_i.dst_data[i];
      end
    end

    for (int i = 0; i < core_conf_pkg::ISSUE_WIDTH; i++) begin
      if (core_common_pkg::issue_size_t'(i) < cmt_resp_io.cmt_cnt && count_d != '0) begin
        entries_d[head_ptr_d[core_conf_pkg::ROB_LOG_SIZE - 1 : 0]] = '0;
        head_ptr_d++;
        count_d--;
      end
    end

    // control overwrite
    if (recover_i.valid) begin
      tail_ptr_d = recover_i.rob_tail;
      count_d = recover_i.rob_tail - head_ptr_q;
    end
  end

  always_ff @(posedge clk) begin
    if (rst) begin
      entries_q <= '{default: '0};
      head_ptr_q <= '0;
      tail_ptr_q <= '0;
      count_q <= '0;
    end else begin
      entries_q <= entries_d;
      head_ptr_q <= head_ptr_d;
      tail_ptr_q <= tail_ptr_d;
      count_q <= count_d;
    end
  end

  function automatic rob_entry_t make_entry(
    input core_backend_pkg::rob_idx_t idx,
    input core_common_pkg::instr_packet_t instr_packet,
    input core_backend_pkg::preg_dst_t preg_dst,
    input core_backend_pkg::preg_dst_t stale_preg_dst
  );
    return '{
      idx: idx,
      complete: 1'b0,
      instr_word: instr_packet.instr_word,
      pc: instr_packet.pc,
      creg_dst: instr_packet.reg_path.dst,
      preg_dst: preg_dst,
      stale_preg_dst: stale_preg_dst,
      dst_data: '0,
      is_ls: instr_packet.generic_instr.instr_type == core_common_pkg::INSTR_LS
    };
  endfunction

  function automatic core_common_pkg::issue_size_t get_head_cnt(
    input core_backend_pkg::rob_size_t count
  );
    return int'(count) < core_conf_pkg::ISSUE_WIDTH ?
        core_common_pkg::issue_size_t'(count) :
        core_common_pkg::issue_size_t'(core_conf_pkg::ISSUE_WIDTH);
  endfunction

  always_ff @(posedge clk) begin
    if (!rst) begin
      core_log_pkg::file_log(
        "reorder_buffer",
        $sformatf(
          "count=%0d count_d=%0d head=%0d tail=%0d dispatch_valid=%0b complete_cnt=%0d cmt_valid=%0d cmt_cnt=%0d recover=%0b\n",
          count_q,
          count_d,
          head_ptr_q,
          tail_ptr_q,
          dispatch_resp_io.valid,
          complete_i.valid_cnt,
          cmt_resp_io.valid_cnt,
          cmt_resp_io.cmt_cnt,
          recover_i.valid
        )
      );
    end
  end

endmodule

`endif
