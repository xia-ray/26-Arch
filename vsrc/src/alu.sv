`ifndef __ALU_SV
`define __ALU_SV

`ifdef verilator
`include "include/common.sv"
`include "include/core_common.sv"
`endif

import common::*;
import core_common::*;

module alu (
  input word_t data1, data2,
  input alu_op_t alu_op,
  input logic word_op,
  /* Complex Calculations */
  output word_t op1, op2,
  output logic mul_en, mul_ack,
  input logic mul_idle, mul_done,
  input word_t mul_res,
  output logic div_en, div_ack,
  output logic div_signed_op,
  input logic div_idle, div_done,
  input word_t div_quo, div_rem,
  /* Freeze */
  output logic freeze,
  /* Output */
  output word_t res
);

word_t raw_res;
always_comb begin: alu_logic
  op1 = data1;
  op2 = data2;
  mul_en = 1'b0;
  mul_ack = 1'b0;
  div_en = 1'b0;
  div_signed_op = 1'b0;
  div_ack = 1'b0;
  freeze = 1'b0;
  /* ALU Execution */
  case (alu_op)
    ALU_ADD: raw_res = op1 + op2;
    ALU_SUB: raw_res = op1 - op2;
    ALU_XOR: raw_res = op1 ^ op2;
    ALU_OR:  raw_res = op1 | op2;
    ALU_AND: raw_res = op1 & op2;
    ALU_MUL: begin
      /* Use MU. */
      if (mul_done) begin
        raw_res = mul_res;
        mul_ack = 1'b1;
      end else begin
        raw_res = '0;
        mul_en = mul_idle;
        mul_ack = 1'b0;
        freeze = 1'b1;
      end
    end
    ALU_DIV,
    ALU_REM: begin
      if (div_done) begin
        div_ack = 1'b1;
        raw_res = (alu_op == ALU_DIV) ? div_quo : div_rem;
      end else begin
        raw_res = '0;
        if (word_op) begin
          op1 = `SGNEXT(data1, 32, 64);
          op2 = `SGNEXT(data2, 32, 64);
        end
        div_en = div_idle;
        div_signed_op = 1'b1;
        div_ack = 1'b0;
        freeze = 1'b1;
      end
    end
    ALU_DIVU,
    ALU_REMU: begin
      if (div_done) begin
        raw_res = (alu_op == ALU_DIVU) ? div_quo : div_rem;
        div_ack = 1'b1;
      end else begin
        raw_res = '0;
        if (word_op) begin
          op1 = {32'b0, data1[31:0]};
          op2 = {32'b0, data2[31:0]};
        end
        div_en = div_idle;
        div_signed_op = 1'b0;
        div_ack = 1'b0;
        freeze = 1'b1;
      end
    end
    default: begin
      $fatal(1, "Unrecongnized alu operation: %d", alu_op);
      raw_res = 64'b0;
    end
  endcase
  /* Word Instruction Sign Extension */
  if (word_op) res = `SGNEXT(raw_res, 32, 64);
  else res = raw_res;
end
  
endmodule

`endif