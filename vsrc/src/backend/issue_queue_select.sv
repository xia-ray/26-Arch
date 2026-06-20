`ifndef BACKEND_ISSUE_QUEUE_SELECT_SV
`define BACKEND_ISSUE_QUEUE_SELECT_SV

`include "include/common.sv"
`include "include/core/core_conf_pkg.sv"
`include "include/core/core_common_pkg.sv"
`include "include/core/core_backend_pkg.sv"

`include "src/backend/interface.sv"

module issue_queue_select
  import core_conf_pkg::ISSUE_QUEUE_SIZE;
  import core_conf_pkg::ALU_CNT;
  import core_conf_pkg::MUL_CNT;
  import core_conf_pkg::DIV_CNT;
  import core_conf_pkg::BRU_CNT;
  import core_conf_pkg::LSU_CNT;
(
    iq_rr_reg.src rr_packet_o,
    iq_lsu_reg.src lsu_packet_o,
    input core_backend_pkg::issue_queue_entry_t entries_i[ISSUE_QUEUE_SIZE],
    output logic[ISSUE_QUEUE_SIZE - 1 : 0] select_o,
    input core_backend_pkg::lsq_issue_status_t lsq_status_i[core_conf_pkg::LSQ_SIZE],
    input core_backend_pkg::rob_ptr_t rob_head_idx_i,
    input logic alu_available_i[ALU_CNT - 1 : 0],
    input logic mul_available_i[MUL_CNT - 1 : 0],
    input logic div_available_i[DIV_CNT - 1 : 0],
    input logic bru_available_i[BRU_CNT - 1 : 0],
    input logic lsu_available_i[LSU_CNT - 1 : 0]
);

  always_comb begin
    int rr_idx;
    int lsu_idx;
    logic rr_valid;
    logic lsu_valid;
    core_backend_pkg::rob_size_t rr_order;
    core_backend_pkg::rob_size_t lsu_order;

    // default
    rr_idx = 0;
    lsu_idx = 0;
    rr_valid = 1'b0;
    lsu_valid = 1'b0;
    rr_order = '1;
    lsu_order = '1;
    select_o = '0;
    rr_packet_o.valid_cnt = '0;
    rr_packet_o.issue_packet = '{default: '0};
    lsu_packet_o.valid = 1'b0;
    lsu_packet_o.exec_packet = '0;

    // normal dataflow
    for (int i = 0; i < ISSUE_QUEUE_SIZE; i++) begin
      core_backend_pkg::rob_size_t order;

      order = core_backend_pkg::rob_size_t'(
        entries_i[i].packet.rob_idx - rob_head_idx_i[core_conf_pkg::ROB_LOG_SIZE - 1 : 0]
      );
      if (is_ready(entries_i[i], lsq_status_i[entries_i[i].packet.lsq_idx]) &&
          has_fu(
            entries_i[i].packet.instr.instr_type,
            alu_available_i,
            mul_available_i,
            div_available_i,
            bru_available_i,
            lsu_available_i
          )) begin
        if (entries_i[i].packet.instr.instr_type == core_common_pkg::INSTR_LS) begin
          if (!lsu_valid || order < lsu_order) begin
            lsu_valid = 1'b1;
            lsu_order = order;
            lsu_idx = i;
          end
        end else if (!rr_valid || order < rr_order) begin
          rr_valid = 1'b1;
          rr_order = order;
          rr_idx = i;
        end
      end
    end

    if (rr_valid) begin
      rr_packet_o.valid_cnt = core_common_pkg::issue_size_t'(1);
      rr_packet_o.issue_packet[0] = '{
        packet: entries_i[rr_idx].packet,
        lane: get_lane(
          entries_i[rr_idx].packet.instr.instr_type,
          alu_available_i,
          mul_available_i,
          div_available_i,
          bru_available_i
        )
      };
      select_o[rr_idx] = rr_packet_o.consume_cnt != '0;
    end

    if (lsu_valid) begin
      lsu_packet_o.valid = 1'b1;
      lsu_packet_o.exec_packet = make_lsu_packet(entries_i[lsu_idx].packet);
      select_o[lsu_idx] = lsu_packet_o.consume;
    end

    // control overwrite
  end

  function automatic logic is_ready(
    input core_backend_pkg::issue_queue_entry_t entry,
    input core_backend_pkg::lsq_issue_status_t lsq_status
  );
    return entry.valid &&
        entry.packet.rs1_ready &&
        entry.packet.rs2_ready &&
        (entry.packet.instr.instr_type != core_common_pkg::INSTR_LS ||
         (lsq_status.addr_ready && !lsq_status.possible_hazard));
  endfunction

  function automatic logic has_fu(
    input core_common_pkg::instr_type_e instr_type,
    input logic alu_available[ALU_CNT],
    input logic mul_available[MUL_CNT],
    input logic div_available[DIV_CNT],
    input logic bru_available[BRU_CNT],
    input logic lsu_available[LSU_CNT]
  );
    unique case (instr_type)
      core_common_pkg::INSTR_ALU: return |alu_available;
      core_common_pkg::INSTR_MUL: return |mul_available;
      core_common_pkg::INSTR_DIV: return |div_available;
      core_common_pkg::INSTR_BR:  return |bru_available;
      core_common_pkg::INSTR_LS:  return |lsu_available;
      default: return 1'b0;
    endcase
  endfunction

  function automatic core_backend_pkg::fu_lane_t get_lane(
    input core_common_pkg::instr_type_e instr_type,
    input logic alu_available[ALU_CNT],
    input logic mul_available[MUL_CNT],
    input logic div_available[DIV_CNT],
    input logic bru_available[BRU_CNT]
  );
    unique case (instr_type)
      core_common_pkg::INSTR_ALU: begin
        for (int i = 0; i < ALU_CNT; i++) if (alu_available[i]) return core_backend_pkg::fu_lane_t'(i);
      end
      core_common_pkg::INSTR_MUL: begin
        for (int i = 0; i < MUL_CNT; i++) if (mul_available[i]) return core_backend_pkg::fu_lane_t'(i);
      end
      core_common_pkg::INSTR_DIV: begin
        for (int i = 0; i < DIV_CNT; i++) if (div_available[i]) return core_backend_pkg::fu_lane_t'(i);
      end
      core_common_pkg::INSTR_BR: begin
        for (int i = 0; i < BRU_CNT; i++) if (bru_available[i]) return core_backend_pkg::fu_lane_t'(i);
      end
      default: begin
      end
    endcase
    return '0;
  endfunction

  function automatic core_backend_pkg::pdata_src_t make_lsu_src_data(
    input core_backend_pkg::issue_packet_t packet
  );
    return '{
      data1: '0,
      data2: packet.reg_path.src.use_rs2 ? '0 : packet.reg_path.src.imm,
      imm: packet.reg_path.src.imm,
      pc: packet.pc
    };
  endfunction

  function automatic core_backend_pkg::lsu_exec_packet_t make_lsu_packet(
    input core_backend_pkg::issue_packet_t packet
  );
    return '{
      src_data: make_lsu_src_data(packet),
      dst_reg: packet.reg_path.dst,
      instr: packet.instr.instr.ls_instr,
      rob_idx: packet.rob_idx,
      lsq_idx: packet.lsq_idx,
      instr_mask: packet.instr_mask
    };
  endfunction

endmodule

`endif
