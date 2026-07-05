`ifndef BACKEND_FN_UNIT_MUL_SV
`define BACKEND_FN_UNIT_MUL_SV

`ifdef VERILATOR
`include "include/common.sv"
`include "include/core/core_common_pkg.sv"
`include "include/core/core_backend_pkg.sv"
`include "include/core/core_log_pkg.sv"

`include "src/backend/interface.sv"
`endif

module mul
  import core_backend_pkg::mul_exec_packet_t;
  import core_backend_pkg::completion_packet_t;
  import core_backend_pkg::bypass_emit_t;
  import core_conf_pkg::MUL_CYCLE_CNT;
  #(
    parameter int unsigned MulIdx = 0
  )
(
    input logic clk, rst,
    iq_mul_reg.dst exec_packet_i,
    fu_completion_reg.src completion_packet_o,
    output logic bypass_valid_o,
    output bypass_emit_t bypass_o
);

  typedef logic [6:0] step_cnt_t;
  typedef logic [127:0] product_t;
  localparam int unsigned MUL_STEP_BITS = 64 / MUL_CYCLE_CNT;
  localparam bit MUL_CYCLE_CNT_ASSERT = static_assert(
    MUL_CYCLE_CNT > 0 &&
    MUL_CYCLE_CNT <= 64 &&
    64 % MUL_CYCLE_CNT == 0
  );

  completion_packet_t completion_packet_d, completion_packet_q;
  mul_exec_packet_t packet_d, packet_q;
  product_t product_d, product_q;
  product_t multiplicand_d, multiplicand_q;
  common::word_t multiplier_d, multiplier_q;
  step_cnt_t step_cnt_d, step_cnt_q;
  logic busy_d, busy_q;
  logic valid_d, valid_q;

`ifndef SYNTHESIS
  longint unsigned perf_busy_cycles;
`endif

  assign completion_packet_o.valid[MulIdx] = valid_q;
  assign completion_packet_o.completion_packet[MulIdx] = completion_packet_q;
  assign exec_packet_i.ctrl[MulIdx] = completion_packet_o.ctrl[MulIdx];
  assign exec_packet_i.ctrl_data[MulIdx] = completion_packet_o.ctrl_data[MulIdx];

  always_comb begin
    logic ready;
    logic accept;
    product_t next_product;
    mul_exec_packet_t next_packet;

    // default
    completion_packet_d = completion_packet_q;
    packet_d = packet_q;
    product_d = product_q;
    multiplicand_d = multiplicand_q;
    multiplier_d = multiplier_q;
    step_cnt_d = step_cnt_q;
    busy_d = busy_q;
    valid_d = valid_q;
    bypass_valid_o = 1'b0;
    bypass_o = '0;

    ready = !busy_q && (!valid_q || completion_packet_o.consume[MulIdx]);
    accept = exec_packet_i.valid[MulIdx] && ready;
    next_product = product_q;
    next_packet = exec_packet_i.exec_packet[MulIdx];

    exec_packet_i.consume[MulIdx] = accept;

    // normal dataflow
    if (completion_packet_o.consume[MulIdx]) begin
      valid_d = 1'b0;
    end

    if (busy_q) begin
      next_product = get_next_product(product_q, multiplicand_q, multiplier_q);
      product_d = next_product;
      multiplicand_d = multiplicand_q << MUL_STEP_BITS;
      multiplier_d = multiplier_q >> MUL_STEP_BITS;
      step_cnt_d = step_cnt_q - step_cnt_t'(1);

      if (step_cnt_q == step_cnt_t'(1)) begin
        completion_packet_d = get_completion_packet(packet_q, next_product);
        valid_d = 1'b1;
        busy_d = 1'b0;
        step_cnt_d = '0;
        bypass_valid_o = completion_packet_d.dst_reg.wen && completion_packet_d.dst_reg.rd != '0;
        bypass_o = get_bypass_packet(completion_packet_d);
      end
    end

    if (accept) begin
      packet_d = next_packet;
      product_d = '0;
      multiplicand_d = get_multiplicand(next_packet);
      multiplier_d = get_multiplier(next_packet);
      step_cnt_d = get_step_cnt(next_packet.instr.wd);
      busy_d = 1'b1;
    end

    // control overwrite
    if (completion_packet_o.ctrl[MulIdx]) begin
      if (valid_d) begin
        if (is_flushed(completion_packet_o.ctrl[MulIdx], completion_packet_o.ctrl_data[MulIdx],
                       completion_packet_d.instr_mask)) begin
          valid_d = 1'b0;
        end else begin
          completion_packet_d =
              packet_after_ctrl(completion_packet_d, completion_packet_o.ctrl_data[MulIdx]);
        end
      end
      if (bypass_valid_o) begin
        if (is_flushed(completion_packet_o.ctrl[MulIdx], completion_packet_o.ctrl_data[MulIdx],
                       bypass_o.spec_mask)) begin
          bypass_valid_o = 1'b0;
          bypass_o = '0;
        end else begin
          bypass_o.spec_mask =
              core_backend_pkg::ctrl_apply_mask(completion_packet_o.ctrl_data[MulIdx], bypass_o.spec_mask);
        end
      end

      if (busy_d) begin
        if (is_flushed(completion_packet_o.ctrl[MulIdx], completion_packet_o.ctrl_data[MulIdx],
                       packet_d.instr_mask)) begin
          busy_d = 1'b0;
        end else begin
          packet_d = exec_packet_after_ctrl(packet_d, completion_packet_o.ctrl_data[MulIdx]);
        end
      end
    end
  end

  always_ff @(posedge clk) begin
    if (rst) begin
      completion_packet_q <= '0;
      packet_q <= '0;
      product_q <= '0;
      multiplicand_q <= '0;
      multiplier_q <= '0;
      step_cnt_q <= '0;
      busy_q <= 1'b0;
      valid_q <= 1'b0;
    end else begin
      completion_packet_q <= completion_packet_d;
      packet_q <= packet_d;
      product_q <= product_d;
      multiplicand_q <= multiplicand_d;
      multiplier_q <= multiplier_d;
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

  function automatic mul_exec_packet_t exec_packet_after_ctrl(
    input mul_exec_packet_t packet,
    input core_backend_pkg::ctrl_data_t ctrl_data
  );
    mul_exec_packet_t out;

    out = packet;
    out.instr_mask = core_backend_pkg::ctrl_apply_mask(ctrl_data, packet.instr_mask);
    return out;
  endfunction

  function automatic completion_packet_t get_completion_packet(
    input mul_exec_packet_t packet,
    input product_t product
  );
    return '{
      dst_reg: packet.dst_reg,
      dst_data: get_result(packet, product),
      rob_idx: packet.rob_idx,
      instr_mask: packet.instr_mask
    };
  endfunction

  function automatic bypass_emit_t get_bypass_packet(input completion_packet_t packet);
    return '{data: packet.dst_data, rd: packet.dst_reg.rd, spec_mask: packet.instr_mask};
  endfunction

  function automatic product_t get_next_product(
    input product_t product,
    input product_t multiplicand,
    input common::word_t multiplier
  );
    product_t out;

    out = product;
    for (int bit_idx = 0; bit_idx < MUL_STEP_BITS; bit_idx++) begin
      if (multiplier[bit_idx]) begin
        out += multiplicand << bit_idx;
      end
    end
    return out;
  endfunction

  function automatic product_t get_multiplicand(input mul_exec_packet_t packet);
    common::word_t lhs;

    lhs = get_operand(packet.src_data.data1, packet.instr.wd, packet.instr.lhs_sgn);
    return {64'b0, get_abs_operand(lhs, is_negative(lhs, packet.instr.lhs_sgn))};
  endfunction

  function automatic common::word_t get_multiplier(input mul_exec_packet_t packet);
    common::word_t rhs;

    rhs = get_operand(packet.src_data.data2, packet.instr.wd, packet.instr.rhs_sgn);
    return get_abs_operand(rhs, is_negative(rhs, packet.instr.rhs_sgn));
  endfunction

  function automatic common::word_t get_result(
    input mul_exec_packet_t packet,
    input product_t unsigned_product
  );
    product_t product;

    product = get_product_negative(packet) ? product_t'(-unsigned_product) : unsigned_product;
    if (packet.instr.mul_op == core_common_pkg::MUL_HIGH) begin
      return packet.instr.wd ? common::word_t'($signed(product[63:32])) : product[127:64];
    end
    return packet.instr.wd ? common::word_t'($signed(product[31:0])) : product[63:0];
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

  function automatic logic get_product_negative(input mul_exec_packet_t packet);
    common::word_t lhs;
    common::word_t rhs;

    lhs = get_operand(packet.src_data.data1, packet.instr.wd, packet.instr.lhs_sgn);
    rhs = get_operand(packet.src_data.data2, packet.instr.wd, packet.instr.rhs_sgn);
    return is_negative(lhs, packet.instr.lhs_sgn) ^ is_negative(rhs, packet.instr.rhs_sgn);
  endfunction

  function automatic logic is_negative(
    input common::word_t operand,
    input logic sgn
  );
    return sgn && operand[63];
  endfunction

  function automatic step_cnt_t get_step_cnt(input logic wd);
    return wd ? step_cnt_t'(get_step_count(32)) : step_cnt_t'(get_step_count(64));
  endfunction

  function automatic int unsigned get_step_count(input int unsigned bit_count);
    return (bit_count + MUL_STEP_BITS - 1) / MUL_STEP_BITS;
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
          exec_packet_i.valid[MulIdx],
          exec_packet_i.consume[MulIdx],
          completion_packet_o.valid[MulIdx],
          completion_packet_o.consume[MulIdx],
          completion_packet_o.ctrl[MulIdx]
        )
      );
      core_log_pkg::file_log(
        "mul",
        $sformatf(
          "idx=%0d in_valid=%0b in_consume=%0b pc=%016h rob=%0d busy=%0b step=%0d valid=%0b valid_d=%0b complete_consume=%0b complete_rob=%0d rd=%0d data=%016h ctrl=%0b\n",
          MulIdx,
          exec_packet_i.valid[MulIdx],
          exec_packet_i.consume[MulIdx],
          exec_packet_i.valid[MulIdx] && exec_packet_i.consume[MulIdx] ?
              exec_packet_i.exec_packet[MulIdx].src_data.pc : packet_q.src_data.pc,
          exec_packet_i.valid[MulIdx] && exec_packet_i.consume[MulIdx] ?
              exec_packet_i.exec_packet[MulIdx].rob_idx : packet_q.rob_idx,
          busy_q,
          step_cnt_q,
          valid_q,
          valid_d,
          completion_packet_o.consume[MulIdx],
          completion_packet_d.rob_idx,
          completion_packet_d.dst_reg.rd,
          completion_packet_d.dst_data,
          completion_packet_o.ctrl[MulIdx]
        )
      );
    end
  end

endmodule

`endif
