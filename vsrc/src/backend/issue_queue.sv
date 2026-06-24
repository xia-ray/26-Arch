`ifndef BACKEND_ISSUE_QUEUE_SV
`define BACKEND_ISSUE_QUEUE_SV

`ifdef VERILATOR
`include "include/core/core_conf_pkg.sv"
`include "include/core/core_common_pkg.sv"
`include "include/core/core_backend_pkg.sv"
`include "include/core/core_log_pkg.sv"

`include "src/backend/interface.sv"
`endif

module issue_queue
  import core_conf_pkg::ISSUE_QUEUE_SIZE;
  import core_conf_pkg::ALU_CNT;
  import core_conf_pkg::MUL_CNT;
  import core_conf_pkg::DIV_CNT;
  import core_conf_pkg::BRU_CNT;
  import core_conf_pkg::LSU_CNT;
  import core_backend_pkg::issue_queue_entry_t;
  import core_backend_pkg::issue_packet_t;
(
    input logic clk, rst,
    // pipeline register
    dispatch_iq_reg.dst dispatch_i,
    iq_rr_reg.src rr_packet_o,
    iq_lsu_reg.src lsu_packet_o,
    // for insert
    input core_backend_pkg::preg_status_t preg_status_i,
    // for wakeup
    prf_write.receive preg_wreq_i,
    // for addr_gen
    output core_backend_pkg::issue_queue_entry_t entries_o[ISSUE_QUEUE_SIZE],
    // for select
    input core_backend_pkg::lsq_issue_status_t lsq_status_i[core_conf_pkg::LSQ_SIZE],
    input core_backend_pkg::rob_ptr_t rob_head_idx_i,
    input logic alu_available_i[ALU_CNT - 1 : 0],
    input logic mul_available_i[MUL_CNT - 1 : 0],
    input logic div_available_i[DIV_CNT - 1 : 0],
    input logic bru_available_i[BRU_CNT - 1 : 0],
    input logic lsu_available_i[LSU_CNT - 1 : 0]
);

  issue_queue_entry_t entries_d[ISSUE_QUEUE_SIZE];
  issue_queue_entry_t entries_q[ISSUE_QUEUE_SIZE];

`ifndef SYNTHESIS
  longint unsigned perf_insert_cnt;
  longint unsigned perf_rr_issue_cnt;
  longint unsigned perf_lsu_issue_cnt;
  longint unsigned perf_full_cycle_cnt;
  longint unsigned perf_no_issue_nonempty_cnt;
  longint unsigned perf_ctrl_cnt;
  longint unsigned perf_valid_entry_cycles;
  longint unsigned perf_ready_entry_cycles;
  longint unsigned perf_wait_rs1_cycles;
  longint unsigned perf_wait_rs2_cycles;
  longint unsigned perf_wait_lsq_addr_cycles;
  longint unsigned perf_wait_lsq_hazard_cycles;
  longint unsigned perf_wait_fu_cycles;
`endif

  assign entries_o = entries_q;

  always_comb begin
    core_common_pkg::issue_size_t insert_cnt;
    int rr_idx;
    int lsu_idx;
    logic rr_valid;
    logic lsu_valid;
    core_backend_pkg::rob_size_t rr_order;
    core_backend_pkg::rob_size_t lsu_order;
    core_backend_pkg::fu_lane_t rr_lane;
    logic wb_valid[core_conf_pkg::ISSUE_WIDTH];
    core_backend_pkg::preg_addr_t wb_rd[core_conf_pkg::ISSUE_WIDTH];

    // default
    entries_d = entries_q;
    insert_cnt = '0;
    rr_idx = 0;
    lsu_idx = 0;
    rr_valid = 1'b0;
    lsu_valid = 1'b0;
    rr_order = '1;
    lsu_order = '1;
    rr_lane = '0;
    wb_valid = '{default: 1'b0};
    wb_rd = '{default: '0};

    dispatch_i.ctrl = 1'b0;
    dispatch_i.ctrl_data = '0;
    rr_packet_o.valid_cnt = '0;
    rr_packet_o.issue_packet = '{default: '0};
    for (int i = 0; i < LSU_CNT; i++) begin
      lsu_packet_o.valid[i] = 1'b0;
      lsu_packet_o.exec_packet[i] = '0;
    end

    // normal dataflow
    for (int i = 0; i < core_conf_pkg::ISSUE_WIDTH; i++) begin
      wb_valid[i] = preg_wreq_i.valid[i];
      wb_rd[i] = preg_wreq_i.rd[i];
    end

    insert_cnt = get_insert_cnt(entries_q, dispatch_i.valid_cnt);
    dispatch_i.consume_cnt = insert_cnt;

    for (int i = 0; i < ISSUE_QUEUE_SIZE; i++) begin
      if (entries_d[i].valid) begin
        entries_d[i].packet.rs1_ready |= get_wakeup(
          entries_d[i].packet.reg_path.src.rs1, wb_valid, wb_rd
        );
        entries_d[i].packet.rs2_ready |= entries_d[i].packet.reg_path.src.use_rs2 &&
            get_wakeup(entries_d[i].packet.reg_path.src.rs2, wb_valid, wb_rd);
        if (entries_d[i].packet.instr.instr_type == core_common_pkg::INSTR_LS) begin
          entries_d[i].packet.ls_possible_hazard =
              !lsq_status_i[entries_d[i].packet.lsq_idx].addr_ready ||
              lsq_status_i[entries_d[i].packet.lsq_idx].possible_hazard;
        end
      end
    end

    for (int i = 0; i < ISSUE_QUEUE_SIZE; i++) begin
      core_backend_pkg::rob_size_t order;
      issue_queue_entry_t entry;
      logic fu_ready;
      logic lsu_ready;
      core_backend_pkg::fu_lane_t lane;

      entry = entries_q[i];
      order = core_backend_pkg::rob_size_t'(
        entry.packet.rob_idx - rob_head_idx_i[core_conf_pkg::ROB_LOG_SIZE - 1 : 0]
      );
      fu_ready = 1'b0;
      lsu_ready = 1'b0;
      lane = '0;
      for (int lsu = 0; lsu < LSU_CNT; lsu++) begin
        lsu_ready |= lsu_available_i[lsu];
      end
      unique case (entry.packet.instr.instr_type)
        core_common_pkg::INSTR_ALU: begin
          for (int alu = 0; alu < ALU_CNT; alu++) begin
            if (!fu_ready && alu_available_i[alu]) begin
              fu_ready = 1'b1;
              lane = core_backend_pkg::fu_lane_t'(alu);
            end
          end
        end
        core_common_pkg::INSTR_MUL: begin
          for (int mul = 0; mul < MUL_CNT; mul++) begin
            if (!fu_ready && mul_available_i[mul]) begin
              fu_ready = 1'b1;
              lane = core_backend_pkg::fu_lane_t'(mul);
            end
          end
        end
        core_common_pkg::INSTR_DIV: begin
          for (int div = 0; div < DIV_CNT; div++) begin
            if (!fu_ready && div_available_i[div]) begin
              fu_ready = 1'b1;
              lane = core_backend_pkg::fu_lane_t'(div);
            end
          end
        end
        core_common_pkg::INSTR_BR: begin
          for (int bru = 0; bru < BRU_CNT; bru++) begin
            if (!fu_ready && bru_available_i[bru]) begin
              fu_ready = 1'b1;
              lane = core_backend_pkg::fu_lane_t'(bru);
            end
          end
        end
        default: begin
        end
      endcase
      if (entry.packet.instr.instr_type == core_common_pkg::INSTR_LS) begin
        if (is_lsu_issuable(entry, lsq_status_i[entry.packet.lsq_idx])) begin
          if (lsu_ready && (!lsu_valid || order < lsu_order)) begin
            lsu_valid = 1'b1;
            lsu_order = order;
            lsu_idx = i;
          end
        end
      end else if (is_issuable(entry) && fu_ready && (!rr_valid || order < rr_order)) begin
          rr_valid = 1'b1;
          rr_order = order;
          rr_idx = i;
          rr_lane = lane;
      end
    end

    if (rr_valid) begin
      rr_packet_o.valid_cnt = core_common_pkg::issue_size_t'(1);
      rr_packet_o.issue_packet[0] = '{
        packet: entries_q[rr_idx].packet,
        lane: rr_lane
      };
      entries_d[rr_idx].valid = 1'b0;
    end

    if (lsu_valid) begin
      lsu_packet_o.valid[0] = 1'b1;
      lsu_packet_o.exec_packet[0] = make_lsu_packet(
        entries_q[lsu_idx].packet,
        lsq_status_i[entries_q[lsu_idx].packet.lsq_idx].addr,
        lsq_status_i[entries_q[lsu_idx].packet.lsq_idx].store_data
      );
      entries_d[lsu_idx].valid = 1'b0;
    end

    for (int pkt = 0; pkt < core_conf_pkg::ISSUE_WIDTH; pkt++) begin
      if (core_common_pkg::issue_size_t'(pkt) < insert_cnt) begin
        for (int slot = 0; slot < ISSUE_QUEUE_SIZE; slot++) begin
          if (!entries_d[slot].valid) begin
            entries_d[slot] = '{
              valid: 1'b1,
              packet: set_ready(dispatch_i.issue_packet[pkt], preg_status_i, wb_valid, wb_rd)
            };
            break;
          end
        end
      end
    end

    // control overwrite
    if(!(!rr_packet_o.ctrl || !lsu_packet_o.ctrl[0] ||
        rr_packet_o.ctrl_data === lsu_packet_o.ctrl_data[0])) begin
      $warning("Unsynced control signal in issue queue.");
    end

    dispatch_i.ctrl = rr_packet_o.ctrl || lsu_packet_o.ctrl[0];
    dispatch_i.ctrl_data = rr_packet_o.ctrl ? rr_packet_o.ctrl_data : lsu_packet_o.ctrl_data[0];
    if (dispatch_i.ctrl) begin
      for (int i = 0; i < ISSUE_QUEUE_SIZE; i++) begin
        if (entries_d[i].valid) begin
          if (core_backend_pkg::ctrl_flush_packet(dispatch_i.ctrl_data, entries_d[i].packet.instr_mask)) begin
            entries_d[i].valid = 1'b0;
          end else begin
            entries_d[i].packet.instr_mask =
                core_backend_pkg::ctrl_apply_mask(dispatch_i.ctrl_data, entries_d[i].packet.instr_mask);
          end
        end
      end
      if (rr_packet_o.valid_cnt != '0) begin
        if (core_backend_pkg::ctrl_flush_packet(
            dispatch_i.ctrl_data, rr_packet_o.issue_packet[0].packet.instr_mask)) begin
          rr_packet_o.valid_cnt = '0;
          rr_packet_o.issue_packet = '{default: '0};
        end else begin
          rr_packet_o.issue_packet[0].packet.instr_mask =
              core_backend_pkg::ctrl_apply_mask(
                dispatch_i.ctrl_data, rr_packet_o.issue_packet[0].packet.instr_mask
              );
        end
      end
      for (int i = 0; i < LSU_CNT; i++) begin
        if (lsu_packet_o.valid[i]) begin
          if (core_backend_pkg::ctrl_flush_packet(
              dispatch_i.ctrl_data, lsu_packet_o.exec_packet[i].instr_mask)) begin
            lsu_packet_o.valid[i] = 1'b0;
            lsu_packet_o.exec_packet[i] = '0;
          end else begin
            lsu_packet_o.exec_packet[i].instr_mask =
                core_backend_pkg::ctrl_apply_mask(
                  dispatch_i.ctrl_data, lsu_packet_o.exec_packet[i].instr_mask
                );
          end
        end
      end
    end
  end

  always_ff @(posedge clk) begin
    if (rst) begin
      entries_q <= '{default: '0};
    end else begin
      entries_q <= entries_d;
    end
  end

`ifndef SYNTHESIS
  always_ff @(posedge clk) begin
    int unsigned occupancy;
    int unsigned lsu_valid_cnt;
    int unsigned ready_entry_cnt;
    int unsigned wait_rs1_cnt;
    int unsigned wait_rs2_cnt;
    int unsigned wait_lsq_addr_cnt;
    int unsigned wait_lsq_hazard_cnt;
    int unsigned wait_fu_cnt;
    logic alu_ready;
    logic mul_ready;
    logic div_ready;
    logic bru_ready;
    logic lsu_ready;

    occupancy = 0;
    lsu_valid_cnt = 0;
    ready_entry_cnt = 0;
    wait_rs1_cnt = 0;
    wait_rs2_cnt = 0;
    wait_lsq_addr_cnt = 0;
    wait_lsq_hazard_cnt = 0;
    wait_fu_cnt = 0;
    alu_ready = 1'b0;
    mul_ready = 1'b0;
    div_ready = 1'b0;
    bru_ready = 1'b0;
    lsu_ready = 1'b0;
    for (int i = 0; i < ALU_CNT; i++) alu_ready |= alu_available_i[i];
    for (int i = 0; i < MUL_CNT; i++) mul_ready |= mul_available_i[i];
    for (int i = 0; i < DIV_CNT; i++) div_ready |= div_available_i[i];
    for (int i = 0; i < BRU_CNT; i++) bru_ready |= bru_available_i[i];
    for (int i = 0; i < LSU_CNT; i++) lsu_ready |= lsu_available_i[i];
    for (int i = 0; i < ISSUE_QUEUE_SIZE; i++) occupancy += int'(entries_q[i].valid);
    for (int i = 0; i < LSU_CNT; i++) lsu_valid_cnt += int'(lsu_packet_o.valid[i]);
    for (int i = 0; i < ISSUE_QUEUE_SIZE; i++) begin
      if (entries_q[i].valid) begin
        if (!entries_q[i].packet.rs1_ready) begin
          wait_rs1_cnt++;
        end else if (!entries_q[i].packet.rs2_ready) begin
          wait_rs2_cnt++;
        end else if (entries_q[i].packet.instr.instr_type == core_common_pkg::INSTR_LS &&
            !lsq_status_i[entries_q[i].packet.lsq_idx].addr_ready) begin
          wait_lsq_addr_cnt++;
        end else if (entries_q[i].packet.instr.instr_type == core_common_pkg::INSTR_LS &&
            lsq_status_i[entries_q[i].packet.lsq_idx].possible_hazard) begin
          wait_lsq_hazard_cnt++;
        end else begin
          unique case (entries_q[i].packet.instr.instr_type)
            core_common_pkg::INSTR_ALU: begin
              if (alu_ready) ready_entry_cnt++; else wait_fu_cnt++;
            end
            core_common_pkg::INSTR_MUL: begin
              if (mul_ready) ready_entry_cnt++; else wait_fu_cnt++;
            end
            core_common_pkg::INSTR_DIV: begin
              if (div_ready) ready_entry_cnt++; else wait_fu_cnt++;
            end
            core_common_pkg::INSTR_BR: begin
              if (bru_ready) ready_entry_cnt++; else wait_fu_cnt++;
            end
            core_common_pkg::INSTR_LS: begin
              if (lsu_ready) ready_entry_cnt++; else wait_fu_cnt++;
            end
            default: begin
            end
          endcase
        end
      end
    end

    if (rst) begin
      perf_insert_cnt <= '0;
      perf_rr_issue_cnt <= '0;
      perf_lsu_issue_cnt <= '0;
      perf_full_cycle_cnt <= '0;
      perf_no_issue_nonempty_cnt <= '0;
      perf_ctrl_cnt <= '0;
      perf_valid_entry_cycles <= '0;
      perf_ready_entry_cycles <= '0;
      perf_wait_rs1_cycles <= '0;
      perf_wait_rs2_cycles <= '0;
      perf_wait_lsq_addr_cycles <= '0;
      perf_wait_lsq_hazard_cycles <= '0;
      perf_wait_fu_cycles <= '0;
    end else begin
      perf_insert_cnt <= perf_insert_cnt + longint'(dispatch_i.consume_cnt);
      perf_rr_issue_cnt <= perf_rr_issue_cnt + longint'(rr_packet_o.valid_cnt);
      perf_lsu_issue_cnt <= perf_lsu_issue_cnt + longint'(lsu_valid_cnt);
      perf_full_cycle_cnt <= perf_full_cycle_cnt + longint'(occupancy == ISSUE_QUEUE_SIZE);
      perf_no_issue_nonempty_cnt <= perf_no_issue_nonempty_cnt +
          longint'(occupancy != 0 && rr_packet_o.valid_cnt == '0 && lsu_valid_cnt == 0);
      perf_ctrl_cnt <= perf_ctrl_cnt + longint'(dispatch_i.ctrl);
      perf_valid_entry_cycles <= perf_valid_entry_cycles + longint'(occupancy);
      perf_ready_entry_cycles <= perf_ready_entry_cycles + longint'(ready_entry_cnt);
      perf_wait_rs1_cycles <= perf_wait_rs1_cycles + longint'(wait_rs1_cnt);
      perf_wait_rs2_cycles <= perf_wait_rs2_cycles + longint'(wait_rs2_cnt);
      perf_wait_lsq_addr_cycles <= perf_wait_lsq_addr_cycles + longint'(wait_lsq_addr_cnt);
      perf_wait_lsq_hazard_cycles <= perf_wait_lsq_hazard_cycles + longint'(wait_lsq_hazard_cnt);
      perf_wait_fu_cycles <= perf_wait_fu_cycles + longint'(wait_fu_cnt);
    end
  end
`endif

  function automatic issue_packet_t set_ready(
    input issue_packet_t packet,
    input core_backend_pkg::preg_status_t status,
    input logic wb_valid[core_conf_pkg::ISSUE_WIDTH],
    input core_backend_pkg::preg_addr_t wb_rd[core_conf_pkg::ISSUE_WIDTH]
  );
    issue_packet_t out;

    out = packet;
    out.rs1_ready = status[packet.reg_path.src.rs1] ||
        get_wakeup(packet.reg_path.src.rs1, wb_valid, wb_rd);
    out.rs2_ready = !packet.reg_path.src.use_rs2 ||
        status[packet.reg_path.src.rs2] ||
        get_wakeup(packet.reg_path.src.rs2, wb_valid, wb_rd);
    return out;
  endfunction

  function automatic logic get_wakeup(
    input core_backend_pkg::preg_addr_t rs,
    input logic wb_valid[core_conf_pkg::ISSUE_WIDTH],
    input core_backend_pkg::preg_addr_t wb_rd[core_conf_pkg::ISSUE_WIDTH]
  );
    for (int i = 0; i < core_conf_pkg::ISSUE_WIDTH; i++) begin
      if (wb_valid[i] && wb_rd[i] != '0 && wb_rd[i] == rs) begin
        return 1'b1;
      end
    end
    return 1'b0;
  endfunction

  function automatic logic is_issuable(input issue_queue_entry_t entry);
    return entry.valid &&
        entry.packet.rs1_ready &&
        entry.packet.rs2_ready &&
        !entry.packet.ls_possible_hazard;
  endfunction

  function automatic logic is_lsu_issuable(
    input issue_queue_entry_t entry,
    input core_backend_pkg::lsq_issue_status_t status
  );
    return is_issuable(entry) &&
        status.addr_ready &&
        !status.possible_hazard;
  endfunction

  function automatic core_common_pkg::issue_size_t get_insert_cnt(
    input issue_queue_entry_t entries[ISSUE_QUEUE_SIZE],
    input core_common_pkg::issue_size_t requested_cnt
  );
    core_common_pkg::issue_size_t insert_cnt;

    insert_cnt = '0;
    for (int i = 0; i < ISSUE_QUEUE_SIZE; i++) begin
      if (!entries[i].valid && insert_cnt < requested_cnt) begin
        insert_cnt++;
      end
    end
    return insert_cnt;
  endfunction

  function automatic core_backend_pkg::lsu_exec_packet_t make_lsu_packet(
    input issue_packet_t packet,
    input common::addr_t addr,
    input common::word_t store_data
  );
    return '{
      addr: addr,
      store_data: store_data,
      dst_reg: packet.reg_path.dst,
      instr: packet.instr.instr.ls_instr,
      rob_idx: packet.rob_idx,
      lsq_idx: packet.lsq_idx,
      instr_mask: packet.instr_mask
    };
  endfunction

  always_ff @(posedge clk) begin
    int unsigned occupancy;
    int unsigned lsu_valid_cnt;

    occupancy = 0;
    lsu_valid_cnt = 0;
    for (int i = 0; i < ISSUE_QUEUE_SIZE; i++) occupancy += int'(entries_q[i].valid);
    for (int i = 0; i < LSU_CNT; i++) lsu_valid_cnt += int'(lsu_packet_o.valid[i]);

    if (!rst) begin
      core_log_pkg::file_log(
        "issue_queue",
        $sformatf(
          "dispatch_cnt=%0d dispatch_consume=%0d rr_valid=%0d rr_consume=%0d lsu_valid0=%0b lsu_consume0=%0b wb_valid0=%0b wb_rd0=%0d ctrl=%0b\n",
          dispatch_i.valid_cnt,
          dispatch_i.consume_cnt,
          rr_packet_o.valid_cnt,
          rr_packet_o.consume_cnt,
          lsu_packet_o.valid[0],
          lsu_packet_o.consume[0],
          preg_wreq_i.valid[0],
          preg_wreq_i.rd[0],
          dispatch_i.ctrl
        )
      );
      core_log_pkg::perf_log(
        $sformatf("%m"),
        $sformatf(
          "inserted=%0d rr_issued=%0d lsu_issued=%0d full_cycles=%0d no_issue_nonempty=%0d ctrl_cnt=%0d valid_entry_cycles=%0d ready_entry_cycles=%0d wait_rs1=%0d wait_rs2=%0d wait_lsq_addr=%0d wait_lsq_hazard=%0d wait_fu=%0d occupancy=%0d curr_occupancy=%0d dispatch_cnt=%0d dispatch_consume=%0d rr_cnt=%0d rr_consume=%0d lsu_cnt=%0d wb0=%0b ctrl=%0b\n",
`ifndef SYNTHESIS
          perf_insert_cnt,
          perf_rr_issue_cnt,
          perf_lsu_issue_cnt,
          perf_full_cycle_cnt,
          perf_no_issue_nonempty_cnt,
          perf_ctrl_cnt,
          perf_valid_entry_cycles,
          perf_ready_entry_cycles,
          perf_wait_rs1_cycles,
          perf_wait_rs2_cycles,
          perf_wait_lsq_addr_cycles,
          perf_wait_lsq_hazard_cycles,
          perf_wait_fu_cycles,
          perf_valid_entry_cycles,
`else
          0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0,
`endif
          occupancy,
          dispatch_i.valid_cnt,
          dispatch_i.consume_cnt,
          rr_packet_o.valid_cnt,
          rr_packet_o.consume_cnt,
          lsu_valid_cnt,
          preg_wreq_i.valid[0],
          dispatch_i.ctrl
        )
      );
    end
  end

endmodule

`endif
