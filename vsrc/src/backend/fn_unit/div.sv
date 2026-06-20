`ifndef BACKEND_FN_UNIT_DIV_SV
`define BACKEND_FN_UNIT_DIV_SV

`include "include/common.sv"
`include "include/core/core_common_pkg.sv"
`include "include/core/core_backend_pkg.sv"

`include "src/backend/interface.sv"

module div
  import core_backend_pkg::div_exec_packet_t;
  import core_backend_pkg::completion_packet_t;
(
    input logic clk, rst,
    rr_div_reg.dst exec_packet_i,
    fu_completion_reg.src completion_packet_o
);

  completion_packet_t completion_packet_d, completion_packet_q;
  logic valid_d, valid_q;

  assign completion_packet_o.valid = valid_q;
  assign completion_packet_o.completion_packet = completion_packet_q;
  assign exec_packet_i.ctrl = completion_packet_o.ctrl;
  assign exec_packet_i.ctrl_data = completion_packet_o.ctrl_data;

  always_comb begin
    logic ready;
    completion_packet_t next_packet;

    // default
    completion_packet_d = completion_packet_q;
    valid_d = valid_q;

    ready = !valid_q || completion_packet_o.consume;
    next_packet = get_completion_packet(exec_packet_i.exec_packet);

    exec_packet_i.consume = exec_packet_i.valid && ready;

    // normal dataflow
    if (completion_packet_o.consume) begin
      valid_d = 1'b0;
    end

    if (exec_packet_i.valid && exec_packet_i.consume) begin
      completion_packet_d = next_packet;
      valid_d = 1'b1;
    end

    // control overwrite
    if (completion_packet_o.ctrl && valid_d) begin
      if (is_flushed(completion_packet_o.ctrl, completion_packet_o.ctrl_data,
                     completion_packet_d.instr_mask)) begin
        valid_d = 1'b0;
      end else begin
        completion_packet_d = packet_after_ctrl(completion_packet_d, completion_packet_o.ctrl_data);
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
    input div_exec_packet_t packet
  );
    return '{
      dst_reg: packet.dst_reg,
      dst_data: get_result(packet),
      rob_idx: packet.rob_idx,
      instr_mask: packet.instr_mask
    };
  endfunction

  function automatic common::word_t get_result(input div_exec_packet_t packet);
    common::word_t lhs;
    common::word_t rhs;
    common::word_t raw_res;

    lhs = get_operand(packet.src_data.data1, packet.instr.wd, packet.instr.sgn);
    rhs = get_operand(packet.src_data.data2, packet.instr.wd, packet.instr.sgn);
    if (rhs == '0) begin
      raw_res = packet.instr.div_op == core_common_pkg::DIV_OP ? '1 : lhs;
    end else if (packet.instr.sgn) begin
      raw_res = packet.instr.div_op == core_common_pkg::DIV_OP ?
          common::word_t'($signed(lhs) / $signed(rhs)) :
          common::word_t'($signed(lhs) % $signed(rhs));
    end else begin
      raw_res = packet.instr.div_op == core_common_pkg::DIV_OP ? lhs / rhs : lhs % rhs;
    end
    return packet.instr.wd ? common::word_t'($signed(raw_res[31:0])) : raw_res;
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

endmodule

`endif
