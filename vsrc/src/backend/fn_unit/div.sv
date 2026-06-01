`ifndef BACKEND_FN_UNIT_DIV_SV
`define BACKEND_FN_UNIT_DIV_SV

`include "include/common.sv"
`include "include/core/core_conf_pkg.sv"
`include "include/core/core_common_pkg.sv"
`include "include/core/core_backend_pkg.sv"
`include "include/core/core_log_pkg.sv"

module div
import core_common_pkg::DIV_OP;
import core_common_pkg::REM_OP;
import core_backend_pkg::div_exec_packet_t;
import core_backend_pkg::completion_packet_t;
(
  input logic clk, rst,
  input logic valid,
  output logic ack,
  input div_exec_packet_t exec_packet,
  input logic completion_packet_ack,
  output logic ready,
  output completion_packet_t completion_packet
);

common::word_t op1, op2, res;
common::word_t quotient, remainder;
logic divide_by_zero, signed_overflow;
assign ack = !ready || completion_packet_ack;

always_comb begin : res_driver
  op1 = exec_packet.instr.wd ?
    (exec_packet.instr.sgn ?
      XLEN'($signed(exec_packet.src_data.data1[31:0])) :
      {32'b0, exec_packet.src_data.data1[31:0]}) :
    exec_packet.src_data.data1;
  op2 = exec_packet.instr.wd ?
    (exec_packet.instr.sgn ?
      XLEN'($signed(exec_packet.src_data.data2[31:0])) :
      {32'b0, exec_packet.src_data.data2[31:0]}) :
    exec_packet.src_data.data2;

  divide_by_zero = op2 == '0;
  signed_overflow = exec_packet.instr.sgn &&
    ((exec_packet.instr.wd &&
      op1 == XLEN'($signed(32'h8000_0000)) &&
      op2 == XLEN'($signed(-32'sd1))) ||
     (!exec_packet.instr.wd &&
      op1 == {1'b1, {(XLEN - 1){1'b0}}} &&
      op2 == {XLEN{1'b1}}));

  quotient = '0;
  remainder = '0;
  if (divide_by_zero) begin
    quotient = {XLEN{1'b1}};
    remainder = op1;
  end else if (signed_overflow) begin
    quotient = op1;
    remainder = '0;
  end else if (exec_packet.instr.sgn) begin
    quotient = $signed(op1) / $signed(op2);
    remainder = $signed(op1) % $signed(op2);
  end else begin
    quotient = op1 / op2;
    remainder = op1 % op2;
  end

  case (exec_packet.instr.div_op)
    DIV_OP: res = quotient;
    REM_OP: res = remainder;
    default: res = '0;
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
  core_log_pkg::file_log("div", $sformatf(
    "rst=%0b valid=%0b ack=%0b ready=%0b cp_ack=%0b op1=%016h op2=%016h div0=%0b ovf=%0b quot=%016h rem=%016h res=%016h dst_wen=%0b dst=%0d rob=%0d completion_valid=%0b completion_rob=%0d completion_dst_wen=%0b completion_dst=%0d completion_data=%016h\n",
    rst, valid, ack, ready, completion_packet_ack, op1, op2,
    divide_by_zero, signed_overflow, quotient, remainder, res,
    exec_packet.dst_reg.wen, exec_packet.dst_reg.rd,
    exec_packet.reorder_buffer_idx, ready, completion_packet.reorder_buffer_idx,
    completion_packet.dst_reg.wen, completion_packet.dst_reg.rd,
    completion_packet.dst_data));
end

endmodule

`endif
