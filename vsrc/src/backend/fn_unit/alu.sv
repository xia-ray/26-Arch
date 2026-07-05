`ifndef BACKEND_FN_UNIT_ALU_SV
`define BACKEND_FN_UNIT_ALU_SV

`ifdef VERILATOR
`include "include/common.sv"
`include "include/core/core_common_pkg.sv"
`include "include/core/core_backend_pkg.sv"
`include "include/core/core_log_pkg.sv"

`include "src/backend/interface.sv"
`endif

module alu
  import core_backend_pkg::alu_exec_packet_t;
  import core_backend_pkg::completion_packet_t;
  import core_backend_pkg::bypass_emit_t;
  #(
    parameter int unsigned AluIdx = 0
  )
(
    input logic clk, rst,
    iq_alu_reg.dst exec_packet_i,
    fu_completion_reg.src completion_packet_o,
    output logic bypass_valid_o,
    output bypass_emit_t bypass_o
);

  completion_packet_t completion_packet_d, completion_packet_q;
  logic valid_d, valid_q;

`ifndef SYNTHESIS
  longint unsigned perf_busy_cycles;
`endif

  assign completion_packet_o.valid[AluIdx] = valid_q;
  assign completion_packet_o.completion_packet[AluIdx] = completion_packet_q;
  assign exec_packet_i.ctrl[AluIdx] = completion_packet_o.ctrl[AluIdx];
  assign exec_packet_i.ctrl_data[AluIdx] = completion_packet_o.ctrl_data[AluIdx];

  always_comb begin
    logic ready;
    completion_packet_t next_packet;

    // default
    completion_packet_d = completion_packet_q;
    valid_d = valid_q;
    bypass_valid_o = 1'b0;
    bypass_o = '0;

    ready = !valid_q || completion_packet_o.consume[AluIdx];
    next_packet = get_completion_packet(exec_packet_i.exec_packet[AluIdx]);

    exec_packet_i.consume[AluIdx] = exec_packet_i.valid[AluIdx] && ready;

    // normal dataflow
    if (completion_packet_o.consume[AluIdx]) begin
      valid_d = 1'b0;
    end

    if (exec_packet_i.valid[AluIdx] && exec_packet_i.consume[AluIdx]) begin
      completion_packet_d = next_packet;
      valid_d = 1'b1;
      bypass_valid_o = next_packet.dst_reg.wen && next_packet.dst_reg.rd != '0;
      bypass_o = get_bypass_packet(next_packet);
    end

    // control overwrite
    if (completion_packet_o.ctrl[AluIdx] && valid_d) begin
      if (is_flushed(completion_packet_o.ctrl[AluIdx], completion_packet_o.ctrl_data[AluIdx],
                     completion_packet_d.instr_mask)) begin
        valid_d = 1'b0;
      end else begin
        completion_packet_d =
            packet_after_ctrl(completion_packet_d, completion_packet_o.ctrl_data[AluIdx]);
      end
    end
    if (completion_packet_o.ctrl[AluIdx] && bypass_valid_o) begin
      if (is_flushed(
          completion_packet_o.ctrl[AluIdx], completion_packet_o.ctrl_data[AluIdx], bypass_o.spec_mask
      )) begin
        bypass_valid_o = 1'b0;
        bypass_o = '0;
      end else begin
        bypass_o.spec_mask =
            core_backend_pkg::ctrl_apply_mask(completion_packet_o.ctrl_data[AluIdx], bypass_o.spec_mask);
      end
    end
  end

  always_ff @(posedge clk) begin
    if (rst) begin
      completion_packet_q <= '0;
      valid_q <= 1'b0;
    end else begin
      completion_packet_q <= completion_packet_d;
      valid_q <= valid_d;
    end
  end

`ifndef SYNTHESIS
  always_ff @(posedge clk) begin
    if (rst) begin
      perf_busy_cycles <= '0;
    end else begin
      perf_busy_cycles <= perf_busy_cycles + longint'(valid_q);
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
    input alu_exec_packet_t packet
  );
    return '{
      dst_reg: packet.dst_reg,
      dst_data: get_result(packet),
      rob_idx: packet.rob_idx,
      instr_mask: packet.instr_mask
    };
  endfunction

  function automatic bypass_emit_t get_bypass_packet(input completion_packet_t packet);
    return '{data: packet.dst_data, rd: packet.dst_reg.rd, spec_mask: packet.instr_mask};
  endfunction

  function automatic common::word_t get_result(input alu_exec_packet_t packet);
    common::word_t op1;
    common::word_t op2;
    common::word_t raw_res;

    op1 = get_word_operand(packet.src_data.data1, packet.instr.wd, packet.instr.sgn);
    op2 = get_word_operand(packet.src_data.data2, packet.instr.wd, packet.instr.sgn);
    unique case (packet.instr.arith)
      core_common_pkg::ALU_NONE: raw_res = op1;
      core_common_pkg::ALU_XOR:  raw_res = op1 ^ op2;
      core_common_pkg::ALU_OR:   raw_res = op1 | op2;
      core_common_pkg::ALU_AND:  raw_res = op1 & op2;
      core_common_pkg::ALU_ANDN: raw_res = op1 & ~op2;
      core_common_pkg::ALU_ADD:  raw_res = op1 + op2;
      core_common_pkg::ALU_SUB:  raw_res = op1 - op2;
      core_common_pkg::ALU_LT:   raw_res = {63'b0, packet.instr.sgn ? $signed(op1) < $signed(op2) : op1 < op2};
      core_common_pkg::ALU_GT:   raw_res = {63'b0, packet.instr.sgn ? $signed(op1) > $signed(op2) : op1 > op2};
      core_common_pkg::ALU_SL:   raw_res = packet.instr.wd ? op1 << op2[4:0] : op1 << op2[5:0];
      core_common_pkg::ALU_SR: begin
        raw_res = packet.instr.sgn ?
            (packet.instr.wd ? common::word_t'($signed(op1) >>> op2[4:0]) :
                               common::word_t'($signed(op1) >>> op2[5:0])) :
            (packet.instr.wd ? op1 >> op2[4:0] : op1 >> op2[5:0]);
      end
      default: raw_res = '0;
    endcase
    return packet.instr.wd ? common::word_t'($signed(raw_res[31:0])) : raw_res;
  endfunction

  function automatic common::word_t get_word_operand(
    input common::word_t value,
    input logic wd,
    input logic sgn
  );
    if (!wd) begin
      return value;
    end
    return sgn ? common::word_t'($signed(value[31:0])) : {32'b0, value[31:0]};
  endfunction

  always_ff @(posedge clk) begin
    if (!rst) begin
      core_log_pkg::perf_log(
        $sformatf("%m"),
        $sformatf(
          "busy_cycles=%0d busy=%0b in_valid=%0b in_consume=%0b out_valid=%0b complete_consume=%0b ctrl=%0b\n",
`ifndef SYNTHESIS
          perf_busy_cycles,
`else
          0,
`endif
          valid_q,
          exec_packet_i.valid[AluIdx],
          exec_packet_i.consume[AluIdx],
          completion_packet_o.valid[AluIdx],
          completion_packet_o.consume[AluIdx],
          completion_packet_o.ctrl[AluIdx]
        )
      );
      core_log_pkg::file_log(
        "alu",
        $sformatf(
          "idx=%0d in_valid=%0b in_consume=%0b pc=%016h rob_i=%0d data1=%016h data2=%016h imm=%016h mask_i=%b valid=%0b valid_d=%0b complete_consume=%0b rob=%0d rd=%0d data=%016h ctrl=%0b\n",
          AluIdx,
          exec_packet_i.valid[AluIdx],
          exec_packet_i.consume[AluIdx],
          exec_packet_i.exec_packet[AluIdx].src_data.pc,
          exec_packet_i.exec_packet[AluIdx].rob_idx,
          exec_packet_i.exec_packet[AluIdx].src_data.data1,
          exec_packet_i.exec_packet[AluIdx].src_data.data2,
          exec_packet_i.exec_packet[AluIdx].src_data.imm,
          exec_packet_i.exec_packet[AluIdx].instr_mask,
          valid_q,
          valid_d,
          completion_packet_o.consume[AluIdx],
          completion_packet_d.rob_idx,
          completion_packet_d.dst_reg.rd,
          completion_packet_d.dst_data,
          completion_packet_o.ctrl[AluIdx]
        )
      );
    end
  end

endmodule

`endif
