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
  input alu_op_t op,
  /* Complex Calculations */
  output word_t op1, op2,
  output logic mul_en, mul_ack,
  input logic mul_idle, mul_done,
  input word_t mul_res,
  output logic div_en, div_ack,
  output logic div_signed_op,
  input logic div_idle, div_done,
  input word_t div_quo, div_rem,
  /* Output */
  output logic done,
  output logic except,
  output word_t res
);

always_comb begin: alu_logic
  if (op.wd) begin
    if (op.sgn) begin
      op1 = `SGNEXT(data1, 32, 64);
      op2 = `SGNEXT(data2, 32, 64);
    end else begin
      op1 = {32'b0, data1[31:0]};
      op2 = {32'b0, data2[31:0]};
    end
  end else begin
    op1 = data1;
    op2 = data2;
  end
  mul_en = 1'b0;
  mul_ack = 1'b0;
  div_en = 1'b0;
  div_signed_op = 1'b0;
  div_ack = 1'b0;
  done = 1'b1;
  except = 1'b0;
  /* ALU Execution */
  case (op.op)
    ARITH_SRC1: res = op1;
    ARITH_ADD:  res = op1 + op2;
    ARITH_SUB:  res = op1 - op2;
    ARITH_XOR:  res = op1 ^ op2;
    ARITH_OR:   res = op1 | op2;
    ARITH_AND:  res = op1 & op2;
    ARITH_ANDN: res = ~op1 & op2;
    ARITH_MUL: begin
      /* Use MU. */
      if (mul_done) begin
        res = mul_res;
        mul_ack = 1'b1;
        done = 1'b1;
      end else begin
        res = '0;
        mul_en = mul_idle;
        mul_ack = 1'b0;
        done = 1'b0;
      end
    end
    ARITH_DIV: begin
      if (div_done) begin
        res = div_quo;
        div_ack = 1'b1;
        done = 1'b1;
      end else begin
        res = '0;
        div_en = div_idle;
        div_signed_op = op.sgn;
        div_ack = 1'b0;
        done = 1'b0;
      end
    end
    ARITH_REM: begin
      if (div_done) begin
        res = div_rem;
        div_ack = 1'b1;
        done = 1'b1;
      end else begin
        res = '0;
        div_en = div_idle;
        div_signed_op = op.sgn;
        div_ack = 1'b0;
        done = 1'b0;
      end
    end
    ARITH_LT: begin
      if (op.sgn) res = {63'b0, $signed(op1) < $signed(op2)};
      else res = {63'b0, op1 < op2};
    end
    ARITH_SL: begin
      if (op.wd) res = op1 << op2[4:0];
      else res = op1 << op2[5:0];
    end
    ARITH_SR: begin
      if (op.sgn) begin
        if (op.wd) res = $signed(op1) >>> op2[4:0];
        else res = $signed(op1) >>> op2[5:0];
      end else begin
        if (op.wd) res = op1 >> op2[4:0];
        else res = op1 >> op2[5:0];
      end
    end
    default: begin
      except = 1'b1;
      res = 64'b0;
`ifndef SYNTHESIS
      $error("Unrecongnized alu operation: %d.", op.op);
`endif
    end
  endcase
  /* Word Instruction Sign Extension */
  if (op.wd) res = `SGNEXT(res, 32, 64);
  else res = res;
end

endmodule

`endif

