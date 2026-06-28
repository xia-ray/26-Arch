`ifndef BACKEND_ISSUE_QUEUE_SV
`define BACKEND_ISSUE_QUEUE_SV

`ifdef VERILATOR
`include "include/common.sv"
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
  import core_backend_pkg::issue_queue_select_t;
(
    input logic clk, rst,
    // pipeline register
    rr_iq_reg.dst issue_entry_i,
    iq_alu_reg.src alu_exec_o,
    iq_mul_reg.src mul_exec_o,
    iq_div_reg.src div_exec_o,
    iq_bru_reg.src bru_exec_o,
    iq_addr_gen_reg.src addr_gen_exec_o,
    // for wakeup
    input core_backend_pkg::bypass_status_t bypass_status_i
);

  typedef logic [ISSUE_QUEUE_LOG_SIZE : 0] issue_queue_cnt_t;

  issue_queue_entry_t entries_d[ISSUE_QUEUE_SIZE];
  issue_queue_entry_t entries_q[ISSUE_QUEUE_SIZE];
  core_backend_pkg::alu_exec_packet_t alu_packet_d[ALU_CNT], alu_packet_q[ALU_CNT];
  core_backend_pkg::mul_exec_packet_t mul_packet_d[MUL_CNT], mul_packet_q[MUL_CNT];
  core_backend_pkg::div_exec_packet_t div_packet_d[DIV_CNT], div_packet_q[DIV_CNT];
  core_backend_pkg::bru_exec_packet_t bru_packet_d[BRU_CNT], bru_packet_q[BRU_CNT];
  core_backend_pkg::addr_gen_exec_packet_t addr_gen_packet_d[LSU_CNT], addr_gen_packet_q[LSU_CNT];
  logic alu_valid_d[ALU_CNT], alu_valid_q[ALU_CNT];
  logic mul_valid_d[MUL_CNT], mul_valid_q[MUL_CNT];
  logic div_valid_d[DIV_CNT], div_valid_q[DIV_CNT];
  logic bru_valid_d[BRU_CNT], bru_valid_q[BRU_CNT];
  logic addr_gen_valid_d[LSU_CNT], addr_gen_valid_q[LSU_CNT];
  logic alu_available[ALU_CNT];
  logic mul_available[MUL_CNT];
  logic div_available[DIV_CNT];
  logic bru_available[BRU_CNT];
  logic addr_gen_available[LSU_CNT];
  issue_queue_select_t select_packet[ISSUE_WIDTH];
  core_common_pkg::issue_size_t select_cnt;
  issue_queue_cnt_t free_cnt_d, free_cnt_q;
  logic rs1_wakeup[ISSUE_QUEUE_SIZE];
  logic rs2_wakeup[ISSUE_QUEUE_SIZE];
  logic rs1_data_valid[ISSUE_QUEUE_SIZE];
  logic rs2_data_valid[ISSUE_QUEUE_SIZE];
  common::word_t rs1_data[ISSUE_QUEUE_SIZE];
  common::word_t rs2_data[ISSUE_QUEUE_SIZE];

`ifndef SYNTHESIS
  longint unsigned perf_insert_cnt;
  longint unsigned perf_issue_cnt;
  longint unsigned perf_full_cycle_cnt;
  longint unsigned perf_no_issue_nonempty_cnt;
  longint unsigned perf_ctrl_cnt;
  longint unsigned perf_valid_entry_cycles;
  longint unsigned perf_ready_entry_cycles;
  longint unsigned perf_wait_rs1_cycles;
  longint unsigned perf_wait_rs2_cycles;
  longint unsigned perf_wait_fu_cycles;
  longint unsigned perf_rs1_bypass_wakeup_cnt;
  longint unsigned perf_rs2_bypass_wakeup_cnt;
  longint unsigned perf_insert_rs1_bypass_ready_cnt;
  longint unsigned perf_insert_rs2_bypass_ready_cnt;
`endif

  issue_queue_wakeup issue_queue_wakeup_i (
    .entries_i(entries_q),
    .bypass_status_i(bypass_status_i),
    .rs1_wakeup_o(rs1_wakeup),
    .rs2_wakeup_o(rs2_wakeup),
    .rs1_data_valid_o(rs1_data_valid),
    .rs1_data_o(rs1_data),
    .rs2_data_valid_o(rs2_data_valid),
    .rs2_data_o(rs2_data)
  );

  issue_queue_select issue_queue_select_i (
    .entries_i(entries_q),
    .alu_available_i(alu_available),
    .mul_available_i(mul_available),
    .div_available_i(div_available),
    .bru_available_i(bru_available),
    .addr_gen_available_i(addr_gen_available),
    .select_cnt_o(select_cnt),
    .select_o(select_packet)
  );

  always_comb begin
    // default
    for (int i = 0; i < ALU_CNT; i++) alu_available[i] = !alu_valid_q[i];
    for (int i = 0; i < MUL_CNT; i++) mul_available[i] = !mul_valid_q[i];
    for (int i = 0; i < DIV_CNT; i++) div_available[i] = !div_valid_q[i];
    for (int i = 0; i < BRU_CNT; i++) bru_available[i] = !bru_valid_q[i];
    for (int i = 0; i < LSU_CNT; i++) begin
      addr_gen_available[i] = !addr_gen_valid_q[i];
    end

    // normal dataflow

    // control overwrite
  end

  always_comb begin
    core_common_pkg::issue_size_t insert_cnt;
    logic insert_used[ISSUE_QUEUE_SIZE];
    logic insert_found[ISSUE_WIDTH];
    issue_queue_entry_t selected_entry;
    core_backend_pkg::fu_lane_t selected_lane;

    // default
    entries_d = entries_q;
    alu_packet_d = alu_packet_q;
    mul_packet_d = mul_packet_q;
    div_packet_d = div_packet_q;
    bru_packet_d = bru_packet_q;
    addr_gen_packet_d = addr_gen_packet_q;
    alu_valid_d = alu_valid_q;
    mul_valid_d = mul_valid_q;
    div_valid_d = div_valid_q;
    bru_valid_d = bru_valid_q;
    addr_gen_valid_d = addr_gen_valid_q;
    free_cnt_d = free_cnt_q;
    insert_cnt = '0;
    insert_used = '{default: 1'b0};
    insert_found = '{default: 1'b0};
    selected_entry = '0;
    selected_lane = '0;

    issue_entry_i.consume_cnt = '0;
    issue_entry_i.ctrl = 1'b0;
    issue_entry_i.ctrl_data = '0;
    for (int i = 0; i < ALU_CNT; i++) begin
      alu_exec_o.valid[i] = alu_valid_q[i];
      alu_exec_o.exec_packet[i] = alu_packet_q[i];
    end
    for (int i = 0; i < MUL_CNT; i++) begin
      mul_exec_o.valid[i] = mul_valid_q[i];
      mul_exec_o.exec_packet[i] = mul_packet_q[i];
    end
    for (int i = 0; i < DIV_CNT; i++) begin
      div_exec_o.valid[i] = div_valid_q[i];
      div_exec_o.exec_packet[i] = div_packet_q[i];
    end
    for (int i = 0; i < BRU_CNT; i++) begin
      bru_exec_o.valid[i] = bru_valid_q[i];
      bru_exec_o.exec_packet[i] = bru_packet_q[i];
    end
    for (int i = 0; i < LSU_CNT; i++) begin
      addr_gen_exec_o.valid[i] = addr_gen_valid_q[i];
      addr_gen_exec_o.exec_packet[i] = addr_gen_packet_q[i];
    end

    // normal dataflow
    for (int i = 0; i < ALU_CNT; i++) if (alu_exec_o.consume[i]) alu_valid_d[i] = 1'b0;
    for (int i = 0; i < MUL_CNT; i++) if (mul_exec_o.consume[i]) mul_valid_d[i] = 1'b0;
    for (int i = 0; i < DIV_CNT; i++) if (div_exec_o.consume[i]) div_valid_d[i] = 1'b0;
    for (int i = 0; i < BRU_CNT; i++) if (bru_exec_o.consume[i]) bru_valid_d[i] = 1'b0;
    for (int i = 0; i < LSU_CNT; i++) begin
      if (addr_gen_exec_o.consume[i]) addr_gen_valid_d[i] = 1'b0;
    end

    for (int i = 0; i < ISSUE_QUEUE_SIZE; i++) begin
      if (entries_d[i].valid) begin
        entries_d[i].rs1_ready |= rs1_wakeup[i];
        entries_d[i].rs2_ready |= rs2_wakeup[i];
        if (rs1_data_valid[i]) begin
          entries_d[i].rs1_data_valid = 1'b1;
          entries_d[i].rs1_data = rs1_data[i];
        end
        if (rs2_data_valid[i]) begin
          entries_d[i].rs2_data_valid = 1'b1;
          entries_d[i].rs2_data = rs2_data[i];
        end
      end
    end

    for (int i = 0; i < ISSUE_WIDTH; i++) begin
      if (core_common_pkg::issue_size_t'(i) < select_cnt && select_packet[i].valid) begin
        selected_entry = entries_q[select_packet[i].idx];
        selected_lane = select_packet[i].lane;
        unique case (selected_entry.packet.instr.instr_type)
          core_common_pkg::INSTR_ALU: begin
            alu_valid_d[selected_lane] = 1'b1;
            alu_packet_d[selected_lane] = make_alu_packet(selected_entry);
          end
          core_common_pkg::INSTR_MUL: begin
            mul_valid_d[selected_lane] = 1'b1;
            mul_packet_d[selected_lane] = make_mul_packet(selected_entry);
          end
          core_common_pkg::INSTR_DIV: begin
            div_valid_d[selected_lane] = 1'b1;
            div_packet_d[selected_lane] = make_div_packet(selected_entry);
          end
          core_common_pkg::INSTR_BR: begin
            bru_valid_d[selected_lane] = 1'b1;
            bru_packet_d[selected_lane] = make_bru_packet(selected_entry);
          end
          core_common_pkg::INSTR_LS: begin
            addr_gen_valid_d[selected_lane] = 1'b1;
            addr_gen_packet_d[selected_lane] = make_addr_gen_packet(selected_entry);
          end
          default: begin
          end
        endcase
        entries_d[select_packet[i].idx].valid = 1'b0;
      end
    end

    insert_cnt = min_issue_queue_cnt(issue_entry_i.valid_cnt, free_cnt_q);
    issue_entry_i.consume_cnt = insert_cnt;
    for (int pkt = 0; pkt < ISSUE_WIDTH; pkt++) begin
      if (core_common_pkg::issue_size_t'(pkt) < insert_cnt) begin
        for (int slot = 0; slot < ISSUE_QUEUE_SIZE; slot++) begin
          if (!insert_found[pkt] && !entries_q[slot].valid && !insert_used[slot]) begin
            entries_d[slot] = issue_entry_i.packet[pkt];
            insert_used[slot] = 1'b1;
            insert_found[pkt] = 1'b1;
          end
        end
      end
    end

    // control overwrite
    for (int i = 0; i < ALU_CNT; i++) begin
      if (alu_exec_o.ctrl[i]) begin
        issue_entry_i.ctrl = 1'b1;
        issue_entry_i.ctrl_data = alu_exec_o.ctrl_data[i];
      end
    end
    for (int i = 0; i < MUL_CNT; i++) begin
      if (mul_exec_o.ctrl[i]) begin
        issue_entry_i.ctrl = 1'b1;
        issue_entry_i.ctrl_data = mul_exec_o.ctrl_data[i];
      end
    end
    for (int i = 0; i < DIV_CNT; i++) begin
      if (div_exec_o.ctrl[i]) begin
        issue_entry_i.ctrl = 1'b1;
        issue_entry_i.ctrl_data = div_exec_o.ctrl_data[i];
      end
    end
    for (int i = 0; i < BRU_CNT; i++) begin
      if (bru_exec_o.ctrl[i]) begin
        issue_entry_i.ctrl = 1'b1;
        issue_entry_i.ctrl_data = bru_exec_o.ctrl_data[i];
      end
    end
    for (int i = 0; i < LSU_CNT; i++) begin
      if (addr_gen_exec_o.ctrl[i]) begin
        issue_entry_i.ctrl = 1'b1;
        issue_entry_i.ctrl_data = addr_gen_exec_o.ctrl_data[i];
      end
    end
    if (issue_entry_i.ctrl) begin
      for (int i = 0; i < ISSUE_QUEUE_SIZE; i++) begin
        if (entries_d[i].valid) begin
          if (core_backend_pkg::ctrl_flush_packet(issue_entry_i.ctrl_data, entries_d[i].packet.instr_mask)) begin
            entries_d[i] = '0;
          end else begin
            entries_d[i].packet.instr_mask =
                core_backend_pkg::ctrl_apply_mask(issue_entry_i.ctrl_data, entries_d[i].packet.instr_mask);
          end
        end
      end
      for (int i = 0; i < ALU_CNT; i++) begin
        if (alu_valid_d[i]) begin
          if (core_backend_pkg::ctrl_flush_packet(issue_entry_i.ctrl_data, alu_packet_d[i].instr_mask)) begin
            alu_valid_d[i] = 1'b0;
            alu_packet_d[i] = '0;
          end else begin
            alu_packet_d[i].instr_mask =
                core_backend_pkg::ctrl_apply_mask(issue_entry_i.ctrl_data, alu_packet_d[i].instr_mask);
          end
        end
      end
      for (int i = 0; i < MUL_CNT; i++) begin
        if (mul_valid_d[i]) begin
          if (core_backend_pkg::ctrl_flush_packet(issue_entry_i.ctrl_data, mul_packet_d[i].instr_mask)) begin
            mul_valid_d[i] = 1'b0;
            mul_packet_d[i] = '0;
          end else begin
            mul_packet_d[i].instr_mask =
                core_backend_pkg::ctrl_apply_mask(issue_entry_i.ctrl_data, mul_packet_d[i].instr_mask);
          end
        end
      end
      for (int i = 0; i < DIV_CNT; i++) begin
        if (div_valid_d[i]) begin
          if (core_backend_pkg::ctrl_flush_packet(issue_entry_i.ctrl_data, div_packet_d[i].instr_mask)) begin
            div_valid_d[i] = 1'b0;
            div_packet_d[i] = '0;
          end else begin
            div_packet_d[i].instr_mask =
                core_backend_pkg::ctrl_apply_mask(issue_entry_i.ctrl_data, div_packet_d[i].instr_mask);
          end
        end
      end
      for (int i = 0; i < BRU_CNT; i++) begin
        if (bru_valid_d[i]) begin
          if (core_backend_pkg::ctrl_flush_packet(issue_entry_i.ctrl_data, bru_packet_d[i].instr_mask)) begin
            bru_valid_d[i] = 1'b0;
            bru_packet_d[i] = '0;
          end else begin
            bru_packet_d[i].instr_mask =
                core_backend_pkg::ctrl_apply_mask(issue_entry_i.ctrl_data, bru_packet_d[i].instr_mask);
          end
        end
      end
      for (int i = 0; i < LSU_CNT; i++) begin
        if (addr_gen_valid_d[i]) begin
          if (core_backend_pkg::ctrl_flush_packet(
              issue_entry_i.ctrl_data, addr_gen_packet_d[i].instr_mask)) begin
            addr_gen_valid_d[i] = 1'b0;
            addr_gen_packet_d[i] = '0;
          end else begin
            addr_gen_packet_d[i].instr_mask =
                core_backend_pkg::ctrl_apply_mask(
                  issue_entry_i.ctrl_data, addr_gen_packet_d[i].instr_mask
                );
          end
        end
      end
    end

    free_cnt_d = get_free_cnt(entries_d);
  end

  always_ff @(posedge clk) begin
    if (rst) begin
      entries_q <= '{default: '0};
      alu_packet_q <= '{default: '0};
      mul_packet_q <= '{default: '0};
      div_packet_q <= '{default: '0};
      bru_packet_q <= '{default: '0};
      addr_gen_packet_q <= '{default: '0};
      alu_valid_q <= '{default: 1'b0};
      mul_valid_q <= '{default: 1'b0};
      div_valid_q <= '{default: 1'b0};
      bru_valid_q <= '{default: 1'b0};
      addr_gen_valid_q <= '{default: 1'b0};
      free_cnt_q <= issue_queue_cnt_t'(ISSUE_QUEUE_SIZE);
    end else begin
      entries_q <= entries_d;
      alu_packet_q <= alu_packet_d;
      mul_packet_q <= mul_packet_d;
      div_packet_q <= div_packet_d;
      bru_packet_q <= bru_packet_d;
      addr_gen_packet_q <= addr_gen_packet_d;
      alu_valid_q <= alu_valid_d;
      mul_valid_q <= mul_valid_d;
      div_valid_q <= div_valid_d;
      bru_valid_q <= bru_valid_d;
      addr_gen_valid_q <= addr_gen_valid_d;
      free_cnt_q <= free_cnt_d;
    end
  end

  function automatic core_backend_pkg::pdata_src_t make_src_data(input issue_queue_entry_t entry);
    return '{
      data1: entry.rs1_data,
      data2: entry.packet.reg_path.src.use_rs2 ? entry.rs2_data : entry.packet.reg_path.src.imm,
      imm: entry.packet.reg_path.src.imm,
      pc: entry.packet.pc
    };
  endfunction

  function automatic core_backend_pkg::alu_exec_packet_t make_alu_packet(
    input issue_queue_entry_t entry
  );
    return '{
      src_data: make_src_data(entry),
      dst_reg: entry.packet.reg_path.dst,
      instr: entry.packet.instr.instr.alu_instr,
      rob_idx: entry.packet.rob_idx,
      instr_mask: entry.packet.instr_mask
    };
  endfunction

  function automatic core_backend_pkg::mul_exec_packet_t make_mul_packet(
    input issue_queue_entry_t entry
  );
    return '{
      src_data: make_src_data(entry),
      dst_reg: entry.packet.reg_path.dst,
      instr: entry.packet.instr.instr.mul_instr,
      rob_idx: entry.packet.rob_idx,
      instr_mask: entry.packet.instr_mask
    };
  endfunction

  function automatic core_backend_pkg::div_exec_packet_t make_div_packet(
    input issue_queue_entry_t entry
  );
    return '{
      src_data: make_src_data(entry),
      dst_reg: entry.packet.reg_path.dst,
      instr: entry.packet.instr.instr.div_instr,
      rob_idx: entry.packet.rob_idx,
      instr_mask: entry.packet.instr_mask
    };
  endfunction

  function automatic core_backend_pkg::bru_exec_packet_t make_bru_packet(
    input issue_queue_entry_t entry
  );
    return '{
      src_data: make_src_data(entry),
      dst_reg: entry.packet.reg_path.dst,
      instr: entry.packet.instr.instr.br_instr,
      rob_idx: entry.packet.rob_idx,
      instr_mask: entry.packet.instr_mask,
      spec_mask: entry.packet.spec_mask
    };
  endfunction

  function automatic core_backend_pkg::addr_gen_exec_packet_t make_addr_gen_packet(
    input issue_queue_entry_t entry
  );
    return '{
      src_data: make_src_data(entry),
      dst_reg: entry.packet.reg_path.dst,
      instr: entry.packet.instr.instr.ls_instr,
      rob_idx: entry.packet.rob_idx,
      lsq_idx: entry.packet.lsq_idx,
      instr_mask: entry.packet.instr_mask
    };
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
            get_bypass_wakeup(entries_q[i].packet.reg_path.src.rs1)) begin
          rs1_bypass_wakeup_cnt++;
        end
        if (!entries_q[i].rs2_ready &&
            entries_q[i].packet.reg_path.src.use_rs2 &&
            get_bypass_wakeup(entries_q[i].packet.reg_path.src.rs2)) begin
          rs2_bypass_wakeup_cnt++;
        end
      end
    end
    for (int i = 0; i < ISSUE_WIDTH; i++) begin
      if (core_common_pkg::issue_size_t'(i) < issue_entry_i.consume_cnt) begin
        if (get_bypass_wakeup(issue_entry_i.packet[i].packet.reg_path.src.rs1)) begin
          insert_rs1_bypass_ready_cnt++;
        end
        if (issue_entry_i.packet[i].packet.reg_path.src.use_rs2 &&
            get_bypass_wakeup(issue_entry_i.packet[i].packet.reg_path.src.rs2)) begin
          insert_rs2_bypass_ready_cnt++;
        end
      end
    end

    if (rst) begin
      perf_insert_cnt <= '0;
      perf_issue_cnt <= '0;
      perf_full_cycle_cnt <= '0;
      perf_no_issue_nonempty_cnt <= '0;
      perf_ctrl_cnt <= '0;
      perf_valid_entry_cycles <= '0;
      perf_ready_entry_cycles <= '0;
      perf_wait_rs1_cycles <= '0;
      perf_wait_rs2_cycles <= '0;
      perf_wait_fu_cycles <= '0;
      perf_rs1_bypass_wakeup_cnt <= '0;
      perf_rs2_bypass_wakeup_cnt <= '0;
      perf_insert_rs1_bypass_ready_cnt <= '0;
      perf_insert_rs2_bypass_ready_cnt <= '0;
    end else begin
      perf_insert_cnt <= perf_insert_cnt + longint'(issue_entry_i.consume_cnt);
      perf_issue_cnt <= perf_issue_cnt + longint'(select_cnt);
      perf_full_cycle_cnt <= perf_full_cycle_cnt + longint'(occupancy == ISSUE_QUEUE_SIZE);
      perf_no_issue_nonempty_cnt <= perf_no_issue_nonempty_cnt +
          longint'(occupancy != 0 && select_cnt == '0);
      perf_ctrl_cnt <= perf_ctrl_cnt + longint'(issue_entry_i.ctrl);
      perf_valid_entry_cycles <= perf_valid_entry_cycles + longint'(occupancy);
      perf_ready_entry_cycles <= perf_ready_entry_cycles + longint'(ready_entry_cnt);
      perf_wait_rs1_cycles <= perf_wait_rs1_cycles + longint'(wait_rs1_cnt);
      perf_wait_rs2_cycles <= perf_wait_rs2_cycles + longint'(wait_rs2_cnt);
      perf_wait_fu_cycles <= perf_wait_fu_cycles + longint'(wait_fu_cnt);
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
        for (int i = 0; i < ALU_CNT; i++) if (alu_available[i]) return 1'b1;
      end
      core_common_pkg::INSTR_MUL: begin
        for (int i = 0; i < MUL_CNT; i++) if (mul_available[i]) return 1'b1;
      end
      core_common_pkg::INSTR_DIV: begin
        for (int i = 0; i < DIV_CNT; i++) if (div_available[i]) return 1'b1;
      end
      core_common_pkg::INSTR_BR: begin
        for (int i = 0; i < BRU_CNT; i++) if (bru_available[i]) return 1'b1;
      end
      core_common_pkg::INSTR_LS: begin
        for (int i = 0; i < LSU_CNT; i++) if (addr_gen_available[i]) return 1'b1;
      end
      default: begin
      end
    endcase
    return 1'b0;
  endfunction

  function automatic logic get_bypass_wakeup(input core_backend_pkg::preg_addr_t rs);
    return rs != '0 && bypass_status_i.valid[rs];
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
          "inserted=%0d rr_issued=%0d full_cycles=%0d no_issue_nonempty=%0d ctrl_cnt=%0d valid_entry_cycles=%0d ready_entry_cycles=%0d wait_rs1=%0d wait_rs2=%0d wait_fu=%0d rs1_wb_wakeup=%0d rs2_wb_wakeup=%0d rs1_bypass_wakeup=%0d rs2_bypass_wakeup=%0d insert_rs1_bypass_ready=%0d insert_rs2_bypass_ready=%0d occupancy=%0d curr_occupancy=%0d free_cnt=%0d input_cnt=%0d input_consume=%0d select_cnt=%0d alu0=%0b mul0=%0b div0=%0b bru0=%0b addr_gen0=%0b wb0=%0b bypass0=%0b ctrl=%0b\n",
`ifndef SYNTHESIS
          perf_insert_cnt,
          perf_issue_cnt,
          perf_full_cycle_cnt,
          perf_no_issue_nonempty_cnt,
          perf_ctrl_cnt,
          perf_valid_entry_cycles,
          perf_ready_entry_cycles,
          perf_wait_rs1_cycles,
          perf_wait_rs2_cycles,
          perf_wait_fu_cycles,
          0,
          0,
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
          issue_entry_i.valid_cnt,
          issue_entry_i.consume_cnt,
          select_cnt,
          alu_exec_o.valid[0],
          mul_exec_o.valid[0],
          div_exec_o.valid[0],
          bru_exec_o.valid[0],
          addr_gen_exec_o.valid[0],
          1'b0,
          bypass_status_i.valid[0],
          issue_entry_i.ctrl
        )
      );
      core_log_pkg::file_log(
        "issue_queue",
        $sformatf(
          "input_cnt=%0d input_consume=%0d free_cnt=%0d select_cnt=%0d input_pc0=%016h input_rob0=%0d select_pc0=%016h select_rob0=%0d ctrl=%0b alu_valid0=%0b mul_valid0=%0b div_valid0=%0b bru_valid0=%0b addr_gen_valid0=%0b\n",
          issue_entry_i.valid_cnt,
          issue_entry_i.consume_cnt,
          free_cnt_q,
          select_cnt,
          issue_entry_i.packet[0].packet.pc,
          issue_entry_i.packet[0].packet.rob_idx,
          select_packet[0].valid ? entries_q[select_packet[0].idx].packet.pc : '0,
          select_packet[0].valid ? entries_q[select_packet[0].idx].packet.rob_idx : '0,
          issue_entry_i.ctrl,
          alu_exec_o.valid[0],
          mul_exec_o.valid[0],
          div_exec_o.valid[0],
          bru_exec_o.valid[0],
          addr_gen_exec_o.valid[0]
        )
      );
    end
  end

endmodule

`endif
