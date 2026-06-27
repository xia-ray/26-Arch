`ifndef BACKEND_COMPLETION_BUFFER_SV
`define BACKEND_COMPLETION_BUFFER_SV

`ifdef VERILATOR
`include "include/core/core_conf_pkg.sv"
`include "include/core/core_backend_pkg.sv"
`include "include/core/core_log_pkg.sv"

`include "src/backend/interface.sv"
`endif

module completion_buffer
  import core_conf_pkg::ALU_CNT;
  import core_conf_pkg::MUL_CNT;
  import core_conf_pkg::DIV_CNT;
  import core_conf_pkg::BRU_CNT;
  import core_conf_pkg::LSU_CNT;
  import core_conf_pkg::COMPLETION_BUFFER_LOG_SIZE;
  import core_conf_pkg::COMPLETION_BUFFER_SIZE;
  import core_backend_pkg::completion_packet_t;
(
    input logic clk, rst,
    fu_completion_reg.dst alu_completion_i,
    fu_completion_reg.dst mul_completion_i,
    fu_completion_reg.dst div_completion_i,
    fu_completion_reg.dst bru_completion_i,
    fu_completion_reg.dst lsu_completion_i,
    completion_wb_reg.src head_o,
    completion_fwd.src completion_fwd_o
);

  typedef logic [COMPLETION_BUFFER_LOG_SIZE - 1 : 0] buffer_idx_t;
  typedef logic [COMPLETION_BUFFER_LOG_SIZE : 0] buffer_cnt_t;
  typedef struct packed {
    logic valid;
    buffer_idx_t idx;
  } free_slot_t;

  completion_packet_t entries_d[COMPLETION_BUFFER_SIZE];
  completion_packet_t entries_q[COMPLETION_BUFFER_SIZE];
  logic valid_d[COMPLETION_BUFFER_SIZE];
  logic valid_q[COMPLETION_BUFFER_SIZE];
  logic fwd_valid_d[core_conf_pkg::PREG_SIZE];
  logic fwd_valid_q[core_conf_pkg::PREG_SIZE];
  common::word_t fwd_data_d[core_conf_pkg::PREG_SIZE];
  common::word_t fwd_data_q[core_conf_pkg::PREG_SIZE];
  buffer_idx_t scan_base_d, scan_base_q;
  buffer_idx_t head_idx;
  logic head_valid;

`ifndef SYNTHESIS
  longint unsigned perf_alu_in_cnt;
  longint unsigned perf_mul_in_cnt;
  longint unsigned perf_div_in_cnt;
  longint unsigned perf_bru_in_cnt;
  longint unsigned perf_lsu_in_cnt;
  longint unsigned perf_out_valid_cnt;
  longint unsigned perf_out_consume_cnt;
  longint unsigned perf_full_cycle_cnt;
  longint unsigned perf_blocked_input_cnt;
  longint unsigned perf_occupancy_cycles;
`endif

  always_comb begin
    // default
    head_valid = 1'b0;
    head_idx = '0;

    // normal dataflow
    for (int off = 0; off < COMPLETION_BUFFER_SIZE; off++) begin
      int i = int'(scan_base_q) + int'(off);
      if (!head_valid && valid_q[i]) begin
        head_valid = 1'b1;
        head_idx = buffer_idx_t'(i);
      end
    end

    // control overwrite
  end

  assign head_o.valid = head_valid;
  assign head_o.completion_packet = entries_q[head_idx];

  always_comb begin
    for (int i = 0; i < core_conf_pkg::PREG_SIZE; i++) begin
      completion_fwd_o.valid[i] = fwd_valid_q[i];
      completion_fwd_o.wake_valid[i] = fwd_valid_q[i];
      completion_fwd_o.data[i] = fwd_data_q[i];
    end

    for (int i = 0; i < ALU_CNT; i++) begin
      if (packet_wakes(alu_completion_i.valid[i], alu_completion_i.consume[i],
                       alu_completion_i.completion_packet[i], head_o.ctrl, head_o.ctrl_data)) begin
        completion_fwd_o.wake_valid[alu_completion_i.completion_packet[i].dst_reg.rd] = 1'b1;
      end
    end
    for (int i = 0; i < MUL_CNT; i++) begin
      if (packet_wakes(mul_completion_i.valid[i], mul_completion_i.consume[i],
                       mul_completion_i.completion_packet[i], head_o.ctrl, head_o.ctrl_data)) begin
        completion_fwd_o.wake_valid[mul_completion_i.completion_packet[i].dst_reg.rd] = 1'b1;
      end
    end
    for (int i = 0; i < DIV_CNT; i++) begin
      if (packet_wakes(div_completion_i.valid[i], div_completion_i.consume[i],
                       div_completion_i.completion_packet[i], head_o.ctrl, head_o.ctrl_data)) begin
        completion_fwd_o.wake_valid[div_completion_i.completion_packet[i].dst_reg.rd] = 1'b1;
      end
    end
    for (int i = 0; i < BRU_CNT; i++) begin
      if (packet_wakes(bru_completion_i.valid[i], bru_completion_i.consume[i],
                       bru_completion_i.completion_packet[i], head_o.ctrl, head_o.ctrl_data)) begin
        completion_fwd_o.wake_valid[bru_completion_i.completion_packet[i].dst_reg.rd] = 1'b1;
      end
    end
    for (int i = 0; i < LSU_CNT; i++) begin
      if (packet_wakes(lsu_completion_i.valid[i], lsu_completion_i.consume[i],
                       lsu_completion_i.completion_packet[i], head_o.ctrl, head_o.ctrl_data)) begin
        completion_fwd_o.wake_valid[lsu_completion_i.completion_packet[i].dst_reg.rd] = 1'b1;
      end
    end
  end

  always_comb begin
    logic slot_used[COMPLETION_BUFFER_SIZE];
    free_slot_t free_slot;

    // default
    entries_d = entries_q;
    valid_d = valid_q;
    fwd_valid_d = fwd_valid_q;
    fwd_data_d = fwd_data_q;
    scan_base_d = scan_base_q;
    slot_used = '{default: 1'b0};
    free_slot = '0;

    for (int i = 0; i < ALU_CNT; i++) begin
      alu_completion_i.consume[i] = 1'b0;
      alu_completion_i.ctrl[i] = head_o.ctrl;
      alu_completion_i.ctrl_data[i] = head_o.ctrl_data;
    end
    for (int i = 0; i < MUL_CNT; i++) begin
      mul_completion_i.consume[i] = 1'b0;
      mul_completion_i.ctrl[i] = head_o.ctrl;
      mul_completion_i.ctrl_data[i] = head_o.ctrl_data;
    end
    for (int i = 0; i < DIV_CNT; i++) begin
      div_completion_i.consume[i] = 1'b0;
      div_completion_i.ctrl[i] = head_o.ctrl;
      div_completion_i.ctrl_data[i] = head_o.ctrl_data;
    end
    for (int i = 0; i < BRU_CNT; i++) begin
      bru_completion_i.consume[i] = 1'b0;
      bru_completion_i.ctrl[i] = head_o.ctrl;
      bru_completion_i.ctrl_data[i] = head_o.ctrl_data;
    end
    for (int i = 0; i < LSU_CNT; i++) begin
      lsu_completion_i.consume[i] = 1'b0;
      lsu_completion_i.ctrl[i] = head_o.ctrl;
      lsu_completion_i.ctrl_data[i] = head_o.ctrl_data;
    end

    // normal dataflow
    if (head_o.consume && head_valid) begin
      entries_d[head_idx] = '0;
      valid_d[head_idx] = 1'b0;
      scan_base_d = head_idx + buffer_idx_t'(1);
      if (entries_q[head_idx].dst_reg.wen && entries_q[head_idx].dst_reg.rd != '0) begin
        fwd_valid_d[entries_q[head_idx].dst_reg.rd] = 1'b0;
        fwd_data_d[entries_q[head_idx].dst_reg.rd] = '0;
      end
    end

    for (int i = 0; i < ALU_CNT; i++) begin
      if (alu_completion_i.valid[i]) begin
        free_slot = get_free_slot(slot_used);
        if (free_slot.valid) begin
          alu_completion_i.consume[i] = 1'b1;
          entries_d[free_slot.idx] = alu_completion_i.completion_packet[i];
          valid_d[free_slot.idx] = 1'b1;
          slot_used[free_slot.idx] = 1'b1;
          if (alu_completion_i.completion_packet[i].dst_reg.wen &&
              alu_completion_i.completion_packet[i].dst_reg.rd != '0) begin
            fwd_valid_d[alu_completion_i.completion_packet[i].dst_reg.rd] = 1'b1;
            fwd_data_d[alu_completion_i.completion_packet[i].dst_reg.rd] =
                alu_completion_i.completion_packet[i].dst_data;
          end
        end
      end
    end
    for (int i = 0; i < MUL_CNT; i++) begin
      if (mul_completion_i.valid[i]) begin
        free_slot = get_free_slot(slot_used);
        if (free_slot.valid) begin
          mul_completion_i.consume[i] = 1'b1;
          entries_d[free_slot.idx] = mul_completion_i.completion_packet[i];
          valid_d[free_slot.idx] = 1'b1;
          slot_used[free_slot.idx] = 1'b1;
          if (mul_completion_i.completion_packet[i].dst_reg.wen &&
              mul_completion_i.completion_packet[i].dst_reg.rd != '0) begin
            fwd_valid_d[mul_completion_i.completion_packet[i].dst_reg.rd] = 1'b1;
            fwd_data_d[mul_completion_i.completion_packet[i].dst_reg.rd] =
                mul_completion_i.completion_packet[i].dst_data;
          end
        end
      end
    end
    for (int i = 0; i < DIV_CNT; i++) begin
      if (div_completion_i.valid[i]) begin
        free_slot = get_free_slot(slot_used);
        if (free_slot.valid) begin
          div_completion_i.consume[i] = 1'b1;
          entries_d[free_slot.idx] = div_completion_i.completion_packet[i];
          valid_d[free_slot.idx] = 1'b1;
          slot_used[free_slot.idx] = 1'b1;
          if (div_completion_i.completion_packet[i].dst_reg.wen &&
              div_completion_i.completion_packet[i].dst_reg.rd != '0) begin
            fwd_valid_d[div_completion_i.completion_packet[i].dst_reg.rd] = 1'b1;
            fwd_data_d[div_completion_i.completion_packet[i].dst_reg.rd] =
                div_completion_i.completion_packet[i].dst_data;
          end
        end
      end
    end
    for (int i = 0; i < BRU_CNT; i++) begin
      if (bru_completion_i.valid[i]) begin
        free_slot = get_free_slot(slot_used);
        if (free_slot.valid) begin
          bru_completion_i.consume[i] = 1'b1;
          entries_d[free_slot.idx] = bru_completion_i.completion_packet[i];
          valid_d[free_slot.idx] = 1'b1;
          slot_used[free_slot.idx] = 1'b1;
          if (bru_completion_i.completion_packet[i].dst_reg.wen &&
              bru_completion_i.completion_packet[i].dst_reg.rd != '0) begin
            fwd_valid_d[bru_completion_i.completion_packet[i].dst_reg.rd] = 1'b1;
            fwd_data_d[bru_completion_i.completion_packet[i].dst_reg.rd] =
                bru_completion_i.completion_packet[i].dst_data;
          end
        end
      end
    end
    for (int i = 0; i < LSU_CNT; i++) begin
      if (lsu_completion_i.valid[i]) begin
        free_slot = get_free_slot(slot_used);
        if (free_slot.valid) begin
          lsu_completion_i.consume[i] = 1'b1;
          entries_d[free_slot.idx] = lsu_completion_i.completion_packet[i];
          valid_d[free_slot.idx] = 1'b1;
          slot_used[free_slot.idx] = 1'b1;
          if (lsu_completion_i.completion_packet[i].dst_reg.wen &&
              lsu_completion_i.completion_packet[i].dst_reg.rd != '0) begin
            fwd_valid_d[lsu_completion_i.completion_packet[i].dst_reg.rd] = 1'b1;
            fwd_data_d[lsu_completion_i.completion_packet[i].dst_reg.rd] =
                lsu_completion_i.completion_packet[i].dst_data;
          end
        end
      end
    end

    // control overwrite
    if (head_o.ctrl) begin
      for (int i = 0; i < COMPLETION_BUFFER_SIZE; i++) begin
        if (valid_d[i]) begin
          if (is_flushed(head_o.ctrl, head_o.ctrl_data, entries_d[i].instr_mask)) begin
            if (entries_d[i].dst_reg.wen && entries_d[i].dst_reg.rd != '0) begin
              fwd_valid_d[entries_d[i].dst_reg.rd] = 1'b0;
              fwd_data_d[entries_d[i].dst_reg.rd] = '0;
            end
            valid_d[i] = 1'b0;
            entries_d[i] = '0;
          end else begin
            entries_d[i] = packet_after_ctrl(entries_d[i], head_o.ctrl_data);
          end
        end
      end
    end
  end

  always_ff @(posedge clk) begin
    if (rst) begin
      entries_q <= '{default: '0};
      valid_q <= '{default: 1'b0};
      fwd_valid_q <= '{default: 1'b0};
      fwd_data_q <= '{default: '0};
      scan_base_q <= '0;
    end else begin
      entries_q <= entries_d;
      valid_q <= valid_d;
      fwd_valid_q <= fwd_valid_d;
      fwd_data_q <= fwd_data_d;
      scan_base_q <= scan_base_d;
    end
  end

`ifndef SYNTHESIS
  always_ff @(posedge clk) begin
    int unsigned alu_in_cnt;
    int unsigned mul_in_cnt;
    int unsigned div_in_cnt;
    int unsigned bru_in_cnt;
    int unsigned lsu_in_cnt;
    int unsigned blocked_input_cnt;

    alu_in_cnt = 0;
    mul_in_cnt = 0;
    div_in_cnt = 0;
    bru_in_cnt = 0;
    lsu_in_cnt = 0;
    blocked_input_cnt = 0;
    for (int i = 0; i < ALU_CNT; i++) begin
      alu_in_cnt += int'(alu_completion_i.consume[i]);
      blocked_input_cnt += int'(alu_completion_i.valid[i] && !alu_completion_i.consume[i]);
    end
    for (int i = 0; i < MUL_CNT; i++) begin
      mul_in_cnt += int'(mul_completion_i.consume[i]);
      blocked_input_cnt += int'(mul_completion_i.valid[i] && !mul_completion_i.consume[i]);
    end
    for (int i = 0; i < DIV_CNT; i++) begin
      div_in_cnt += int'(div_completion_i.consume[i]);
      blocked_input_cnt += int'(div_completion_i.valid[i] && !div_completion_i.consume[i]);
    end
    for (int i = 0; i < BRU_CNT; i++) begin
      bru_in_cnt += int'(bru_completion_i.consume[i]);
      blocked_input_cnt += int'(bru_completion_i.valid[i] && !bru_completion_i.consume[i]);
    end
    for (int i = 0; i < LSU_CNT; i++) begin
      lsu_in_cnt += int'(lsu_completion_i.consume[i]);
      blocked_input_cnt += int'(lsu_completion_i.valid[i] && !lsu_completion_i.consume[i]);
    end

    if (rst) begin
      perf_alu_in_cnt <= '0;
      perf_mul_in_cnt <= '0;
      perf_div_in_cnt <= '0;
      perf_bru_in_cnt <= '0;
      perf_lsu_in_cnt <= '0;
      perf_out_valid_cnt <= '0;
      perf_out_consume_cnt <= '0;
      perf_full_cycle_cnt <= '0;
      perf_blocked_input_cnt <= '0;
      perf_occupancy_cycles <= '0;
    end else begin
      perf_alu_in_cnt <= perf_alu_in_cnt + longint'(alu_in_cnt);
      perf_mul_in_cnt <= perf_mul_in_cnt + longint'(mul_in_cnt);
      perf_div_in_cnt <= perf_div_in_cnt + longint'(div_in_cnt);
      perf_bru_in_cnt <= perf_bru_in_cnt + longint'(bru_in_cnt);
      perf_lsu_in_cnt <= perf_lsu_in_cnt + longint'(lsu_in_cnt);
      perf_out_valid_cnt <= perf_out_valid_cnt + longint'(head_o.valid);
      perf_out_consume_cnt <= perf_out_consume_cnt + longint'(head_o.consume);
      perf_full_cycle_cnt <= perf_full_cycle_cnt +
          longint'(get_count(valid_q) == buffer_cnt_t'(COMPLETION_BUFFER_SIZE));
      perf_blocked_input_cnt <= perf_blocked_input_cnt + longint'(blocked_input_cnt);
      perf_occupancy_cycles <= perf_occupancy_cycles + longint'(get_count(valid_q));
    end
  end
`endif

  function automatic logic packet_wakes(
    input logic valid,
    input logic consume,
    input completion_packet_t packet,
    input logic ctrl,
    input core_backend_pkg::ctrl_data_t ctrl_data
  );
    return valid &&
           consume &&
           packet.dst_reg.wen &&
           packet.dst_reg.rd != '0 &&
           !is_flushed(ctrl, ctrl_data, packet.instr_mask);
  endfunction

  function automatic free_slot_t get_free_slot(input logic slot_used[COMPLETION_BUFFER_SIZE]);
    free_slot_t slot;

    slot = '0;
    for (int i = 0; i < COMPLETION_BUFFER_SIZE; i++) begin
      if (!valid_q[i] && !slot_used[i]) begin
        slot.valid = 1'b1;
        slot.idx = buffer_idx_t'(i);
        return slot;
      end
    end
    return slot;
  endfunction

  function automatic buffer_cnt_t get_count(input logic valid[COMPLETION_BUFFER_SIZE]);
    buffer_cnt_t count;

    count = '0;
    for (int i = 0; i < COMPLETION_BUFFER_SIZE; i++) begin
      count += buffer_cnt_t'(valid[i]);
    end
    return count;
  endfunction

  function automatic logic is_flushed(
    input logic ctrl,
    input core_backend_pkg::ctrl_data_t ctrl_data,
    input core_backend_pkg::spec_mask_t instr_mask
  );
    return ctrl && core_backend_pkg::ctrl_flush_packet(ctrl_data, instr_mask);
  endfunction

  function automatic completion_packet_t packet_after_ctrl(
    input completion_packet_t packet,
    input core_backend_pkg::ctrl_data_t ctrl_data
  );
    completion_packet_t out;

    out = packet;
    out.instr_mask = core_backend_pkg::ctrl_apply_mask(ctrl_data, packet.instr_mask);
    return out;
  endfunction

  always_ff @(posedge clk) begin
    if (!rst) begin
      core_log_pkg::perf_log(
        $sformatf("%m"),
        $sformatf(
          "alu_in=%0d mul_in=%0d div_in=%0d bru_in=%0d lsu_in=%0d out_valid_cnt=%0d out_consume_cnt=%0d full_cycles=%0d blocked_inputs=%0d occupancy=%0d curr_occupancy=%0d out_valid=%0b out_consume=%0b alu0=%0b mul0=%0b div0=%0b bru0=%0b lsu0=%0b ctrl=%0b\n",
`ifndef SYNTHESIS
          perf_alu_in_cnt,
          perf_mul_in_cnt,
          perf_div_in_cnt,
          perf_bru_in_cnt,
          perf_lsu_in_cnt,
          perf_out_valid_cnt,
          perf_out_consume_cnt,
          perf_full_cycle_cnt,
          perf_blocked_input_cnt,
          perf_occupancy_cycles,
`else
          0, 0, 0, 0, 0, 0, 0, 0, 0, 0,
`endif
          get_count(valid_q),
          head_o.valid,
          head_o.consume,
          alu_completion_i.valid[0],
          mul_completion_i.valid[0],
          div_completion_i.valid[0],
          bru_completion_i.valid[0],
          lsu_completion_i.valid[0],
          head_o.ctrl
        )
      );
      core_log_pkg::file_log(
        "completion_buffer",
        $sformatf(
          "count=%0d head=%0d out_valid=%0b out_consume=%0b alu0=%0b mul0=%0b div0=%0b bru0=%0b lsu0=%0b ctrl=%0b\n",
          get_count(valid_q),
          head_idx,
          head_o.valid,
          head_o.consume,
          alu_completion_i.valid[0],
          mul_completion_i.valid[0],
          div_completion_i.valid[0],
          bru_completion_i.valid[0],
          lsu_completion_i.valid[0],
          head_o.ctrl
        )
      );
    end
  end

endmodule

`endif
