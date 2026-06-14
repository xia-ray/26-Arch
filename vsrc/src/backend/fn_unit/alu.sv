`ifndef BACKEND_FN_UNIT_ALU_SV
`define BACKEND_FN_UNIT_ALU_SV

`include "include/common.sv"
`include "include/core/core_conf_pkg.sv"
`include "include/core/core_common_pkg.sv"
`include "include/core/core_backend_pkg.sv"
`include "include/core/core_log_pkg.sv"
`include "src/uni_com.sv"

module alu
  import core_common_pkg::ALU_NONE;
  import core_common_pkg::ALU_XOR;
  import core_common_pkg::ALU_OR;
  import core_common_pkg::ALU_AND;
  import core_common_pkg::ALU_ANDN;
  import core_common_pkg::ALU_LT;
  import core_common_pkg::ALU_GT;
  import core_common_pkg::ALU_SL;
  import core_common_pkg::ALU_SR;
  import core_common_pkg::ALU_ADD;
  import core_common_pkg::ALU_SUB;
  import core_backend_pkg::alu_exec_packet_t;
  import core_backend_pkg::completion_packet_t;
(
    input logic clk_i,
    input logic rst_i,
    uni_com.dst pipeline_ctrl_i,
    uni_com.src pipeline_ctrl_o,
    uni_com.dst exec_packet_i,
    uni_com.src completion_packet_o
);

  common::word_t op1, op2, raw_res, res;
  alu_exec_packet_t exec_packet;
  completion_packet_t completion_packet;
  logic can_update;
  core_backend_pkg::ctrl_t pipeline_ctrl;
  logic exec_flushed;
  logic completion_flushed;

  assign exec_packet = alu_exec_packet_t'(exec_packet_i.data);
  assign pipeline_ctrl = core_backend_pkg::ctrl_t'(pipeline_ctrl_i.data);
  assign exec_flushed = pipeline_ctrl_i.valid &&
      core_backend_pkg::ctrl_flush_packet(pipeline_ctrl, exec_packet.instr_mask);
  assign completion_flushed = pipeline_ctrl_i.valid &&
      core_backend_pkg::ctrl_flush_packet(pipeline_ctrl, completion_packet.instr_mask);
  assign pipeline_ctrl_o.valid = pipeline_ctrl_i.valid;
  assign pipeline_ctrl_o.data = pipeline_ctrl;
  assign pipeline_ctrl_i.consume = pipeline_ctrl_o.consume;
  assign can_update = !completion_packet_o.valid || completion_packet_o.consume;
  assign exec_packet_i.consume = exec_packet_i.valid && can_update;
  assign completion_packet_o.data = completion_packet;

  always_comb begin : res_driver
    op1 = exec_packet.instr.wd ?
        (exec_packet.instr.sgn ? XLEN'($signed(exec_packet.src_data.data1[31:0])) :
         {32'b0, exec_packet.src_data.data1[31:0]}) : exec_packet.src_data.data1;
    op2 = exec_packet.instr.wd ?
        (exec_packet.instr.sgn ? XLEN'($signed(exec_packet.src_data.data2[31:0])) :
         {32'b0, exec_packet.src_data.data2[31:0]}) : exec_packet.src_data.data2;
    case (exec_packet.instr.arith)
      ALU_NONE: raw_res = op1;
      ALU_XOR: raw_res = op1 ^ op2;
      ALU_OR: raw_res = op1 | op2;
      ALU_AND: raw_res = op1 & op2;
      ALU_ANDN: raw_res = op1 & ~op2;
      ALU_ADD: raw_res = op1 + op2;
      ALU_SUB: raw_res = op1 - op2;
      ALU_LT: raw_res = {63'b0, exec_packet.instr.sgn ? $signed(op1) < $signed(op2) : op1 < op2};
      ALU_GT: raw_res = {63'b0, exec_packet.instr.sgn ? $signed(op1) > $signed(op2) : op1 > op2};
      ALU_SL: raw_res = exec_packet.instr.wd ? op1 << op2[4:0] : op1 << op2[5:0];
      ALU_SR:
      raw_res = exec_packet.instr.sgn ?
          (exec_packet.instr.wd ? $signed(op1) >>> op2[4:0] : $signed(op1) >>> op2[5:0]) :
          (exec_packet.instr.wd ? op1 >> op2[4:0] : op1 >> op2[5:0]);
      default: raw_res = '0;
    endcase
    res = exec_packet.instr.wd ? XLEN'($signed(raw_res[31:0])) : raw_res;
  end

  always_ff @(posedge clk_i) begin : output_driver
    if (rst_i) begin
      completion_packet_o.valid <= 1'b0;
      completion_packet <= '0;
    end else if (pipeline_ctrl_i.valid && completion_flushed) begin
      completion_packet_o.valid <= 1'b0;
      completion_packet <= '0;
    end else if (can_update) begin
      completion_packet_o.valid <= exec_packet_i.valid && !exec_flushed;
      completion_packet <= exec_packet_i.valid ?
      '{
          dst_reg: exec_packet.dst_reg,
          dst_data: res,
          reorder_buffer_idx: exec_packet.reorder_buffer_idx,
          instr_mask: pipeline_ctrl_i.valid ?
              core_backend_pkg::ctrl_apply_mask(pipeline_ctrl, exec_packet.instr_mask) :
              exec_packet.instr_mask
      }
      : '0;
    end else if (pipeline_ctrl_i.valid) begin
      completion_packet.instr_mask <= core_backend_pkg::ctrl_apply_mask(
          pipeline_ctrl, completion_packet.instr_mask
      );
    end
  end

  /* Log */
  always_ff @(posedge clk_i) begin : log_driver
    core_log_pkg::file_log("alu", $sformatf(
                           "rst=%0b valid=%0b ack=%0b ready=%0b cp_ack=%0b op1=%016h op2=%016h res=%016h dst_wen=%0b dst=%0d rob=%0d instr_mask=%0h completion_valid=%0b completion_rob=%0d completion_dst_wen=%0b completion_dst=%0d completion_data=%016h completion_mask=%0h ctrl_valid=%0b ctrl_consume=%0b ctrl_type=%0d ctrl_mask=%0h exec_flushed=%0b completion_flushed=%0b\n",
                           rst_i,
                           exec_packet_i.valid,
                           exec_packet_i.consume,
                           completion_packet_o.valid,
                           completion_packet_o.consume,
                           op1,
                           op2,
                           res,
                           exec_packet.dst_reg.wen,
                           exec_packet.dst_reg.rd,
                           exec_packet.reorder_buffer_idx,
                           exec_packet.instr_mask,
                           completion_packet_o.valid,
                           completion_packet.reorder_buffer_idx,
                           completion_packet.dst_reg.wen,
                           completion_packet.dst_reg.rd,
                           completion_packet.dst_data,
                           completion_packet.instr_mask,
                           pipeline_ctrl_i.valid,
                           pipeline_ctrl_i.consume,
                           pipeline_ctrl.ctrl_type,
                           pipeline_ctrl.spec_mask,
                           exec_flushed,
                           completion_flushed
                           ));
  end

endmodule

`endif
