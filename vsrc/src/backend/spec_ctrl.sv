`ifndef BACKEND_SPEC_CTRL_SV
`define BACKEND_SPEC_CTRL_SV

`include "include/core/core_conf_pkg.sv"
`include "include/core/core_backend_pkg.sv"
`include "include/core/core_log_pkg.sv"

`include "src/uni_com.sv"
`include "src/bi_com.sv"
`include "src/sig_com.sv"

module spec_ctrl
  import core_conf_pkg::BRU_CNT;
  import core_conf_pkg::SPEC_EXEC_LOG_DEPTH;
  import core_conf_pkg::SPEC_EXEC_DEPTH;
  import core_backend_pkg::spec_mask_t;
  import core_backend_pkg::spec_tag_t;
  import core_backend_pkg::spec_snapshot_t;
  import core_backend_pkg::rat_state_t;
  import core_backend_pkg::preg_dst_t;
  import core_backend_pkg::CTRL_CONFIRM;
  import core_backend_pkg::CTRL_FLUSH;
  import core_backend_pkg::ctrl_t;
(
  input logic clk_i,
  input logic rst_i,
  // current speculative tag
  sig_com.src curr_tag_o,
  // step speculative state, return next state masking
  bi_com.resp step_i,
  // hardware state for snapshots
  sig_com.dst rat_state_i,
  sig_com.dst rob_tail_i,
  sig_com.dst lsq_tail_i,
  uni_com.dst rat_free_i,
  // branch packet
  uni_com.dst br_packet_i[BRU_CNT],
  uni_com.src pipeline_ctrl_o,
  uni_com.src recover_rat_o,
  uni_com.src recover_rob_o,
  uni_com.src recover_lsq_o
);

  core_backend_pkg::br_packet_t br_packet;
  core_common_pkg::br_packet_t common_br_packet;
  ctrl_t pipeline_ctrl;
  ctrl_t pipeline_ctrl_q;
  core_backend_pkg::reorder_buffer_ptr_t recover_rob;
  core_backend_pkg::reorder_buffer_ptr_t recover_rob_q;
  core_backend_pkg::rat_state_t recover_rat;
  core_backend_pkg::rat_state_t recover_rat_q;
  core_backend_pkg::lsq_ptr_t recover_lsq;
  core_backend_pkg::lsq_ptr_t recover_lsq_q;
  preg_dst_t rat_free;
  logic pipeline_ctrl_valid_q;
  logic recover_valid_q;
  assign common_br_packet = '{
      pred_correct: br_packet.pred_correct,
      take_branch:  br_packet.take_branch,
      origin:       br_packet.origin,
      target:       br_packet.target
  };
  assign pipeline_ctrl_o.valid = pipeline_ctrl_valid_q;
  assign pipeline_ctrl_o.data = pipeline_ctrl_q;
  assign recover_rob_o.valid = recover_valid_q;
  assign recover_rob_o.data = recover_rob_q;
  assign recover_rat_o.valid = recover_valid_q;
  assign recover_rat_o.data = recover_rat_q;
  assign recover_lsq_o.valid = recover_valid_q;
  assign recover_lsq_o.data = recover_lsq_q;
  assign rat_free = preg_dst_t'(rat_free_i.data);
  assign rat_free_i.consume = rat_free_i.valid;

  spec_mask_t spec_state;
  spec_mask_t alloc_base_spec_state;
  spec_mask_t step_spec_mask;
  logic [SPEC_EXEC_LOG_DEPTH - 1 : 0] free_masking_slot;
  logic [SPEC_EXEC_LOG_DEPTH - 1 : 0] br_snapshot_idx;
  spec_snapshot_t snapshots[SPEC_EXEC_DEPTH - 1 : 0];

  core_backend_pkg::br_packet_t br_packets[BRU_CNT - 1 : 0];
  logic [BRU_CNT - 1 : 0] br_valid;
  logic [BRU_CNT - 1 : 0] br_older_blocked;
  logic [BRU_CNT - 1 : 0] br_select;
  logic br_selected;
  logic pipeline_ctrl_available;
  logic recovery_available;
  logic br_ready;
  logic br_fire;
  logic flush_fire;
  logic step_fire;
  logic step_available;

  for (genvar i = 0; i < BRU_CNT; i++) begin : gen_br_packet_input
    assign br_packets[i] = core_backend_pkg::br_packet_t'(br_packet_i[i].data);
    assign br_valid[i] = br_packet_i[i].valid;
    assign br_packet_i[i].consume = br_select[i] && br_ready;
  end

  always_comb begin : branch_order_driver
    br_older_blocked = '0;
    br_select = '0;
    br_selected = 1'b0;
    br_packet = '0;

    for (int i = 0; i < BRU_CNT; i++) begin
      if (br_valid[i]) begin
        for (int j = 0; j < BRU_CNT; j++) begin
          if (i != j && br_valid[j] && |(br_packets[i].instr_mask & br_packets[j].spec_mask)) begin
            br_older_blocked[i] = 1'b1;
          end
        end
      end
    end

    for (int i = 0; i < BRU_CNT; i++) begin
      if (!br_selected && br_valid[i] && !br_older_blocked[i]) begin
        br_select[i] = 1'b1;
        br_selected = 1'b1;
        br_packet = br_packets[i];
      end
    end
  end : branch_order_driver

  always_comb begin : branch_snapshot_idx_finder
    br_snapshot_idx = '0;
    for (int i = 0; i < SPEC_EXEC_DEPTH; i++) begin
      if (br_packet.spec_mask[i]) begin
        br_snapshot_idx = i[SPEC_EXEC_LOG_DEPTH-1 : 0];
      end
    end
  end : branch_snapshot_idx_finder

  assign pipeline_ctrl_available = !pipeline_ctrl_valid_q || pipeline_ctrl_o.consume;
  assign recovery_available = !recover_valid_q ||
      (recover_rat_o.consume && recover_rob_o.consume && recover_lsq_o.consume);
  assign br_ready = br_selected && pipeline_ctrl_available &&
      (br_packet.pred_correct || recovery_available);
  assign br_fire = br_ready;
  assign flush_fire = br_fire && !br_packet.pred_correct;

  always_comb begin : alloc_base_spec_state_driver
    alloc_base_spec_state = spec_state;
    if (br_fire) begin
      if (br_packet.pred_correct) begin
        alloc_base_spec_state = spec_state & ~br_packet.spec_mask;
      end else begin
        alloc_base_spec_state = snapshots[br_snapshot_idx].spec_state;
      end
    end
  end : alloc_base_spec_state_driver

  always_comb begin : free_masking_slot_finder
    free_masking_slot = '0;
    for (int i = 0; i < SPEC_EXEC_DEPTH; i++) begin
      if (alloc_base_spec_state[i] == 1'b0) begin
        free_masking_slot = i[SPEC_EXEC_LOG_DEPTH - 1 : 0];
      end
    end
  end : free_masking_slot_finder

  assign step_spec_mask = spec_mask_t'(1) << free_masking_slot;
  assign step_available = alloc_base_spec_state != ~spec_mask_t'('0) && !flush_fire;
  assign step_fire = step_i.valid && step_i.accept;

  always_comb begin : pipeline_ctrl_driver
    pipeline_ctrl = '{
        ctrl_type: br_packet.pred_correct ? CTRL_CONFIRM : CTRL_FLUSH,
        spec_mask: br_packet.spec_mask,
        br_packet: common_br_packet
    };
  end : pipeline_ctrl_driver

  always_comb begin : recover_driver
    recover_rat = rat_state_with_free(snapshots[br_snapshot_idx].rat_state, rat_free_i.valid,
                                      rat_free);
    recover_rob = snapshots[br_snapshot_idx].rob_tail;
    recover_lsq = snapshots[br_snapshot_idx].lsq_tail;
  end : recover_driver

  assign curr_tag_o.data = spec_tag_t'{
    mask: spec_state
  };
  assign step_i.accept = step_available;
  assign step_i.done = step_i.valid && step_available;
  assign step_i.resp_data = step_spec_mask;

  always_ff @(posedge clk_i) begin : spec_state_driver
    if (rst_i) begin
      spec_state <= '0;
      pipeline_ctrl_valid_q <= 1'b0;
      pipeline_ctrl_q <= '0;
      recover_valid_q <= 1'b0;
      recover_rob_q <= '0;
      recover_lsq_q <= '0;
      recover_rat_q <= '{default: '0};
    end else begin
      if (pipeline_ctrl_o.consume) pipeline_ctrl_valid_q <= 1'b0;
      if (recover_rob_o.consume && recover_rat_o.consume && recover_lsq_o.consume) begin
        recover_valid_q <= 1'b0;
      end

      spec_state <= alloc_base_spec_state;

      if (rat_free_i.valid) begin
        for (int i = 0; i < SPEC_EXEC_DEPTH; i++) begin
          if (spec_state[i]) begin
            snapshots[i].rat_state <= rat_state_with_free(snapshots[i].rat_state, 1'b1,
                                                          rat_free);
          end
        end
      end

      if (step_fire) begin : step_state
        spec_state <= alloc_base_spec_state | step_spec_mask;
        for (int i = 0; i < core_backend_pkg::CREG_SIZE; i++) begin
          snapshots[free_masking_slot].rat_state.rat[i] <= rat_state_i.data.rat[i];
        end
        for (int i = 0; i < core_backend_pkg::FREE_LIST_SIZE; i++) begin
          snapshots[free_masking_slot].rat_state.free_list[i] <= rat_state_i.data.free_list[i];
        end
        snapshots[free_masking_slot].rat_state.free_head <= rat_state_i.data.free_head;
        snapshots[free_masking_slot].rat_state.free_tail <= rat_state_i.data.free_tail;
        snapshots[free_masking_slot].rat_state.free_count <= rat_state_i.data.free_count;
        snapshots[free_masking_slot].rob_tail <= rob_tail_i.data + 1'b1;
        snapshots[free_masking_slot].lsq_tail <= lsq_tail_i.data;
        snapshots[free_masking_slot].spec_state <= alloc_base_spec_state;
      end : step_state

      if (br_fire) begin : branch_result
        pipeline_ctrl_valid_q <= 1'b1;
        pipeline_ctrl_q.ctrl_type <= pipeline_ctrl.ctrl_type;
        pipeline_ctrl_q.spec_mask <= pipeline_ctrl.spec_mask;
        pipeline_ctrl_q.br_packet <= pipeline_ctrl.br_packet;
        if (!br_packet.pred_correct) begin : recover
          recover_valid_q <= 1'b1;
          for (int i = 0; i < core_backend_pkg::CREG_SIZE; i++) begin
            recover_rat_q.rat[i] <= recover_rat.rat[i];
          end
          for (int i = 0; i < core_backend_pkg::FREE_LIST_SIZE; i++) begin
            recover_rat_q.free_list[i] <= recover_rat.free_list[i];
          end
          recover_rat_q.free_head <= recover_rat.free_head;
          recover_rat_q.free_tail <= recover_rat.free_tail;
          recover_rat_q.free_count <= recover_rat.free_count;
          recover_rob_q <= recover_rob;
          recover_lsq_q <= recover_lsq;
        end : recover
      end : branch_result
    end
  end : spec_state_driver

  function automatic rat_state_t rat_state_with_free(
      input rat_state_t state_i,
      input logic valid_i,
      input preg_dst_t free_i
  );
    rat_state_t state;
    state = state_i;

    if (valid_i && free_i.wen && free_i.rd != '0 &&
        state.free_count != core_backend_pkg::FREE_LIST_CNT_WIDTH'(core_backend_pkg::FREE_LIST_SIZE)) begin
      state.free_list[state.free_tail] = free_i.rd;
      state.free_tail =
          state.free_tail == core_backend_pkg::FREE_LIST_IDX_WIDTH'(core_backend_pkg::FREE_LIST_SIZE - 1) ?
          '0 : state.free_tail + 1'b1;
      state.free_count = state.free_count + 1'b1;
    end

    return state;
  endfunction

  /* Log */
  always_ff @(posedge clk_i) begin : log_driver
    core_log_pkg::file_log("spec_ctrl", $sformatf(
                           "rst=%0b spec_state=%0h alloc_state=%0h step_valid=%0b step_accept=%0b step_fire=%0b step_mask=%0h free_slot=%0d br_selected=%0b br_ready=%0b br_fire=%0b flush_fire=%0b br_origin=%016h br_target=%016h br_pred_correct=%0b br_take=%0b br_spec_mask=%0h br_instr_mask=%0h ctrl_valid=%0b ctrl_consume=%0b ctrl_type=%0d ctrl_mask=%0h recover_rat=%0b recover_rob=%0b recover_lsq=%0b snapshot_idx=%0d\n",
                           rst_i,
                           spec_state,
                           alloc_base_spec_state,
                           step_i.valid,
                           step_i.accept,
                           step_fire,
                           step_spec_mask,
                           free_masking_slot,
                           br_selected,
                           br_ready,
                           br_fire,
                           flush_fire,
                           br_packet.origin,
                           br_packet.target,
                           br_packet.pred_correct,
                           br_packet.take_branch,
                           br_packet.spec_mask,
                           br_packet.instr_mask,
                           pipeline_ctrl_o.valid,
                           pipeline_ctrl_o.consume,
                           pipeline_ctrl_q.ctrl_type,
                           pipeline_ctrl_q.spec_mask,
                           recover_rat_o.valid,
                           recover_rob_o.valid,
                           recover_lsq_o.valid,
                           br_snapshot_idx
                           ));
    for (int i = 0; i < BRU_CNT; i++) begin
      core_log_pkg::file_log("spec_ctrl", $sformatf(
                             "br[%0d] valid=%0b consume=%0b select=%0b older_blocked=%0b origin=%016h target=%016h pred_correct=%0b take=%0b spec_mask=%0h instr_mask=%0h\n",
                             i,
                             br_valid[i],
                             br_select[i] && br_ready,
                             br_select[i],
                             br_older_blocked[i],
                             br_packets[i].origin,
                             br_packets[i].target,
                             br_packets[i].pred_correct,
                             br_packets[i].take_branch,
                             br_packets[i].spec_mask,
                             br_packets[i].instr_mask
                             ));
    end
  end

endmodule

`endif
