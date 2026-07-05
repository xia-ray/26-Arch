`ifndef BACKEND_FN_UNIT_DIV_SV
`define BACKEND_FN_UNIT_DIV_SV

`ifdef VERILATOR
`include "include/common.sv"
`include "include/core/core_common_pkg.sv"
`include "include/core/core_backend_pkg.sv"
`include "include/core/core_log_pkg.sv"

`include "src/backend/interface.sv"
`endif

module div
  import core_backend_pkg::div_exec_packet_t;
  import core_backend_pkg::completion_packet_t;
  import core_backend_pkg::bypass_emit_t;
  #(
    parameter int unsigned DivIdx = 0
  )
(
    input logic clk, rst,
    iq_div_reg.dst exec_packet_i,
    fu_completion_reg.src completion_packet_o,
    output logic bypass_valid_o,
    output bypass_emit_t bypass_o
);

  typedef logic [6:0] step_cnt_t;
  typedef logic [64:0] remainder_t;

  completion_packet_t completion_packet_d, completion_packet_q;
  div_exec_packet_t packet_d, packet_q;
  common::word_t dividend_d, dividend_q;
  common::word_t divisor_d, divisor_q;
  common::word_t quotient_d, quotient_q;
  remainder_t remainder_d, remainder_q;
  step_cnt_t step_cnt_d, step_cnt_q;
  logic busy_d, busy_q;
  logic valid_d, valid_q;

`ifndef SYNTHESIS
  longint unsigned perf_busy_cycles;
`endif

  assign completion_packet_o.valid[DivIdx] = valid_q;
  assign completion_packet_o.completion_packet[DivIdx] = completion_packet_q;
  assign exec_packet_i.ctrl[DivIdx] = completion_packet_o.ctrl[DivIdx];
  assign exec_packet_i.ctrl_data[DivIdx] = completion_packet_o.ctrl_data[DivIdx];

  always_comb begin
    logic ready;
    logic accept;
    div_exec_packet_t next_packet;
    common::word_t lhs;
    common::word_t rhs;
    common::word_t abs_lhs;
    common::word_t abs_rhs;
    common::word_t next_dividend;
    common::word_t next_quotient;
    remainder_t next_remainder;

    // default
    completion_packet_d = completion_packet_q;
    packet_d = packet_q;
    dividend_d = dividend_q;
    divisor_d = divisor_q;
    quotient_d = quotient_q;
    remainder_d = remainder_q;
    step_cnt_d = step_cnt_q;
    busy_d = busy_q;
    valid_d = valid_q;
    bypass_valid_o = 1'b0;
    bypass_o = '0;

    ready = !busy_q && (!valid_q || completion_packet_o.consume[DivIdx]);
    accept = exec_packet_i.valid[DivIdx] && ready;
    next_packet = exec_packet_i.exec_packet[DivIdx];
    lhs = get_operand(next_packet.src_data.data1, next_packet.instr.wd, next_packet.instr.sgn);
    rhs = get_operand(next_packet.src_data.data2, next_packet.instr.wd, next_packet.instr.sgn);
    abs_lhs = get_abs_operand(lhs, is_negative(lhs, next_packet.instr.sgn));
    abs_rhs = get_abs_operand(rhs, is_negative(rhs, next_packet.instr.sgn));
    next_dividend = dividend_q;
    next_quotient = quotient_q;
    next_remainder = remainder_q;

    exec_packet_i.consume[DivIdx] = accept;

    // normal dataflow
    if (completion_packet_o.consume[DivIdx]) begin
      valid_d = 1'b0;
    end

    if (busy_q) begin
      next_dividend = dividend_q << 1;
      next_quotient = quotient_q << 1;
      next_remainder = {remainder_q[63:0], dividend_q[63]};

      if (next_remainder >= {1'b0, divisor_q}) begin
        next_remainder = next_remainder - {1'b0, divisor_q};
        next_quotient[0] = 1'b1;
      end

      dividend_d = next_dividend;
      quotient_d = next_quotient;
      remainder_d = next_remainder;
      step_cnt_d = step_cnt_q - step_cnt_t'(1);

      if (step_cnt_q == step_cnt_t'(1)) begin
        completion_packet_d = get_completion_packet(packet_q, next_quotient, next_remainder[63:0]);
        valid_d = 1'b1;
        busy_d = 1'b0;
        step_cnt_d = '0;
        bypass_valid_o = completion_packet_d.dst_reg.wen && completion_packet_d.dst_reg.rd != '0;
        bypass_o = get_bypass_packet(completion_packet_d);
      end
    end

    if (accept) begin
      packet_d = next_packet;
      dividend_d = get_dividend(abs_lhs, next_packet.instr.wd);
      divisor_d = abs_rhs;
      quotient_d = '0;
      remainder_d = '0;
      step_cnt_d = get_step_cnt(next_packet.instr.wd);
      busy_d = 1'b1;

      if (rhs == '0) begin
        completion_packet_d = get_divide_by_zero_packet(next_packet, lhs);
        valid_d = 1'b1;
        busy_d = 1'b0;
        step_cnt_d = '0;
        bypass_valid_o = completion_packet_d.dst_reg.wen && completion_packet_d.dst_reg.rd != '0;
        bypass_o = get_bypass_packet(completion_packet_d);
      end
    end

    // control overwrite
    if (completion_packet_o.ctrl[DivIdx]) begin
      if (valid_d) begin
        if (is_flushed(completion_packet_o.ctrl[DivIdx], completion_packet_o.ctrl_data[DivIdx],
                       completion_packet_d.instr_mask)) begin
          valid_d = 1'b0;
        end else begin
          completion_packet_d =
              packet_after_ctrl(completion_packet_d, completion_packet_o.ctrl_data[DivIdx]);
        end
      end
      if (bypass_valid_o) begin
        if (is_flushed(completion_packet_o.ctrl[DivIdx], completion_packet_o.ctrl_data[DivIdx],
                       bypass_o.spec_mask)) begin
          bypass_valid_o = 1'b0;
          bypass_o = '0;
        end else begin
          bypass_o.spec_mask =
              core_backend_pkg::ctrl_apply_mask(completion_packet_o.ctrl_data[DivIdx], bypass_o.spec_mask);
        end
      end

      if (busy_d) begin
        if (is_flushed(completion_packet_o.ctrl[DivIdx], completion_packet_o.ctrl_data[DivIdx],
                       packet_d.instr_mask)) begin
          busy_d = 1'b0;
        end else begin
          packet_d = exec_packet_after_ctrl(packet_d, completion_packet_o.ctrl_data[DivIdx]);
        end
      end
    end
  end

  always_ff @(posedge clk) begin
    if (rst) begin
      completion_packet_q <= '0;
      packet_q <= '0;
      dividend_q <= '0;
      divisor_q <= '0;
      quotient_q <= '0;
      remainder_q <= '0;
      step_cnt_q <= '0;
      busy_q <= 1'b0;
      valid_q <= 1'b0;
    end else begin
      completion_packet_q <= completion_packet_d;
      packet_q <= packet_d;
      dividend_q <= dividend_d;
      divisor_q <= divisor_d;
      quotient_q <= quotient_d;
      remainder_q <= remainder_d;
      step_cnt_q <= step_cnt_d;
      busy_q <= busy_d;
      valid_q <= valid_d;
    end
  end

`ifndef SYNTHESIS
  always_ff @(posedge clk) begin
    if (rst) begin
      perf_busy_cycles <= '0;
    end else begin
      perf_busy_cycles <= perf_busy_cycles + longint'(busy_q || valid_q);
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

  function automatic div_exec_packet_t exec_packet_after_ctrl(
    input div_exec_packet_t packet,
    input core_backend_pkg::ctrl_data_t ctrl_data
  );
    div_exec_packet_t out;

    out = packet;
    out.instr_mask = core_backend_pkg::ctrl_apply_mask(ctrl_data, packet.instr_mask);
    return out;
  endfunction

  function automatic completion_packet_t get_completion_packet(
    input div_exec_packet_t packet,
    input common::word_t quotient,
    input common::word_t remainder
  );
    return '{
      dst_reg: packet.dst_reg,
      dst_data: get_result(packet, quotient, remainder),
      rob_idx: packet.rob_idx,
      instr_mask: packet.instr_mask
    };
  endfunction

  function automatic completion_packet_t get_divide_by_zero_packet(
    input div_exec_packet_t packet,
    input common::word_t lhs
  );
    common::word_t raw_res;

    raw_res = packet.instr.div_op == core_common_pkg::DIV_OP ? '1 : lhs;
    return '{
      dst_reg: packet.dst_reg,
      dst_data: get_word_result(raw_res, packet.instr.wd),
      rob_idx: packet.rob_idx,
      instr_mask: packet.instr_mask
    };
  endfunction

  function automatic bypass_emit_t get_bypass_packet(input completion_packet_t packet);
    return '{data: packet.dst_data, rd: packet.dst_reg.rd, spec_mask: packet.instr_mask};
  endfunction

  function automatic common::word_t get_result(
    input div_exec_packet_t packet,
    input common::word_t quotient,
    input common::word_t remainder
  );
    common::word_t raw_res;

    if (packet.instr.div_op == core_common_pkg::DIV_OP) begin
      raw_res = get_signed_quotient(packet, quotient);
    end else begin
      raw_res = get_signed_remainder(packet, remainder);
    end
    return get_word_result(raw_res, packet.instr.wd);
  endfunction

  function automatic common::word_t get_signed_quotient(
    input div_exec_packet_t packet,
    input common::word_t quotient
  );
    common::word_t lhs;
    common::word_t rhs;

    lhs = get_operand(packet.src_data.data1, packet.instr.wd, packet.instr.sgn);
    rhs = get_operand(packet.src_data.data2, packet.instr.wd, packet.instr.sgn);
    if (is_negative(lhs, packet.instr.sgn) ^ is_negative(rhs, packet.instr.sgn)) begin
      return common::word_t'(-quotient);
    end
    return quotient;
  endfunction

  function automatic common::word_t get_signed_remainder(
    input div_exec_packet_t packet,
    input common::word_t remainder
  );
    common::word_t lhs;

    lhs = get_operand(packet.src_data.data1, packet.instr.wd, packet.instr.sgn);
    if (is_negative(lhs, packet.instr.sgn)) begin
      return common::word_t'(-remainder);
    end
    return remainder;
  endfunction

  function automatic common::word_t get_operand(
    input common::word_t value,
    input logic wd,
    input logic sgn
  );
    if (!wd) begin
      return value;
    end
    return sgn ? common::word_t'($signed(value[31:0])) : {32'b0, value[31:0]};
  endfunction

  function automatic common::word_t get_abs_operand(
    input common::word_t operand,
    input logic negative
  );
    return negative ? common::word_t'(-operand) : operand;
  endfunction

  function automatic common::word_t get_dividend(
    input common::word_t abs_lhs,
    input logic wd
  );
    return wd ? {abs_lhs[31:0], 32'b0} : abs_lhs;
  endfunction

  function automatic common::word_t get_word_result(
    input common::word_t raw_res,
    input logic wd
  );
    return wd ? common::word_t'($signed(raw_res[31:0])) : raw_res;
  endfunction

  function automatic logic is_negative(
    input common::word_t operand,
    input logic sgn
  );
    return sgn && operand[63];
  endfunction

  function automatic step_cnt_t get_step_cnt(input logic wd);
    return wd ? step_cnt_t'(32) : step_cnt_t'(64);
  endfunction

  always_ff @(posedge clk) begin
    if (!rst) begin
      core_log_pkg::perf_log(
        $sformatf("%m"),
        $sformatf(
          "busy_cycles=%0d busy=%0b step=%0d in_valid=%0b in_consume=%0b out_valid=%0b complete_consume=%0b ctrl=%0b\n",
`ifndef SYNTHESIS
          perf_busy_cycles,
`else
          0,
`endif
          busy_q,
          step_cnt_q,
          exec_packet_i.valid[DivIdx],
          exec_packet_i.consume[DivIdx],
          completion_packet_o.valid[DivIdx],
          completion_packet_o.consume[DivIdx],
          completion_packet_o.ctrl[DivIdx]
        )
      );
      core_log_pkg::file_log(
        "div",
        $sformatf(
          "idx=%0d in_valid=%0b in_consume=%0b pc=%016h rob=%0d busy=%0b step=%0d valid=%0b valid_d=%0b complete_consume=%0b complete_rob=%0d rd=%0d data=%016h ctrl=%0b\n",
          DivIdx,
          exec_packet_i.valid[DivIdx],
          exec_packet_i.consume[DivIdx],
          exec_packet_i.valid[DivIdx] && exec_packet_i.consume[DivIdx] ?
              exec_packet_i.exec_packet[DivIdx].src_data.pc : packet_q.src_data.pc,
          exec_packet_i.valid[DivIdx] && exec_packet_i.consume[DivIdx] ?
              exec_packet_i.exec_packet[DivIdx].rob_idx : packet_q.rob_idx,
          busy_q,
          step_cnt_q,
          valid_q,
          valid_d,
          completion_packet_o.consume[DivIdx],
          completion_packet_d.rob_idx,
          completion_packet_d.dst_reg.rd,
          completion_packet_d.dst_data,
          completion_packet_o.ctrl[DivIdx]
        )
      );
    end
  end

endmodule

`endif
