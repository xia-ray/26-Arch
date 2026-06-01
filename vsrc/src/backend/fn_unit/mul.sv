`ifndef BACKEND_FN_UNIT_MUL_SV
`define BACKEND_FN_UNIT_MUL_SV

`include "include/common.sv"
`include "include/core/core_conf_pkg.sv"
`include "include/core/core_common_pkg.sv"
`include "include/core/core_backend_pkg.sv"
`include "include/core/core_log_pkg.sv"

module mul
import core_common_pkg::MUL_LOW;
import core_common_pkg::MUL_HIGH;
import core_backend_pkg::mul_exec_packet_t;
import core_backend_pkg::completion_packet_t;
(
  input logic clk, rst,
  input logic valid,
  output logic ack,
  input mul_exec_packet_t exec_packet,
  input logic completion_packet_ack,
  output logic ready,
  output completion_packet_t completion_packet
);

common::word_t op1, op2, res;
logic signed[2 * XLEN - 1 : 0] ext_op1, ext_op2, product;
assign ack = !ready || completion_packet_ack;

always_comb begin : res_driver
  op1 = exec_packet.instr.wd ?
    (exec_packet.instr.lhs_sgn ?
      XLEN'($signed(exec_packet.src_data.data1[31:0])) :
      {32'b0, exec_packet.src_data.data1[31:0]}) :
    exec_packet.src_data.data1;
  op2 = exec_packet.instr.wd ?
    (exec_packet.instr.rhs_sgn ?
      XLEN'($signed(exec_packet.src_data.data2[31:0])) :
      {32'b0, exec_packet.src_data.data2[31:0]}) :
    exec_packet.src_data.data2;

  ext_op1 = exec_packet.instr.lhs_sgn ?
    {{XLEN{op1[XLEN - 1]}}, op1} : {XLEN'(0), op1};
  ext_op2 = exec_packet.instr.rhs_sgn ?
    {{XLEN{op2[XLEN - 1]}}, op2} : {XLEN'(0), op2};
  product = ext_op1 * ext_op2;

  case (exec_packet.instr.mul_op)
    MUL_LOW:  res = product[XLEN - 1 : 0];
    MUL_HIGH: res = product[2 * XLEN - 1 : XLEN];
    default:  res = '0;
  endcase
  if (exec_packet.instr.wd)
    res = XLEN'($signed(res[31:0]));
end

always_ff @(posedge clk) begin : output_driver
  if (rst) begin
    ready <= 1'b0;
    completion_packet <= '0;
  end else if (ack) begin
    ready <= valid;
    completion_packet <= valid ? '{
      dst_reg:            exec_packet.dst_reg,
      dst_data:           res,
      reorder_buffer_idx: exec_packet.reorder_buffer_idx
    } : '0;
  end
end

/* Log */
always_ff @(posedge clk) begin : log_driver
  core_log_pkg::file_log("mul", $sformatf(
    "rst=%0b valid=%0b ack=%0b ready=%0b cp_ack=%0b op1=%016h op2=%016h product=%032h res=%016h dst_wen=%0b dst=%0d rob=%0d completion_valid=%0b completion_rob=%0d completion_dst_wen=%0b completion_dst=%0d completion_data=%016h\n",
    rst, valid, ack, ready, completion_packet_ack, op1, op2, product, res,
    exec_packet.dst_reg.wen, exec_packet.dst_reg.rd,
    exec_packet.reorder_buffer_idx, ready, completion_packet.reorder_buffer_idx,
    completion_packet.dst_reg.wen, completion_packet.dst_reg.rd,
    completion_packet.dst_data));
end

endmodule

`endif
