`ifndef BACKEND_ISSUE_QUEUE_SV
`define BACKEND_ISSUE_QUEUE_SV

`ifdef VERILATOR
`include "include/core/core_conf_pkg.sv"
`include "include/core/core_common_pkg.sv"
`include "include/core/core_backend_pkg.sv"
`include "include/core/core_log_pkg.sv"

`include "src/backend/interface.sv"
`include "src/backend/issue_queue_wakeup.sv"
`include "src/backend/issue_queue_select.sv"
`endif

module issue_queue
  import core_conf_pkg::ISSUE_WIDTH;
  import core_conf_pkg::ISSUE_QUEUE_SIZE;
  import core_conf_pkg::ALU_CNT;
  import core_conf_pkg::MUL_CNT;
  import core_conf_pkg::DIV_CNT;
  import core_conf_pkg::BRU_CNT;
  import core_conf_pkg::LSU_CNT;
  import core_conf_pkg::ISSUE_QUEUE_LOG_SIZE;
  import core_backend_pkg::issue_queue_entry_t;
  import core_backend_pkg::issue_packet_t;
  import core_backend_pkg::issue_select_packet_t;
  import core_backend_pkg::issue_queue_select_t;
(
    input logic clk, rst,
    // pipelien register
    dispatch_iq_reg.dst dispatch_i,
    iq_rr_reg.src rr_packet_o,
    // for insert
    input core_backend_pkg::preg_status_t preg_status_i,
    // for wakeup
    prf_write.receive preg_wreq_i,
    input core_backend_pkg::bypass_status_t bypass_status_i,
    // for select
    input logic alu_available_i[ALU_CNT - 1 : 0],
    input logic mul_available_i[MUL_CNT - 1 : 0],
    input logic div_available_i[DIV_CNT - 1 : 0],
    input logic bru_available_i[BRU_CNT - 1 : 0],
    input logic addr_gen_available_i[LSU_CNT - 1 : 0]
);

  typedef logic [ISSUE_QUEUE_LOG_SIZE : 0] issue_queue_cnt_t;

  issue_queue_entry_t entries_d[ISSUE_QUEUE_SIZE];
  issue_queue_entry_t entries_q[ISSUE_QUEUE_SIZE];
  issue_select_packet_t rr_packet_d[ISSUE_WIDTH];
  issue_select_packet_t rr_packet_q[ISSUE_WIDTH];
  issue_queue_select_t select_packet[ISSUE_WIDTH];
  core_common_pkg::issue_size_t rr_valid_cnt_d, rr_valid_cnt_q;
  core_common_pkg::issue_size_t select_cnt;
  issue_queue_cnt_t free_cnt_d, free_cnt_q;
  logic rs1_wakeup[ISSUE_QUEUE_SIZE];
  logic rs2_wakeup[ISSUE_QUEUE_SIZE];

`ifndef SYNTHESIS
  longint unsigned perf_insert_cnt;
  longint unsigned perf_rr_issue_cnt;
  longint unsigned perf_full_cycle_cnt;
  longint unsigned perf_no_issue_nonempty_cnt;
  longint unsigned perf_ctrl_cnt;
  longint unsigned perf_valid_entry_cycles;
  longint unsigned perf_ready_entry_cycles;
  longint unsigned perf_wait_rs1_cycles;
  longint unsigned perf_wait_rs2_cycles;
  longint unsigned perf_wait_fu_cycles;
  longint unsigned perf_rs1_wb_wakeup_cnt;
  longint unsigned perf_rs2_wb_wakeup_cnt;
  longint unsigned perf_rs1_bypass_wakeup_cnt;
  longint unsigned perf_rs2_bypass_wakeup_cnt;
  longint unsigned perf_insert_rs1_bypass_ready_cnt;
  longint unsigned perf_insert_rs2_bypass_ready_cnt;
`endif

  issue_queue_wakeup issue_queue_wakeup_i (
    .entries_i(entries_q),
    .preg_wreq_i(preg_wreq_i),
    .bypass_status_i(bypass_status_i),
    .rs1_wakeup_o(rs1_wakeup),
    .rs2_wakeup_o(rs2_wakeup)
  );

  issue_queue_select issue_queue_select_i (
    .entries_i(entries_q),
    .alu_available_i(alu_available_i),
    .mul_available_i(mul_available_i),
    .div_available_i(div_available_i),
    .bru_available_i(bru_available_i),
    .addr_gen_available_i(addr_gen_available_i),
    .select_cnt_o(select_cnt),
    .select_o(select_packet)
  );

  always_comb begin
    core_common_pkg::issue_size_t consume_cnt;
    core_common_pkg::issue_size_t insert_cnt;
    logic rr_ready;
    logic insert_used[ISSUE_QUEUE_SIZE];
    logic wb_valid[ISSUE_WIDTH];
    core_backend_pkg::preg_addr_t wb_rd[ISSUE_WIDTH];
    issue_select_packet_t ctrl_rr_packet[ISSUE_WIDTH];
    core_common_pkg::issue_size_t ctrl_rr_cnt;
    logic [core_conf_pkg::ISSUE_LOG_WIDTH - 1 : 0] ctrl_rr_idx;

    // default
    entries_d = entries_q;
    rr_packet_d = rr_packet_q;
    rr_valid_cnt_d = rr_valid_cnt_q;
    free_cnt_d = free_cnt_q;
    consume_cnt = rr_packet_o.consume_cnt;
    insert_cnt = '0;
    rr_ready = 1'b0;
    insert_used = '{default: 1'b0};
    wb_valid = '{default: 1'b0};
    wb_rd = '{default: '0};
    ctrl_rr_packet = '{default: '0};
    ctrl_rr_cnt = '0;
    ctrl_rr_idx = '0;

    dispatch_i.consume_cnt = '0;
    dispatch_i.ctrl = 1'b0;
    dispatch_i.ctrl_data = '0;
    rr_packet_o.valid_cnt = rr_valid_cnt_q;
    rr_packet_o.issue_packet = rr_packet_q;

    // normal dataflow
    for (int i = 0; i < ISSUE_WIDTH; i++) begin
      wb_valid[i] = preg_wreq_i.valid[i];
      wb_rd[i] = preg_wreq_i.rd[i];
    end

    if (consume_cnt > rr_valid_cnt_q) begin
      consume_cnt = rr_valid_cnt_q;
    end

    rr_valid_cnt_d = rr_valid_cnt_q - consume_cnt;
    for (int i = 0; i < ISSUE_WIDTH; i++) begin
      rr_packet_d[i] = get_remaining_packet(rr_packet_q, consume_cnt, i);
    end
    rr_ready = rr_valid_cnt_d == '0;

    for (int i = 0; i < ISSUE_QUEUE_SIZE; i++) begin
      if (entries_d[i].valid) begin
        entries_d[i].rs1_ready |= rs1_wakeup[i];
        entries_d[i].rs2_ready |= rs2_wakeup[i];
      end
    end

    if (rr_ready) begin
      rr_valid_cnt_d = select_cnt;
      rr_packet_d = '{default: '0};
      for (int i = 0; i < ISSUE_WIDTH; i++) begin
        if (core_common_pkg::issue_size_t'(i) < select_cnt && select_packet[i].valid) begin
          rr_packet_d[i] = '{
            packet: entries_q[select_packet[i].idx].packet,
            lane: select_packet[i].lane
          };
          entries_d[select_packet[i].idx].valid = 1'b0;
        end
      end
    end

    insert_cnt = min_issue_queue_cnt(dispatch_i.valid_cnt, free_cnt_q);
    dispatch_i.consume_cnt = insert_cnt;
    for (int pkt = 0; pkt < ISSUE_WIDTH; pkt++) begin
      if (core_common_pkg::issue_size_t'(pkt) < insert_cnt) begin
        for (int slot = 0; slot < ISSUE_QUEUE_SIZE; slot++) begin
          if (!entries_q[slot].valid && !insert_used[slot]) begin
            entries_d[slot] = make_entry(dispatch_i.issue_packet[pkt], preg_status_i, wb_valid, wb_rd);
            insert_used[slot] = 1'b1;
            break;
          end
        end
      end
    end

    // control overwrite
    dispatch_i.ctrl = rr_packet_o.ctrl;
    dispatch_i.ctrl_data = rr_packet_o.ctrl_data;
    if (dispatch_i.ctrl) begin
      for (int i = 0; i < ISSUE_QUEUE_SIZE; i++) begin
        if (entries_d[i].valid) begin
          if (core_backend_pkg::ctrl_flush_packet(dispatch_i.ctrl_data, entries_d[i].packet.instr_mask)) begin
            entries_d[i] = '0;
          end else begin
            entries_d[i].packet.instr_mask =
                core_backend_pkg::ctrl_apply_mask(dispatch_i.ctrl_data, entries_d[i].packet.instr_mask);
          end
        end
      end
      for (int i = 0; i < ISSUE_WIDTH; i++) begin
        if (core_common_pkg::issue_size_t'(i) < rr_valid_cnt_d) begin
          if (core_backend_pkg::ctrl_flush_packet(
              dispatch_i.ctrl_data, rr_packet_d[i].packet.instr_mask)) begin
            rr_packet_d[i] = '0;
          end else begin
            ctrl_rr_idx = ctrl_rr_cnt[core_conf_pkg::ISSUE_LOG_WIDTH - 1 : 0];
            ctrl_rr_packet[ctrl_rr_idx] = rr_packet_d[i];
            ctrl_rr_packet[ctrl_rr_idx].packet.instr_mask =
                core_backend_pkg::ctrl_apply_mask(
                  dispatch_i.ctrl_data, rr_packet_d[i].packet.instr_mask
                );
            ctrl_rr_cnt++;
          end
        end
      end
      rr_packet_d = ctrl_rr_packet;
      rr_valid_cnt_d = ctrl_rr_cnt;
    end

    free_cnt_d = get_free_cnt(entries_d);
  end

  always_ff @(posedge clk) begin
    if (rst) begin
      entries_q <= '{default: '0};
      rr_packet_q <= '{default: '0};
      rr_valid_cnt_q <= '0;
      free_cnt_q <= issue_queue_cnt_t'(ISSUE_QUEUE_SIZE);
    end else begin
      entries_q <= entries_d;
      rr_packet_q <= rr_packet_d;
      rr_valid_cnt_q <= rr_valid_cnt_d;
      free_cnt_q <= free_cnt_d;
    end
  end

  function automatic issue_queue_entry_t make_entry(
    input issue_packet_t packet,
    input core_backend_pkg::preg_status_t status,
    input logic wb_valid[ISSUE_WIDTH],
    input core_backend_pkg::preg_addr_t wb_rd[ISSUE_WIDTH]
  );
    return '{
      valid: 1'b1,
      rs1_ready: status[packet.reg_path.src.rs1] ||
          get_wakeup(packet.reg_path.src.rs1, wb_valid, wb_rd) ||
          get_bypass_wakeup(packet.reg_path.src.rs1),
      rs2_ready: !packet.reg_path.src.use_rs2 ||
          status[packet.reg_path.src.rs2] ||
          get_wakeup(packet.reg_path.src.rs2, wb_valid, wb_rd) ||
          get_bypass_wakeup(packet.reg_path.src.rs2),
      packet: packet
    };
  endfunction

  function automatic logic get_wakeup(
    input core_backend_pkg::preg_addr_t rs,
    input logic wb_valid[ISSUE_WIDTH],
    input core_backend_pkg::preg_addr_t wb_rd[ISSUE_WIDTH]
  );
    for (int i = 0; i < ISSUE_WIDTH; i++) begin
      if (wb_valid[i] && wb_rd[i] != '0 && wb_rd[i] == rs) begin
        return 1'b1;
      end
    end
    return 1'b0;
  endfunction

  function automatic logic get_bypass_wakeup(input core_backend_pkg::preg_addr_t rs);
    return rs != '0 && bypass_status_i.valid[rs];
  endfunction

  function automatic issue_select_packet_t get_remaining_packet(
    input issue_select_packet_t packet[ISSUE_WIDTH],
    input core_common_pkg::issue_size_t consume_cnt,
    input int idx
  );
    int src_idx;

    src_idx = idx + int'(consume_cnt);
    if (src_idx < ISSUE_WIDTH) begin
      return packet[src_idx];
    end
    return '0;
  endfunction

  function automatic core_common_pkg::issue_size_t min_issue_queue_cnt(
    input core_common_pkg::issue_size_t requested_cnt,
    input issue_queue_cnt_t free_cnt
  );
    if (free_cnt < issue_queue_cnt_t'(requested_cnt)) begin
      return core_common_pkg::issue_size_t'(free_cnt);
    end
    return requested_cnt;
  endfunction

  function automatic issue_queue_cnt_t get_free_cnt(
    input issue_queue_entry_t entries[ISSUE_QUEUE_SIZE]
  );
    issue_queue_cnt_t free_cnt;

    free_cnt = '0;
    for (int i = 0; i < ISSUE_QUEUE_SIZE; i++) begin
      free_cnt += issue_queue_cnt_t'(!entries[i].valid);
    end
    return free_cnt;
  endfunction

`ifndef SYNTHESIS
  always_ff @(posedge clk) begin
    int unsigned occupancy;
    int unsigned ready_entry_cnt;
    int unsigned wait_rs1_cnt;
    int unsigned wait_rs2_cnt;
    int unsigned wait_fu_cnt;
    int unsigned rs1_wb_wakeup_cnt;
    int unsigned rs2_wb_wakeup_cnt;
    int unsigned rs1_bypass_wakeup_cnt;
    int unsigned rs2_bypass_wakeup_cnt;
    int unsigned insert_rs1_bypass_ready_cnt;
    int unsigned insert_rs2_bypass_ready_cnt;
    logic any_fu_ready;

    occupancy = 0;
    ready_entry_cnt = 0;
    wait_rs1_cnt = 0;
    wait_rs2_cnt = 0;
    wait_fu_cnt = 0;
    rs1_wb_wakeup_cnt = 0;
    rs2_wb_wakeup_cnt = 0;
    rs1_bypass_wakeup_cnt = 0;
    rs2_bypass_wakeup_cnt = 0;
    insert_rs1_bypass_ready_cnt = 0;
    insert_rs2_bypass_ready_cnt = 0;
    for (int i = 0; i < ISSUE_QUEUE_SIZE; i++) begin
      occupancy += int'(entries_q[i].valid);
      if (entries_q[i].valid) begin
        if (!entries_q[i].rs1_ready) begin
          wait_rs1_cnt++;
        end else if (!entries_q[i].rs2_ready) begin
          wait_rs2_cnt++;
        end else begin
          any_fu_ready = get_fu_ready(entries_q[i].packet.instr.instr_type);
          if (any_fu_ready) ready_entry_cnt++; else wait_fu_cnt++;
        end
        if (!entries_q[i].rs1_ready &&
            get_wakeup(entries_q[i].packet.reg_path.src.rs1, preg_wreq_i.valid, preg_wreq_i.rd)) begin
          rs1_wb_wakeup_cnt++;
        end
        if (!entries_q[i].rs1_ready &&
            get_bypass_wakeup(entries_q[i].packet.reg_path.src.rs1)) begin
          rs1_bypass_wakeup_cnt++;
        end
        if (!entries_q[i].rs2_ready &&
            entries_q[i].packet.reg_path.src.use_rs2 &&
            get_wakeup(entries_q[i].packet.reg_path.src.rs2, preg_wreq_i.valid, preg_wreq_i.rd)) begin
          rs2_wb_wakeup_cnt++;
        end
        if (!entries_q[i].rs2_ready &&
            entries_q[i].packet.reg_path.src.use_rs2 &&
            get_bypass_wakeup(entries_q[i].packet.reg_path.src.rs2)) begin
          rs2_bypass_wakeup_cnt++;
        end
      end
    end
    for (int i = 0; i < ISSUE_WIDTH; i++) begin
      if (core_common_pkg::issue_size_t'(i) < dispatch_i.consume_cnt) begin
        if (get_bypass_wakeup(dispatch_i.issue_packet[i].reg_path.src.rs1)) begin
          insert_rs1_bypass_ready_cnt++;
        end
        if (dispatch_i.issue_packet[i].reg_path.src.use_rs2 &&
            get_bypass_wakeup(dispatch_i.issue_packet[i].reg_path.src.rs2)) begin
          insert_rs2_bypass_ready_cnt++;
        end
      end
    end

    if (rst) begin
      perf_insert_cnt <= '0;
      perf_rr_issue_cnt <= '0;
      perf_full_cycle_cnt <= '0;
      perf_no_issue_nonempty_cnt <= '0;
      perf_ctrl_cnt <= '0;
      perf_valid_entry_cycles <= '0;
      perf_ready_entry_cycles <= '0;
      perf_wait_rs1_cycles <= '0;
      perf_wait_rs2_cycles <= '0;
      perf_wait_fu_cycles <= '0;
      perf_rs1_wb_wakeup_cnt <= '0;
      perf_rs2_wb_wakeup_cnt <= '0;
      perf_rs1_bypass_wakeup_cnt <= '0;
      perf_rs2_bypass_wakeup_cnt <= '0;
      perf_insert_rs1_bypass_ready_cnt <= '0;
      perf_insert_rs2_bypass_ready_cnt <= '0;
    end else begin
      perf_insert_cnt <= perf_insert_cnt + longint'(dispatch_i.consume_cnt);
      perf_rr_issue_cnt <= perf_rr_issue_cnt + longint'(rr_packet_o.valid_cnt);
      perf_full_cycle_cnt <= perf_full_cycle_cnt + longint'(occupancy == ISSUE_QUEUE_SIZE);
      perf_no_issue_nonempty_cnt <= perf_no_issue_nonempty_cnt +
          longint'(occupancy != 0 && rr_packet_o.valid_cnt == '0);
      perf_ctrl_cnt <= perf_ctrl_cnt + longint'(dispatch_i.ctrl);
      perf_valid_entry_cycles <= perf_valid_entry_cycles + longint'(occupancy);
      perf_ready_entry_cycles <= perf_ready_entry_cycles + longint'(ready_entry_cnt);
      perf_wait_rs1_cycles <= perf_wait_rs1_cycles + longint'(wait_rs1_cnt);
      perf_wait_rs2_cycles <= perf_wait_rs2_cycles + longint'(wait_rs2_cnt);
      perf_wait_fu_cycles <= perf_wait_fu_cycles + longint'(wait_fu_cnt);
      perf_rs1_wb_wakeup_cnt <= perf_rs1_wb_wakeup_cnt + longint'(rs1_wb_wakeup_cnt);
      perf_rs2_wb_wakeup_cnt <= perf_rs2_wb_wakeup_cnt + longint'(rs2_wb_wakeup_cnt);
      perf_rs1_bypass_wakeup_cnt <=
          perf_rs1_bypass_wakeup_cnt + longint'(rs1_bypass_wakeup_cnt);
      perf_rs2_bypass_wakeup_cnt <=
          perf_rs2_bypass_wakeup_cnt + longint'(rs2_bypass_wakeup_cnt);
      perf_insert_rs1_bypass_ready_cnt <=
          perf_insert_rs1_bypass_ready_cnt + longint'(insert_rs1_bypass_ready_cnt);
      perf_insert_rs2_bypass_ready_cnt <=
          perf_insert_rs2_bypass_ready_cnt + longint'(insert_rs2_bypass_ready_cnt);
    end
  end

  function automatic logic get_fu_ready(input core_common_pkg::instr_type_e instr_type);
    unique case (instr_type)
      core_common_pkg::INSTR_ALU: begin
        for (int i = 0; i < ALU_CNT; i++) if (alu_available_i[i]) return 1'b1;
      end
      core_common_pkg::INSTR_MUL: begin
        for (int i = 0; i < MUL_CNT; i++) if (mul_available_i[i]) return 1'b1;
      end
      core_common_pkg::INSTR_DIV: begin
        for (int i = 0; i < DIV_CNT; i++) if (div_available_i[i]) return 1'b1;
      end
      core_common_pkg::INSTR_BR: begin
        for (int i = 0; i < BRU_CNT; i++) if (bru_available_i[i]) return 1'b1;
      end
      core_common_pkg::INSTR_LS: begin
        for (int i = 0; i < LSU_CNT; i++) if (addr_gen_available_i[i]) return 1'b1;
      end
      default: begin
      end
    endcase
    return 1'b0;
  endfunction
`endif

  always_ff @(posedge clk) begin
    int unsigned occupancy;

    occupancy = 0;
    for (int i = 0; i < ISSUE_QUEUE_SIZE; i++) occupancy += int'(entries_q[i].valid);

    if (!rst) begin
      core_log_pkg::perf_log(
        $sformatf("%m"),
        $sformatf(
          "inserted=%0d rr_issued=%0d full_cycles=%0d no_issue_nonempty=%0d ctrl_cnt=%0d valid_entry_cycles=%0d ready_entry_cycles=%0d wait_rs1=%0d wait_rs2=%0d wait_fu=%0d rs1_wb_wakeup=%0d rs2_wb_wakeup=%0d rs1_bypass_wakeup=%0d rs2_bypass_wakeup=%0d insert_rs1_bypass_ready=%0d insert_rs2_bypass_ready=%0d occupancy=%0d curr_occupancy=%0d free_cnt=%0d dispatch_cnt=%0d dispatch_consume=%0d select_cnt=%0d rr_cnt=%0d rr_consume=%0d wb0=%0b bypass0=%0b ctrl=%0b\n",
`ifndef SYNTHESIS
          perf_insert_cnt,
          perf_rr_issue_cnt,
          perf_full_cycle_cnt,
          perf_no_issue_nonempty_cnt,
          perf_ctrl_cnt,
          perf_valid_entry_cycles,
          perf_ready_entry_cycles,
          perf_wait_rs1_cycles,
          perf_wait_rs2_cycles,
          perf_wait_fu_cycles,
          perf_rs1_wb_wakeup_cnt,
          perf_rs2_wb_wakeup_cnt,
          perf_rs1_bypass_wakeup_cnt,
          perf_rs2_bypass_wakeup_cnt,
          perf_insert_rs1_bypass_ready_cnt,
          perf_insert_rs2_bypass_ready_cnt,
          perf_valid_entry_cycles,
`else
          0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0,
`endif
          occupancy,
          free_cnt_q,
          dispatch_i.valid_cnt,
          dispatch_i.consume_cnt,
          select_cnt,
          rr_packet_o.valid_cnt,
          rr_packet_o.consume_cnt,
          preg_wreq_i.valid[0],
          bypass_status_i.valid[0],
          dispatch_i.ctrl
        )
      );
      core_log_pkg::file_log(
        "issue_queue",
        $sformatf(
          "dispatch_cnt=%0d dispatch_consume=%0d free_cnt=%0d select_cnt=%0d rr_valid=%0d rr_consume=%0d wb_valid0=%0b wb_rd0=%0d ctrl=%0b\n",
          dispatch_i.valid_cnt,
          dispatch_i.consume_cnt,
          free_cnt_q,
          select_cnt,
          rr_packet_o.valid_cnt,
          rr_packet_o.consume_cnt,
          preg_wreq_i.valid[0],
          preg_wreq_i.rd[0],
          dispatch_i.ctrl
        )
      );
    end
  end

endmodule

`endif
