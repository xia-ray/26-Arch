`ifndef BACKEND_REORDER_BUFFER_SV
`define BACKEND_REORDER_BUFFER_SV

`ifdef VERILATOR
`include "include/core/core_conf_pkg.sv"
`include "include/core/core_common_pkg.sv"
`include "include/core/core_backend_pkg.sv"
`include "include/core/core_log_pkg.sv"

`include "src/backend/interface.sv"
`endif

module reorder_buffer
  import core_conf_pkg::ROB_SIZE;
  import core_backend_pkg::rob_entry_t;
(
    input logic clk, rst,
    rob_dispatch.resp dispatch_resp_io,
    output core_backend_pkg::rob_ptr_t head_ptr,
    pipeline_ctrl.receive pipeline_ctrl_i,
    rob_complete.receive complete_i,
    rob_cmt.resp cmt_resp_io
);

  rob_entry_t entries_d[ROB_SIZE];
  rob_entry_t entries_q[ROB_SIZE];
  core_backend_pkg::rob_ptr_t head_ptr_d, head_ptr_q;
  core_backend_pkg::rob_ptr_t tail_ptr_d, tail_ptr_q;
  core_backend_pkg::rob_size_t count_d, count_q;

`ifndef SYNTHESIS
  longint unsigned perf_cycle_cnt;
  longint unsigned perf_dispatch_cnt;
  longint unsigned perf_complete_cnt;
  longint unsigned perf_commit_cnt;
  longint unsigned perf_full_cycle_cnt;
  longint unsigned perf_head_incomplete_cnt;
  longint unsigned perf_head_incomplete_ls_cnt;
  longint unsigned perf_head_incomplete_br_cnt;
  longint unsigned perf_head_incomplete_other_cnt;
  longint unsigned perf_head_age_sum;
  longint unsigned perf_head_age_max;
  longint unsigned perf_head_blocked_young_complete_sum;
  longint unsigned perf_head_blocked_young_complete_max;
  longint unsigned perf_complete_entry_cycles;
  longint unsigned perf_occupancy_cycles;
  longint unsigned perf_dispatch_cycle[ROB_SIZE];
`endif

  assign head_ptr = head_ptr_q;
  assign dispatch_resp_io.free_cnt = core_backend_pkg::rob_size_t'(ROB_SIZE) - count_q;
  assign dispatch_resp_io.next_idx = tail_ptr_q[core_conf_pkg::ROB_LOG_SIZE - 1 : 0];

  always_comb begin
    // default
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

    // control overwrite
  end

  always_comb begin
    // default
    entries_d = entries_q;
    head_ptr_d = head_ptr_q;
    tail_ptr_d = tail_ptr_q;
    count_d = count_q;

    // normal dataflow
    for (int i = 0; i < core_conf_pkg::ISSUE_WIDTH; i++) begin
      if (dispatch_resp_io.valid[i]) begin
        entries_d[tail_ptr_d[core_conf_pkg::ROB_LOG_SIZE - 1 : 0]] =
            make_entry(
              tail_ptr_d[core_conf_pkg::ROB_LOG_SIZE - 1 : 0],
              dispatch_resp_io.instr_packet[i],
              dispatch_resp_io.preg_dst[i],
              dispatch_resp_io.stale_preg_dst[i],
              dispatch_resp_io.instr_mask[i]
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
    if (pipeline_ctrl_i.valid) begin
      for (int i = 0; i < ROB_SIZE; i++) begin
        entries_d[i].instr_mask =
            core_backend_pkg::ctrl_apply_mask(pipeline_ctrl_i.ctrl, entries_d[i].instr_mask);
      end
      if (pipeline_ctrl_i.ctrl.ctrl_type == core_backend_pkg::CTRL_FLUSH) begin
        count_d = get_retained_count(
          entries_d,
          head_ptr_d,
          count_d,
          pipeline_ctrl_i.ctrl.spec_mask
        );
        tail_ptr_d = head_ptr_d + core_backend_pkg::rob_ptr_t'(count_d);
      end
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

`ifndef SYNTHESIS
  always_ff @(posedge clk) begin
    int unsigned dispatch_cnt;
    int unsigned complete_entry_cnt;
    int unsigned young_complete_cnt;
    longint unsigned head_age;
    core_backend_pkg::rob_idx_t head_idx;
    core_backend_pkg::rob_idx_t entry_idx;

    dispatch_cnt = 0;
    complete_entry_cnt = 0;
    young_complete_cnt = 0;
    head_age = '0;
    head_idx = head_ptr_q[core_conf_pkg::ROB_LOG_SIZE - 1 : 0];
    for (int i = 0; i < core_conf_pkg::ISSUE_WIDTH; i++) begin
      dispatch_cnt += int'(dispatch_resp_io.valid[i]);
    end
    for (int i = 0; i < ROB_SIZE; i++) begin
      if (core_backend_pkg::rob_size_t'(i) < count_q) begin
        entry_idx = core_backend_pkg::rob_idx_t'(
          head_ptr_q[core_conf_pkg::ROB_LOG_SIZE - 1 : 0] + core_backend_pkg::rob_idx_t'(i)
        );
        complete_entry_cnt += int'(entries_q[entry_idx].complete);
        if (i != 0) begin
          young_complete_cnt += int'(entries_q[entry_idx].complete);
        end
      end
    end
    if (count_q != '0 && !entries_q[head_idx].complete) begin
      head_age = perf_cycle_cnt - perf_dispatch_cycle[head_idx];
    end

    if (rst) begin
      perf_cycle_cnt <= '0;
      perf_dispatch_cnt <= '0;
      perf_complete_cnt <= '0;
      perf_commit_cnt <= '0;
      perf_full_cycle_cnt <= '0;
      perf_head_incomplete_cnt <= '0;
      perf_head_incomplete_ls_cnt <= '0;
      perf_head_incomplete_br_cnt <= '0;
      perf_head_incomplete_other_cnt <= '0;
      perf_head_age_sum <= '0;
      perf_head_age_max <= '0;
      perf_head_blocked_young_complete_sum <= '0;
      perf_head_blocked_young_complete_max <= '0;
      perf_complete_entry_cycles <= '0;
      perf_occupancy_cycles <= '0;
      perf_dispatch_cycle <= '{default: '0};
    end else begin
      perf_cycle_cnt <= perf_cycle_cnt + 1;
      perf_dispatch_cnt <= perf_dispatch_cnt + longint'(dispatch_cnt);
      perf_complete_cnt <= perf_complete_cnt + longint'(complete_i.valid_cnt);
      perf_commit_cnt <= perf_commit_cnt + longint'(cmt_resp_io.cmt_cnt);
      perf_full_cycle_cnt <= perf_full_cycle_cnt + longint'(count_q == core_backend_pkg::rob_size_t'(ROB_SIZE));
      perf_complete_entry_cycles <= perf_complete_entry_cycles + longint'(complete_entry_cnt);
      perf_occupancy_cycles <= perf_occupancy_cycles + longint'(count_q);
      for (int i = 0; i < core_conf_pkg::ISSUE_WIDTH; i++) begin
        if (dispatch_resp_io.valid[i]) begin
          perf_dispatch_cycle[
            core_backend_pkg::rob_idx_t'(
              tail_ptr_q[core_conf_pkg::ROB_LOG_SIZE - 1 : 0] + core_backend_pkg::rob_idx_t'(i)
            )
          ] <= perf_cycle_cnt;
        end
      end
      if (count_q != '0 && !entries_q[head_idx].complete) begin
        perf_head_incomplete_cnt <= perf_head_incomplete_cnt + 1;
        perf_head_incomplete_ls_cnt <= perf_head_incomplete_ls_cnt + longint'(entries_q[head_idx].is_ls);
        perf_head_incomplete_br_cnt <= perf_head_incomplete_br_cnt + longint'(entries_q[head_idx].is_br);
        perf_head_incomplete_other_cnt <= perf_head_incomplete_other_cnt +
            longint'(!entries_q[head_idx].is_ls && !entries_q[head_idx].is_br);
        perf_head_age_sum <= perf_head_age_sum + head_age;
        if (head_age > perf_head_age_max) begin
          perf_head_age_max <= head_age;
        end
        perf_head_blocked_young_complete_sum <=
            perf_head_blocked_young_complete_sum + longint'(young_complete_cnt);
        if (longint'(young_complete_cnt) > perf_head_blocked_young_complete_max) begin
          perf_head_blocked_young_complete_max <= longint'(young_complete_cnt);
        end
      end
    end
  end
`endif

  function automatic rob_entry_t make_entry(
    input core_backend_pkg::rob_idx_t idx,
    input core_common_pkg::instr_packet_t instr_packet,
    input core_backend_pkg::preg_dst_t preg_dst,
    input core_backend_pkg::preg_dst_t stale_preg_dst,
    input core_backend_pkg::spec_mask_t instr_mask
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
      instr_mask: instr_mask,
      is_ls: instr_packet.generic_instr.instr_type == core_common_pkg::INSTR_LS,
      is_br: instr_packet.generic_instr.instr_type == core_common_pkg::INSTR_BR
    };
  endfunction

  function automatic core_common_pkg::issue_size_t get_head_cnt(
    input core_backend_pkg::rob_size_t count
  );
    return int'(count) < core_conf_pkg::ISSUE_WIDTH ?
        core_common_pkg::issue_size_t'(count) :
        core_common_pkg::issue_size_t'(core_conf_pkg::ISSUE_WIDTH);
  endfunction

  function automatic core_backend_pkg::rob_size_t get_retained_count(
    input rob_entry_t entries[ROB_SIZE],
    input core_backend_pkg::rob_ptr_t head,
    input core_backend_pkg::rob_size_t count,
    input core_backend_pkg::spec_mask_t spec_mask
  );
    core_backend_pkg::rob_size_t retained_count;
    core_backend_pkg::rob_idx_t entry_idx;

    retained_count = '0;
    for (int i = 0; i < ROB_SIZE; i++) begin
      if (core_backend_pkg::rob_size_t'(i) >= count) begin
        return retained_count;
      end
      entry_idx = core_backend_pkg::rob_idx_t'(
        head[core_conf_pkg::ROB_LOG_SIZE - 1 : 0] + core_backend_pkg::rob_idx_t'(i)
      );
      if (|(entries[entry_idx].instr_mask & spec_mask)) begin
        return retained_count;
      end
      retained_count++;
    end
    return retained_count;
  endfunction

  always_ff @(posedge clk) begin
    if (!rst) begin
      core_log_pkg::file_log(
        "reorder_buffer",
        $sformatf(
          "count=%0d count_d=%0d head=%0d tail=%0d dispatch_valid=%0b complete_cnt=%0d cmt_valid=%0d cmt_cnt=%0d ctrl=%0b\n",
          count_q,
          count_d,
          head_ptr_q,
          tail_ptr_q,
          dispatch_resp_io.valid,
          complete_i.valid_cnt,
          cmt_resp_io.valid_cnt,
          cmt_resp_io.cmt_cnt,
          pipeline_ctrl_i.valid
        )
      );
      core_log_pkg::perf_log(
        $sformatf("%m"),
        $sformatf(
          "dispatches=%0d completes=%0d commits=%0d full_cycles=%0d head_incomplete=%0d head_inc_ls=%0d head_inc_br=%0d head_inc_other=%0d head_age_sum=%0d head_age_max=%0d head_blocked_young_complete_sum=%0d head_blocked_young_complete_max=%0d complete_entry_cycles=%0d occupancy=%0d curr_occupancy=%0d dispatch=%0b complete_cnt=%0d cmt_valid=%0d cmt_cnt=%0d ctrl=%0b\n",
`ifndef SYNTHESIS
          perf_dispatch_cnt,
          perf_complete_cnt,
          perf_commit_cnt,
          perf_full_cycle_cnt,
          perf_head_incomplete_cnt,
          perf_head_incomplete_ls_cnt,
          perf_head_incomplete_br_cnt,
          perf_head_incomplete_other_cnt,
          perf_head_age_sum,
          perf_head_age_max,
          perf_head_blocked_young_complete_sum,
          perf_head_blocked_young_complete_max,
          perf_complete_entry_cycles,
          perf_occupancy_cycles,
`else
          0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0,
`endif
          count_q,
          dispatch_resp_io.valid,
          complete_i.valid_cnt,
          cmt_resp_io.valid_cnt,
          cmt_resp_io.cmt_cnt,
          pipeline_ctrl_i.valid
        )
      );
    end
  end

endmodule

`endif
