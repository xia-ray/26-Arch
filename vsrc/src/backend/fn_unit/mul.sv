`ifndef BACKEND_FN_UNIT_MUL_SV
`define BACKEND_FN_UNIT_MUL_SV

`include "include/common.sv"
`include "include/core/core_common_pkg.sv"
`include "include/core/core_backend_pkg.sv"
`include "include/core/core_log_pkg.sv"

`include "src/backend/interface.sv"

module mul
  import core_backend_pkg::mul_exec_packet_t;
  import core_backend_pkg::completion_packet_t;
  #(
    parameter int unsigned MulIdx = 0
  )
(
    input logic clk, rst,
    rr_mul_reg.dst exec_packet_i,
    fu_completion_reg.src completion_packet_o
);

  completion_packet_t completion_packet_d, completion_packet_q;
  logic valid_d, valid_q;

  assign completion_packet_o.valid[MulIdx] = valid_q;
  assign completion_packet_o.completion_packet[MulIdx] = completion_packet_q;
  assign exec_packet_i.ctrl[MulIdx] = completion_packet_o.ctrl[MulIdx];
  assign exec_packet_i.ctrl_data[MulIdx] = completion_packet_o.ctrl_data[MulIdx];

  always_comb begin
    logic ready;
    completion_packet_t next_packet;

    // default
    completion_packet_d = completion_packet_q;
    valid_d = valid_q;

    ready = !valid_q || completion_packet_o.consume[MulIdx];
    next_packet = get_completion_packet(exec_packet_i.exec_packet[MulIdx]);

    exec_packet_i.consume[MulIdx] = exec_packet_i.valid[MulIdx] && ready;

    // normal dataflow
    if (completion_packet_o.consume[MulIdx]) begin
      valid_d = 1'b0;
    end

    if (exec_packet_i.valid[MulIdx] && exec_packet_i.consume[MulIdx]) begin
      completion_packet_d = next_packet;
      valid_d = 1'b1;
    end

    // control overwrite
    if (completion_packet_o.ctrl[MulIdx] && valid_d) begin
      if (is_flushed(completion_packet_o.ctrl[MulIdx], completion_packet_o.ctrl_data[MulIdx],
                     completion_packet_d.instr_mask)) begin
        valid_d = 1'b0;
      end else begin
        completion_packet_d =
            packet_after_ctrl(completion_packet_d, completion_packet_o.ctrl_data[MulIdx]);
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
    input mul_exec_packet_t packet
  );
    return '{
      dst_reg: packet.dst_reg,
      dst_data: get_result(packet),
      rob_idx: packet.rob_idx,
      instr_mask: packet.instr_mask
    };
  endfunction

  function automatic common::word_t get_result(input mul_exec_packet_t packet);
    logic [127:0] product;
    common::word_t lhs;
    common::word_t rhs;

    lhs = get_operand(packet.src_data.data1, packet.instr.wd, packet.instr.lhs_sgn);
    rhs = get_operand(packet.src_data.data2, packet.instr.wd, packet.instr.rhs_sgn);
    product = multiply(lhs, rhs, packet.instr.lhs_sgn, packet.instr.rhs_sgn);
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

  function automatic logic [127:0] multiply(
    input common::word_t lhs,
    input common::word_t rhs,
    input logic lhs_sgn,
    input logic rhs_sgn
  );
    logic signed [127:0] lhs_ext;
    logic signed [127:0] rhs_ext;

    lhs_ext = lhs_sgn ? {{64{lhs[63]}}, lhs} : {64'b0, lhs};
    rhs_ext = rhs_sgn ? {{64{rhs[63]}}, rhs} : {64'b0, rhs};
    return lhs_ext * rhs_ext;
  endfunction

  always_ff @(posedge clk) begin
    if (!rst) begin
      core_log_pkg::file_log(
        "mul",
        $sformatf(
          "idx=%0d in_valid=%0b in_consume=%0b valid=%0b valid_d=%0b complete_consume=%0b rob=%0d rd=%0d data=%016h ctrl=%0b\n",
          MulIdx,
          exec_packet_i.valid[MulIdx],
          exec_packet_i.consume[MulIdx],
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
