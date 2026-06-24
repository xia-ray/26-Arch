`ifndef BACKEND_SPEC_CTRL_SV
`define BACKEND_SPEC_CTRL_SV

`include "include/core/core_conf_pkg.sv"
`include "include/core/core_backend_pkg.sv"
`include "include/core/core_log_pkg.sv"

`include "src/backend/interface.sv"

module spec_ctrl
  import core_conf_pkg::BRU_CNT;
  import core_conf_pkg::SPEC_EXEC_DEPTH;
  import core_backend_pkg::spec_mask_t;
  import core_backend_pkg::spec_snapshot_t;
(
  input logic clk, rst,
  // for dispatch
  output core_backend_pkg::spec_tag_t curr_tag_o,
  spec_step.resp step_io,
  // for snapshot
  input core_backend_pkg::rat_state_t rat_state_i,
  input core_backend_pkg::lsq_ptr_t lsq_tail_i,
  // from bru
  br_exec.resp br_packet_i,
  // for branch execution
  pipeline_ctrl.emit pipeline_ctrl_o,
  rat_recover.emit recover_rat_o,
  lsq_recover.emit recover_lsq_o
);

  spec_mask_t spec_state_d, spec_state_q;
  spec_snapshot_t snapshots_d[SPEC_EXEC_DEPTH];
  spec_snapshot_t snapshots_q[SPEC_EXEC_DEPTH];

`ifndef SYNTHESIS
  longint unsigned perf_branch_cnt;
  longint unsigned perf_correct_cnt;
  longint unsigned perf_mispred_cnt;
  longint unsigned perf_taken_cnt;
  longint unsigned perf_recover_cnt;
  longint unsigned perf_busy_mask_cycles;
`endif

  assign curr_tag_o = '{mask: spec_state_q};

  always_comb begin
    logic step_valid;
    spec_mask_t step_mask;

    // default
    step_valid = 1'b0;
    step_mask = '0;
    step_io.full = 1'b1;
    step_io.spec_mask = '0;

    // normal dataflow
    for (int i = 0; i < SPEC_EXEC_DEPTH; i++) begin
      if (!step_valid && !spec_state_q[i]) begin
        step_valid = 1'b1;
        step_mask[i] = 1'b1;
      end
    end
    step_io.full = !step_valid;
    step_io.spec_mask = step_mask;

    // control overwrite
  end

  always_comb begin
    int br_idx;
    logic br_valid;
    core_backend_pkg::br_packet_t br_packet;

    // default
    br_idx = 0;
    br_valid = 1'b0;
    br_packet = '0;
    for (int i = 0; i < BRU_CNT; i++) begin
      br_packet_i.done[i] = 1'b0;
    end
    pipeline_ctrl_o.valid = 1'b0;
    pipeline_ctrl_o.ctrl = '0;

    // normal dataflow
    for (int i = 0; i < BRU_CNT; i++) begin
      if (!br_valid && br_packet_i.valid[i]) begin
        br_valid = 1'b1;
        br_idx = i;
        br_packet = br_packet_i.br_packet[i];
      end
    end

    for (int i = 0; i < BRU_CNT; i++) begin
      br_packet_i.done[i] = br_valid && i == br_idx;
    end

    // control overwrite
    pipeline_ctrl_o.valid = br_valid;
    pipeline_ctrl_o.ctrl = '{
      ctrl_type: br_packet.pred_correct ? core_backend_pkg::CTRL_CONFIRM : core_backend_pkg::CTRL_FLUSH,
      spec_mask: br_packet.spec_mask,
      br_packet: '{
        pred_correct: br_packet.pred_correct,
        take_branch: br_packet.take_branch,
        origin: br_packet.origin,
        target: br_packet.target
      }
    };
  end

  always_comb begin
    logic br_valid;
    core_backend_pkg::br_packet_t br_packet;

    // default
    br_valid = 1'b0;
    br_packet = '0;
    recover_rat_o.valid = 1'b0;
    recover_rat_o.rat_state = '0;
    recover_lsq_o.valid = 1'b0;
    recover_lsq_o.lsq_tail = '0;

    // normal dataflow
    for (int i = 0; i < BRU_CNT; i++) begin
      if (!br_valid && br_packet_i.valid[i]) begin
        br_valid = 1'b1;
        br_packet = br_packet_i.br_packet[i];
      end
    end

    // control overwrite
    recover_rat_o.valid = br_valid && !br_packet.pred_correct;
    recover_rat_o.rat_state = snapshots_q[get_snapshot_idx(br_packet.spec_mask)].rat_state;
    recover_lsq_o.valid = br_valid && !br_packet.pred_correct;
    recover_lsq_o.lsq_tail = snapshots_q[get_snapshot_idx(br_packet.spec_mask)].lsq_tail;
  end

  always_comb begin
    logic br_valid;
    core_backend_pkg::br_packet_t br_packet;

    // default
    spec_state_d = spec_state_q;
    snapshots_d = snapshots_q;
    br_valid = 1'b0;
    br_packet = '0;

    // normal dataflow
    for (int i = 0; i < BRU_CNT; i++) begin
      if (!br_valid && br_packet_i.valid[i]) begin
        br_valid = 1'b1;
        br_packet = br_packet_i.br_packet[i];
      end
    end

    if (step_io.valid && !step_io.full) begin
      spec_state_d |= step_io.spec_mask;
      snapshots_d[get_snapshot_idx(step_io.spec_mask)] = '{
        rat_state: rat_state_i,
        lsq_tail: lsq_tail_i,
        spec_state: spec_state_q
      };
    end

    // control overwrite
    if (br_valid) begin
      for (int i = 0; i < SPEC_EXEC_DEPTH; i++) begin
        snapshots_d[i].spec_state &= ~br_packet.spec_mask;
      end
      spec_state_d &= ~br_packet.spec_mask;
      if (!br_packet.pred_correct) begin
        spec_state_d = snapshots_d[get_snapshot_idx(br_packet.spec_mask)].spec_state;
      end
    end
  end

  always_ff @(posedge clk) begin
    if (rst) begin
      spec_state_q <= '0;
      for (int i = 0; i < SPEC_EXEC_DEPTH; i++) begin
        snapshots_q[i].lsq_tail <= '0;
        snapshots_q[i].spec_state <= '0;
        snapshots_q[i].rat_state.free_head <= '0;
        snapshots_q[i].rat_state.free_tail <= '0;
        for (int rat_idx = 0; rat_idx < core_backend_pkg::CREG_SIZE; rat_idx++) begin
          snapshots_q[i].rat_state.rat[rat_idx] <= '0;
        end
        for (int free_idx = 0; free_idx < core_backend_pkg::FREE_LIST_SIZE; free_idx++) begin
          snapshots_q[i].rat_state.free_list[free_idx] <= '0;
        end
      end
    end else begin
      spec_state_q <= spec_state_d;
      snapshots_q <= snapshots_d;
    end
  end

`ifndef SYNTHESIS
  always_ff @(posedge clk) begin
    if (rst) begin
      perf_branch_cnt <= '0;
      perf_correct_cnt <= '0;
      perf_mispred_cnt <= '0;
      perf_taken_cnt <= '0;
      perf_recover_cnt <= '0;
      perf_busy_mask_cycles <= '0;
    end else begin
      perf_busy_mask_cycles <= perf_busy_mask_cycles + longint'($countones(spec_state_q));
      if (pipeline_ctrl_o.valid) begin
        perf_branch_cnt <= perf_branch_cnt + 1;
        perf_correct_cnt <= perf_correct_cnt +
            longint'(pipeline_ctrl_o.ctrl.br_packet.pred_correct);
        perf_mispred_cnt <= perf_mispred_cnt +
            longint'(!pipeline_ctrl_o.ctrl.br_packet.pred_correct);
        perf_taken_cnt <= perf_taken_cnt +
            longint'(pipeline_ctrl_o.ctrl.br_packet.take_branch);
        perf_recover_cnt <= perf_recover_cnt +
            longint'(pipeline_ctrl_o.ctrl.ctrl_type == core_backend_pkg::CTRL_FLUSH);
      end
    end
  end
`endif

  function automatic int get_snapshot_idx(input spec_mask_t spec_mask);
    for (int i = 0; i < SPEC_EXEC_DEPTH; i++) begin
      if (spec_mask[i]) begin
        return i;
      end
    end
    return 0;
  endfunction

  always_ff @(posedge clk) begin
    if (!rst) begin
      core_log_pkg::file_log(
        "spec_ctrl",
        $sformatf(
          "spec_state=%b spec_state_d=%b step_valid=%0b step_full=%0b step_mask=%b br_valid0=%0b br_done0=%0b pipe_ctrl=%0b recover_rat=%0b recover_lsq=%0b\n",
          spec_state_q,
          spec_state_d,
          step_io.valid,
          step_io.full,
          step_io.spec_mask,
          br_packet_i.valid[0],
          br_packet_i.done[0],
          pipeline_ctrl_o.valid,
          recover_rat_o.valid,
          recover_lsq_o.valid
        )
      );
      core_log_pkg::perf_log(
        $sformatf("%m"),
        $sformatf(
          "branches=%0d correct=%0d mispred=%0d taken=%0d recover=%0d busy_cnt=%0d curr_busy_cnt=%0d step=%0b step_full=%0b br0=%0b br_done0=%0b ctrl=%0b recover_rat=%0b recover_lsq=%0b\n",
`ifndef SYNTHESIS
          perf_branch_cnt,
          perf_correct_cnt,
          perf_mispred_cnt,
          perf_taken_cnt,
          perf_recover_cnt,
          perf_busy_mask_cycles,
`else
          0, 0, 0, 0, 0, 0,
`endif
          $countones(spec_state_q),
          step_io.valid,
          step_io.full,
          br_packet_i.valid[0],
          br_packet_i.done[0],
          pipeline_ctrl_o.valid,
          recover_rat_o.valid,
          recover_lsq_o.valid
        )
      );
    end
  end

endmodule

`endif
