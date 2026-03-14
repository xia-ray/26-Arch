`ifndef __EXECUTION_UNIT_SV
`define __EXECUTION_UNIT_SV

`ifdef VERILATOR
`include "include/common.sv"
`include "include/impl_common.sv"
`endif

import common::*;

module execution_unit (
  /* Input */
  input ex_in_t in,
  /* Forwarding */
  input fwd_t fwd1, fwd2,
  /* Branch */
  output logic branch,
  output word_t branch_dst,
  /* Complex Calculations */
  output logic mul_en,
  input logic mul_idle,
  input word_t mul_res,
  /* Freeze */
  output logic freeze,
  /* Outputs */
  output ex_out_t out,
  output logic except
);

word_t op1, op2;
always_comb begin: handle_forward
  op1 = fwd1.flag ? fwd1.data : in.data1;
  op2 = fwd2.flag ? fwd2.data : in.data2;
end

word_t alu_res;
always_comb begin: alu
  /* ALU Execution */
  case (in.alu_op)
    ALU_ADD: alu_res = op1 + op2;
    ALU_SUB: alu_res = op1 - op2;
    ALU_XOR: alu_res = op1 ^ op2;
    ALU_OR:  alu_res = op1 | op2;
    ALU_AND: alu_res = op1 & op2;
    ALU_MUL: begin
      alu_res = 64'b0;
      $fatal(1, "Multiplication not supported.");
    end
    ALU_DIV: begin
      alu_res = 64'b0;
      $fatal(1, "Division not supported.");
    end
    default: begin
      $fatal(1, "Unrecongnized alu operation: %d", in.alu_op);
      alu_res = 64'b0;
    end
  endcase
  /* Word Instruction Sign Extension */
  if (in.word_op) alu_res = `SGNEXT(alu_res, 32, 64);
end

always_comb begin : branch_driver
  branch = 1'b0;
  branch_dst = 64'b0;
end

always_comb begin : output_driver
  /* Pass on from in. */
  out.wmem = in.wmem;
  out.lmem = in.lmem;
  out.wreg = in.wreg;
  out.rd = in.rd;
  out.instr = in.instr;
  out.pc = in.pc;
  out.trap = in.trap;
  out.wen = in.wen;

  out.data = alu_res;
  out.mem_data = '0;
  out.mem_size = '0;
  if (in.wreg) out.wdest = {3'b0, in.rd};
  else if (in.wmem) out.wdest = alu_res[7:0];
  else out.wdest = '0;
  if (in.wreg) out.wdata = alu_res;
  else if (in.wmem) out.wdata = in.data2;
end


endmodule

`endif
