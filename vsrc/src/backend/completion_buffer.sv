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
    completion_wb_reg.src head_o
);

  typedef logic [COMPLETION_BUFFER_LOG_SIZE - 1 : 0] buffer_idx_t;
  typedef logic [COMPLETION_BUFFER_LOG_SIZE : 0] buffer_ptr_t;

  completion_packet_t entries_d[COMPLETION_BUFFER_SIZE];
  completion_packet_t entries_q[COMPLETION_BUFFER_SIZE];
  buffer_ptr_t head_ptr_d, head_ptr_q;
  buffer_ptr_t tail_ptr_d, tail_ptr_q;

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

  assign head_o.valid = !is_empty(head_ptr_q, tail_ptr_q);
  assign head_o.completion_packet = entries_q[get_idx(head_ptr_q)];

  always_comb begin
    completion_packet_t compact_entries[COMPLETION_BUFFER_SIZE];
    buffer_ptr_t compact_read_ptr;
    buffer_ptr_t compact_count;

    // default
    entries_d = entries_q;
    head_ptr_d = head_ptr_q;
    tail_ptr_d = tail_ptr_q;
    compact_entries = '{default: '0};
    compact_read_ptr = '0;
    compact_count = '0;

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
    if (head_o.consume && !is_empty(head_ptr_d, tail_ptr_d)) begin
      entries_d[get_idx(head_ptr_d)] = '0;
      head_ptr_d++;
    end

    for (int i = 0; i < ALU_CNT; i++) begin
      if (alu_completion_i.valid[i] && can_enqueue(head_ptr_d, tail_ptr_d)) begin
        alu_completion_i.consume[i] = 1'b1;
        entries_d[get_idx(tail_ptr_d)] = alu_completion_i.completion_packet[i];
        tail_ptr_d++;
      end
    end
    for (int i = 0; i < MUL_CNT; i++) begin
      if (mul_completion_i.valid[i] && can_enqueue(head_ptr_d, tail_ptr_d)) begin
        mul_completion_i.consume[i] = 1'b1;
        entries_d[get_idx(tail_ptr_d)] = mul_completion_i.completion_packet[i];
        tail_ptr_d++;
      end
    end
    for (int i = 0; i < DIV_CNT; i++) begin
      if (div_completion_i.valid[i] && can_enqueue(head_ptr_d, tail_ptr_d)) begin
        div_completion_i.consume[i] = 1'b1;
        entries_d[get_idx(tail_ptr_d)] = div_completion_i.completion_packet[i];
        tail_ptr_d++;
      end
    end
    for (int i = 0; i < BRU_CNT; i++) begin
      if (bru_completion_i.valid[i] && can_enqueue(head_ptr_d, tail_ptr_d)) begin
        bru_completion_i.consume[i] = 1'b1;
        entries_d[get_idx(tail_ptr_d)] = bru_completion_i.completion_packet[i];
        tail_ptr_d++;
      end
    end
    for (int i = 0; i < LSU_CNT; i++) begin
      if (lsu_completion_i.valid[i] && can_enqueue(head_ptr_d, tail_ptr_d)) begin
        lsu_completion_i.consume[i] = 1'b1;
        entries_d[get_idx(tail_ptr_d)] = lsu_completion_i.completion_packet[i];
        tail_ptr_d++;
      end
    end

    // control overwrite
    if (head_o.ctrl) begin
      compact_read_ptr = head_ptr_d;
      compact_count = '0;
      for (int i = 0; i < COMPLETION_BUFFER_SIZE; i++) begin
        if (buffer_ptr_t'(i) < get_count(head_ptr_d, tail_ptr_d)) begin
          if (!is_flushed(head_o.ctrl, head_o.ctrl_data,
                          entries_d[get_idx(compact_read_ptr)].instr_mask)) begin
            compact_entries[get_idx(compact_count)] =
                packet_after_ctrl(entries_d[get_idx(compact_read_ptr)], head_o.ctrl_data);
            compact_count++;
          end
          compact_read_ptr++;
        end
      end
      entries_d = compact_entries;
      head_ptr_d = '0;
      tail_ptr_d = compact_count;
    end
  end

  always_ff @(posedge clk) begin
    if (rst) begin
      entries_q <= '{default: '0};
      head_ptr_q <= '0;
      tail_ptr_q <= '0;
    end else begin
      entries_q <= entries_d;
      head_ptr_q <= head_ptr_d;
      tail_ptr_q <= tail_ptr_d;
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
          longint'(get_count(head_ptr_q, tail_ptr_q) == buffer_ptr_t'(COMPLETION_BUFFER_SIZE));
      perf_blocked_input_cnt <= perf_blocked_input_cnt + longint'(blocked_input_cnt);
      perf_occupancy_cycles <= perf_occupancy_cycles + longint'(get_count(head_ptr_q, tail_ptr_q));
    end
  end
`endif

  function automatic buffer_idx_t get_idx(input buffer_ptr_t ptr);
    return buffer_idx_t'(ptr);
  endfunction

  function automatic buffer_ptr_t get_count(
    input buffer_ptr_t head_ptr,
    input buffer_ptr_t tail_ptr
  );
    return tail_ptr - head_ptr;
  endfunction

  function automatic logic is_empty(
    input buffer_ptr_t head_ptr,
    input buffer_ptr_t tail_ptr
  );
    return get_count(head_ptr, tail_ptr) == '0;
  endfunction

  function automatic logic can_enqueue(
    input buffer_ptr_t head_ptr,
    input buffer_ptr_t tail_ptr
  );
    return get_count(head_ptr, tail_ptr) < buffer_ptr_t'(COMPLETION_BUFFER_SIZE);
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
      core_log_pkg::file_log(
        "completion_buffer",
        $sformatf(
          "count=%0d head=%0d tail=%0d out_valid=%0b out_consume=%0b alu0=%0b mul0=%0b div0=%0b bru0=%0b lsu0=%0b ctrl=%0b\n",
          get_count(head_ptr_q, tail_ptr_q),
          head_ptr_q,
          tail_ptr_q,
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
          get_count(head_ptr_q, tail_ptr_q),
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
