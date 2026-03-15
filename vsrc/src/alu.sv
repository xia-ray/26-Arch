`ifndef __ALU_SV
`define __ALU_SV

`ifdef verilator
`include "include/common.sv"
`include "include/core_common.sv"
`endif

import common::*;
import core_common::*;

module alu (
  input word_t op1, op2,
  input alu_op_t alu_op,
  input logic word_op,
  /* Complex Calculations */
  output logic mul_en, mul_ack,
  input logic mul_idle, mul_done,
  input word_t mul_res,
  output logic div_en, div_ack,
  output logic div_sgn,
  input logic div_idle, div_done,
  input word_t div_quo, div_rem,
  /* Freeze */
  output logic freeze,
  /* Output */
  output word_t res
);

always_comb begin: alu_logic
  mul_en = 1'b0;
  mul_ack = 1'b0;
  div_en = 1'b0;
  div_ack = 1'b0;
  freeze = 1'b0;
  /* ALU Execution */
  case (alu_op)
    ALU_ADD: res = op1 + op2;
    ALU_SUB: res = op1 - op2;
    ALU_XOR: res = op1 ^ op2;
    ALU_OR:  res = op1 | op2;
    ALU_AND: res = op1 & op2;
    ALU_MUL: begin
      /* Use MU. */
      if (mul_done) begin
        res = mul_res;
        mul_ack = 1'b1;
      end else begin
        res = '0;
        mul_en = mul_idle;
        mul_ack = 1'b0;
        freeze = 1'b1;
      end
    end
    ALU_DIV,
    ALU_REM: begin
      if (div_done) begin
        div_ack = 1'b1;
        res = (alu_op == ALU_DIV) ? div_quo : div_rem;
      end else begin
        res = '0;
        div_en = div_idle;
        div_sgn = 1'b1;
        div_ack = 1'b0;
        freeze = 1'b1;
      end
    end
    ALU_DIVU,
    ALU_REMU: begin
      if (div_done) begin
        res = (alu_op == ALU_DIV) ? div_quo : div_rem;
        div_ack = 1'b1;
      end else begin
        res = '0;
        div_en = div_idle;
        div_sgn = 1'b0;
        div_ack = 1'b0;
        freeze = 1'b1;
      end
    end
    default: begin
      $fatal(1, "Unrecongnized alu operation: %d", alu_op);
      res = 64'b0;
    end
  endcase
  /* Word Instruction Sign Extension */
  if (word_op) res = `SGNEXT(res, 32, 64);
end
  
endmodule

`endif