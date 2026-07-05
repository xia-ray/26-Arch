`ifndef BACKEND_FN_UNIT_BRU_SV
`define BACKEND_FN_UNIT_BRU_SV

`ifdef VERILATOR
`include "include/common.sv"
`include "include/core/core_common_pkg.sv"
`include "include/core/core_backend_pkg.sv"
`include "include/core/core_log_pkg.sv"

`include "src/backend/interface.sv"
`endif

module bru
  import core_backend_pkg::bru_exec_packet_t;
  import core_backend_pkg::completion_packet_t;
  import core_backend_pkg::br_packet_t;
  import core_backend_pkg::bypass_emit_t;
  #(
    parameter int unsigned BruIdx = 0
  )
(
    input logic clk, rst,
    iq_bru_reg.dst exec_packet_i,
    fu_completion_reg.src completion_packet_o,
    br_exec.req br_packet_o,
    output logic bypass_valid_o,
    output bypass_emit_t bypass_o
);

  completion_packet_t completion_packet_d, completion_packet_q;
  br_packet_t br_packet_d, br_packet_q;
  logic completion_valid_d, completion_valid_q;
  logic br_valid_d, br_valid_q;

`ifndef SYNTHESIS
  longint unsigned perf_busy_cycles;
`endif

  assign exec_packet_i.ctrl[BruIdx] = completion_packet_o.ctrl[BruIdx];
  assign exec_packet_i.ctrl_data[BruIdx] = completion_packet_o.ctrl_data[BruIdx];
  assign completion_packet_o.valid[BruIdx] = completion_valid_q;
  assign completion_packet_o.completion_packet[BruIdx] = completion_packet_q;
  assign br_packet_o.valid[BruIdx] = br_valid_q;
  assign br_packet_o.br_packet[BruIdx] = br_packet_q;

  always_comb begin
    logic completion_ready;
    logic ready;
    completion_packet_t next_completion_packet;
    br_packet_t next_br_packet;

    // default
    completion_packet_d = completion_packet_q;
    completion_valid_d = completion_valid_q;
    br_packet_d = br_packet_q;
    br_valid_d = br_valid_q;
    bypass_valid_o = 1'b0;
    bypass_o = '0;

    completion_ready = !completion_valid_q || completion_packet_o.consume[BruIdx];
    ready = completion_ready && !br_valid_q;
    next_completion_packet = get_completion_packet(exec_packet_i.exec_packet[BruIdx]);
    next_br_packet = get_br_packet(exec_packet_i.exec_packet[BruIdx]);

    exec_packet_i.consume[BruIdx] = exec_packet_i.valid[BruIdx] && ready;

    // normal dataflow
    if (completion_packet_o.consume[BruIdx]) begin
      completion_valid_d = 1'b0;
    end
    if (br_valid_q && br_packet_o.done[BruIdx]) begin
      br_valid_d = 1'b0;
      completion_valid_d = 1'b1;
      bypass_valid_o = completion_packet_d.dst_reg.wen && completion_packet_d.dst_reg.rd != '0;
      bypass_o = get_bypass_packet(completion_packet_d);
    end

    if (exec_packet_i.valid[BruIdx] && exec_packet_i.consume[BruIdx]) begin
      completion_packet_d = next_completion_packet;
      completion_valid_d = 1'b0;
      br_packet_d = next_br_packet;
      br_valid_d = 1'b1;
    end

    // control overwrite
    if (completion_packet_o.ctrl[BruIdx] && completion_valid_d) begin
      if (is_flushed(completion_packet_o.ctrl[BruIdx], completion_packet_o.ctrl_data[BruIdx],
                     completion_packet_d.instr_mask)) begin
        completion_valid_d = 1'b0;
      end else begin
        completion_packet_d =
            packet_after_ctrl(completion_packet_d, completion_packet_o.ctrl_data[BruIdx]);
      end
    end
    if (completion_packet_o.ctrl[BruIdx] && bypass_valid_o) begin
      if (is_flushed(completion_packet_o.ctrl[BruIdx], completion_packet_o.ctrl_data[BruIdx],
                     bypass_o.spec_mask)) begin
        bypass_valid_o = 1'b0;
        bypass_o = '0;
      end else begin
        bypass_o.spec_mask =
            core_backend_pkg::ctrl_apply_mask(completion_packet_o.ctrl_data[BruIdx], bypass_o.spec_mask);
      end
    end

    if (completion_packet_o.ctrl[BruIdx] && br_valid_d) begin
      if (is_flushed(completion_packet_o.ctrl[BruIdx], completion_packet_o.ctrl_data[BruIdx],
                     br_packet_d.instr_mask)) begin
        br_valid_d = 1'b0;
        completion_valid_d = 1'b0;
        completion_packet_d = '0;
      end else begin
        br_packet_d.instr_mask =
            core_backend_pkg::ctrl_apply_mask(
              completion_packet_o.ctrl_data[BruIdx], br_packet_d.instr_mask
            );
        completion_packet_d =
            packet_after_ctrl(completion_packet_d, completion_packet_o.ctrl_data[BruIdx]);
      end
    end
  end

  always_ff @(posedge clk) begin
    if (rst) begin
      completion_packet_q <= '0;
      completion_valid_q <= 1'b0;
      br_packet_q <= '0;
      br_valid_q <= 1'b0;
    end else begin
      completion_packet_q <= completion_packet_d;
      completion_valid_q <= completion_valid_d;
      br_packet_q <= br_packet_d;
      br_valid_q <= br_valid_d;
    end
  end

`ifndef SYNTHESIS
  always_ff @(posedge clk) begin
    if (rst) begin
      perf_busy_cycles <= '0;
    end else begin
      perf_busy_cycles <= perf_busy_cycles + longint'(br_valid_q || completion_valid_q);
    end
  end
`endif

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

  function automatic completion_packet_t get_completion_packet(
    input bru_exec_packet_t packet
  );
    return '{
      dst_reg: packet.dst_reg,
      dst_data: packet.src_data.pc + 64'd4,
      rob_idx: packet.rob_idx,
      instr_mask: packet.instr_mask
    };
  endfunction

  function automatic bypass_emit_t get_bypass_packet(input completion_packet_t packet);
    return '{data: packet.dst_data, rd: packet.dst_reg.rd, spec_mask: packet.instr_mask};
  endfunction

  function automatic br_packet_t get_br_packet(input bru_exec_packet_t packet);
    common::addr_t target;
    logic take_branch;

    target = get_actual_target(packet);
    take_branch = get_take_branch(packet);
    return '{
      pred_correct: get_pred_correct(packet.instr.pred_info, take_branch, target),
      take_branch: take_branch,
      is_call: packet.instr.is_call,
      is_ret: packet.instr.is_ret,
      origin: packet.src_data.pc,
      target: target,
      spec_mask: packet.spec_mask,
      instr_mask: packet.instr_mask
    };
  endfunction

  function automatic logic get_pred_correct(
    input core_common_pkg::pred_info_t pred_info,
    input logic take_branch,
    input common::addr_t target
  );
    return pred_info.predicted_taken == take_branch &&
        (!take_branch || pred_info.predicted_target == target);
  endfunction

  function automatic logic get_take_branch(input bru_exec_packet_t packet);
    if (packet.instr.jmp) begin
      return 1'b1;
    end
    unique case (packet.instr.br_type)
      core_common_pkg::BR_BEQ:  return packet.src_data.data1 == packet.src_data.data2;
      core_common_pkg::BR_BNE:  return packet.src_data.data1 != packet.src_data.data2;
      core_common_pkg::BR_BLT:  return $signed(packet.src_data.data1) < $signed(packet.src_data.data2);
      core_common_pkg::BR_BGE:  return $signed(packet.src_data.data1) >= $signed(packet.src_data.data2);
      core_common_pkg::BR_BLTU: return packet.src_data.data1 < packet.src_data.data2;
      core_common_pkg::BR_BGEU: return packet.src_data.data1 >= packet.src_data.data2;
      default: return 1'b0;
    endcase
  endfunction

  function automatic common::addr_t get_actual_target(input bru_exec_packet_t packet);
    common::addr_t base;
    common::addr_t target;

    if (!get_take_branch(packet)) begin
      return packet.src_data.pc + 64'd4;
    end
    base = packet.instr.use_pc ? packet.src_data.pc : packet.src_data.data1;
    target = base + packet.src_data.imm;
    return packet.instr.jmp && !packet.instr.use_pc ? {target[63:1], 1'b0} : target;
  endfunction

  always_ff @(posedge clk) begin
    if (!rst) begin
      core_log_pkg::perf_log(
        $sformatf("%m"),
        $sformatf(
          "busy_cycles=%0d busy=%0b in_valid=%0b in_consume=%0b br_valid=%0b br_done=%0b out_valid=%0b complete_consume=%0b ctrl=%0b\n",
`ifndef SYNTHESIS
          perf_busy_cycles,
`else
          0,
`endif
          br_valid_q || completion_valid_q,
          exec_packet_i.valid[BruIdx],
          exec_packet_i.consume[BruIdx],
          br_packet_o.valid[BruIdx],
          br_packet_o.done[BruIdx],
          completion_packet_o.valid[BruIdx],
          completion_packet_o.consume[BruIdx],
          completion_packet_o.ctrl[BruIdx]
        )
      );
      core_log_pkg::file_log(
        "bru",
        $sformatf(
          "idx=%0d in_valid=%0b in_consume=%0b pc=%016h rob=%0d data1=%016h data2=%016h imm=%016h pred_taken=%0b pred_target=%016h mask=%b spec=%b br_valid=%0b br_valid_d=%0b br_done=%0b complete_valid=%0b complete_d=%0b origin=%016h target=%016h take=%0b correct=%0b ctrl=%0b\n",
          BruIdx,
          exec_packet_i.valid[BruIdx],
          exec_packet_i.consume[BruIdx],
          exec_packet_i.exec_packet[BruIdx].src_data.pc,
          exec_packet_i.exec_packet[BruIdx].rob_idx,
          exec_packet_i.exec_packet[BruIdx].src_data.data1,
          exec_packet_i.exec_packet[BruIdx].src_data.data2,
          exec_packet_i.exec_packet[BruIdx].src_data.imm,
          exec_packet_i.exec_packet[BruIdx].instr.pred_info.predicted_taken,
          exec_packet_i.exec_packet[BruIdx].instr.pred_info.predicted_target,
          exec_packet_i.exec_packet[BruIdx].instr_mask,
          exec_packet_i.exec_packet[BruIdx].spec_mask,
          br_valid_q,
          br_valid_d,
          br_packet_o.done[BruIdx],
          completion_valid_q,
          completion_valid_d,
          br_packet_d.origin,
          br_packet_d.target,
          br_packet_d.take_branch,
          br_packet_d.pred_correct,
          completion_packet_o.ctrl[BruIdx]
        )
      );
    end
  end

endmodule

`endif
