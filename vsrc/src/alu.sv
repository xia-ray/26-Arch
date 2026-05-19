`ifndef __ALU_SV
`define __ALU_SV

`ifdef verilator
`include "include/common.sv"
`include "include/core.sv"
`endif

import common::*;
import core_pkg::*;

module alu (
  input alu_in_t in,
  output alu_out_t out,
  /* MUL */
  output mul_req_t mul_req,
  input mul_resp_t mul_resp,
  /* DIV */
  output div_req_t div_req,
  input div_resp_t div_resp
);

word_t op1, op2;

always_comb begin: alu_logic
  if (in.op.wd) begin
    if (in.op.sgn) begin
      op1 = `SGNEXT(in.data1, 32, 64);
      op2 = `SGNEXT(in.data2, 32, 64);
    end else begin
      op1 = {32'b0, in.data1[31:0]};
      op2 = {32'b0, in.data2[31:0]};
    end
  end else begin
    op1 = in.data1;
    op2 = in.data2;
  end

  mul_req.op1 = op1;
  mul_req.op2 = op2;
  mul_req.en = 1'b0;
  mul_req.ack = 1'b0;

  div_req.op1 = op1;
  div_req.op2 = op2;
  div_req.en = 1'b0;
  div_req.signed_op = 1'b0;
  div_req.ack = 1'b0;

  out.done = 1'b1;
  /* ALU Execution */
  case (in.op.op)
    ARITH_SRC1: out.res = op1;
    ARITH_ADD:  out.res = op1 + op2;
    ARITH_SUB:  out.res = op1 - op2;
    ARITH_XOR:  out.res = op1 ^ op2;
    ARITH_OR:   out.res = op1 | op2;
    ARITH_AND:  out.res = op1 & op2;
    ARITH_ANDN: out.res = ~op1 & op2;
    ARITH_MUL: begin
      /* Use MU. */
      if (mul_resp.done) begin
        out.res = mul_resp.res;
        mul_req.ack = 1'b1;
        out.done = 1'b1;
      end else begin
        out.res = '0;
        mul_req.en = mul_resp.idle;
        mul_req.ack = 1'b0;
        out.done = 1'b0;
      end
    end
    ARITH_DIV: begin
      if (div_resp.done) begin
        out.res = div_resp.quo;
        div_req.ack = 1'b1;
        out.done = 1'b1;
      end else begin
        out.res = '0;
        div_req.en = div_resp.idle;
        div_req.signed_op = in.op.sgn;
        div_req.ack = 1'b0;
        out.done = 1'b0;
      end
    end
    ARITH_REM: begin
      if (div_resp.done) begin
        out.res = div_resp.rem;
        div_req.ack = 1'b1;
        out.done = 1'b1;
      end else begin
        out.res = '0;
        div_req.en = div_resp.idle;
        div_req.signed_op = in.op.sgn;
        div_req.ack = 1'b0;
        out.done = 1'b0;
      end
    end
    ARITH_LT: begin
      if (in.op.sgn) out.res = {63'b0, $signed(op1) < $signed(op2)};
      else out.res = {63'b0, op1 < op2};
    end
    ARITH_SL: begin
      if (in.op.wd) out.res = op1 << op2[4:0];
      else out.res = op1 << op2[5:0];
    end
    ARITH_SR: begin
      if (in.op.sgn) begin
        if (in.op.wd) out.res = $signed(op1) >>> op2[4:0];
        else out.res = $signed(op1) >>> op2[5:0];
      end else begin
        if (in.op.wd) out.res = op1 >> op2[4:0];
        else out.res = op1 >> op2[5:0];
      end
    end
    default: begin
      out.res = 64'b0;
`ifndef SYNTHESIS
      $error(1, "Unrecongnized alu operation: %b.", in.op.op);
`endif
    end
  endcase
  /* Word Instruction Sign Extension */
  if (in.op.wd) out.res = `SGNEXT(out.res, 32, 64);
  else out.res = out.res;
end

endmodule

`endif
