`ifndef BACKEND_FN_UNIT_ALU_SV
`define BACKEND_FN_UNIT_ALU_SV

`include "include/common.sv"
`include "include/core/core_conf_pkg.sv"
`include "include/core/core_common_pkg.sv"
`include "include/core/core_backend_pkg.sv"
`include "include/core/core_log_pkg.sv"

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
    input logic valid_i,
    output logic ack_o,
    input alu_exec_packet_t exec_packet_i,
    input logic completion_packet_ack_i,
    output logic ready_o,
    output completion_packet_t completion_packet_o
);

  common::word_t op1, op2, raw_res, res;
  assign ack_o = !ready_o || completion_packet_ack_i;

  always_comb begin : res_driver
    op1 = exec_packet_i.instr.wd ?
        (exec_packet_i.instr.sgn ? XLEN'($signed(exec_packet_i.src_data.data1[31:0])) :
         {32'b0, exec_packet_i.src_data.data1[31:0]}) : exec_packet_i.src_data.data1;
    op2 = exec_packet_i.instr.wd ?
        (exec_packet_i.instr.sgn ? XLEN'($signed(exec_packet_i.src_data.data2[31:0])) :
         {32'b0, exec_packet_i.src_data.data2[31:0]}) : exec_packet_i.src_data.data2;
    case (exec_packet_i.instr.arith)
      ALU_NONE: raw_res = op1;
      ALU_XOR: raw_res = op1 ^ op2;
      ALU_OR: raw_res = op1 | op2;
      ALU_AND: raw_res = op1 & op2;
      ALU_ANDN: raw_res = op1 & ~op2;
      ALU_ADD: raw_res = op1 + op2;
      ALU_SUB: raw_res = op1 - op2;
      ALU_LT: raw_res = {63'b0, exec_packet_i.instr.sgn ? $signed(op1) < $signed(op2) : op1 < op2};
      ALU_GT: raw_res = {63'b0, exec_packet_i.instr.sgn ? $signed(op1) > $signed(op2) : op1 > op2};
      ALU_SL: raw_res = exec_packet_i.instr.wd ? op1 << op2[4:0] : op1 << op2[5:0];
      ALU_SR:
      raw_res = exec_packet_i.instr.sgn ?
          (exec_packet_i.instr.wd ? $signed(op1) >>> op2[4:0] : $signed(op1) >>> op2[5:0]) :
          (exec_packet_i.instr.wd ? op1 >> op2[4:0] : op1 >> op2[5:0]);
      default: raw_res = '0;
    endcase
    res = exec_packet_i.instr.wd ? XLEN'($signed(raw_res[31:0])) : raw_res;
  end

  always_ff @(posedge clk_i) begin : output_driver
    if (rst_i) begin
      ready_o <= 1'b0;
      completion_packet_o <= '0;
    end else if (ack_o) begin
      ready_o <= valid_i;
      completion_packet_o <= valid_i ?
      '{
          dst_reg: exec_packet_i.dst_reg,
          dst_data: res,
          reorder_buffer_idx: exec_packet_i.reorder_buffer_idx
      }
      : '0;
    end
  end

  /* Log */
  always_ff @(posedge clk_i) begin : log_driver
    core_log_pkg::file_log("alu", $sformatf(
                           "rst_i=%0b valid_i=%0b ack_o=%0b ready_o=%0b cp_ack=%0b op1=%016h op2=%016h res=%016h dst_wen=%0b dst=%0d rob=%0d completion_valid=%0b completion_rob=%0d completion_dst_wen=%0b completion_dst=%0d completion_data=%016h\n",
                           rst_i,
                           valid_i,
                           ack_o,
                           ready_o,
                           completion_packet_ack_i,
                           op1,
                           op2,
                           res,
                           exec_packet_i.dst_reg.wen,
                           exec_packet_i.dst_reg.rd,
                           exec_packet_i.reorder_buffer_idx,
                           ready_o,
                           completion_packet_o.reorder_buffer_idx,
                           completion_packet_o.dst_reg.wen,
                           completion_packet_o.dst_reg.rd,
                           completion_packet_o.dst_data
                           ));
  end

endmodule

`endif
