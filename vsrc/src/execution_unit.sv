`ifndef __EXECUTION_UNIT_SV
`define __EXECUTION_UNIT_SV

`ifdef VERILATOR
`include "include/common.sv"
`include "include/impl_common.sv"
`endif

import common::*;

module execution_unit (
  /* Input */
  input ex_req_t req,
  /* Forwarding */
  input forward_flag_t forward_1,
  input forward_flag_t forward_2,
  input word_t ls_fwd_data,
  input word_t wb_fwd_data,
  /* Branch */
  output logic take_branch,
  output word_t branch_addr,
  /* Outputs */
  output ex_res_t res,
  output logic except
);

word_t rs1, rs2;
word_t op1, op2;
word_t alu_res;
always_comb begin : execute
  /* Forwarding */
  case(forward_1)
    FORWARD_MEM: rs1 = ls_fwd_data;
    FORWARD_WB: rs1 = wb_fwd_data;
    FORWARD_NONE: rs1 = req.rs1;
    default: begin
      $fatal(1, "Unrecongnized forwarding flag: %d", forward_1);
      rs1 = 64'b0;
    end
  endcase
  case(forward_2)
    FORWARD_MEM: rs2 = ls_fwd_data;
    FORWARD_WB: rs2 = wb_fwd_data;
    FORWARD_NONE: rs2 = req.rs2;
    default: begin
      $fatal(1, "Unrecongnized forwarding flag: %d", forward_2);
      rs2 = 64'b0;
    end
  endcase
  /* Operand Selection */
  op1 = req.op1_pc ? req.pc : rs1;
  op2 = req.op2_imm ? req.imm : rs2;
  /* ALU Execution */
  case (req.alu_op)
    ALU_ADD: alu_res = op1 + op2;
    ALU_SUB: alu_res = op1 - op2;
    ALU_XOR: alu_res = op1 ^ op2;
    ALU_OR:  alu_res = op1 | op2;
    ALU_AND: alu_res = op1 & op2;
    ALU_MUL: alu_res = 64'b0;
    ALU_DIV: alu_res = 64'b0;
    ALU_NONE: alu_res = 64'b0;
    ALU_ERROR, default: begin
      $fatal(1, "Unrecongnized alu operation: %d", req.alu_op);
      alu_res = 64'b0;
    end
  endcase
  /* Word Instruction Sign Extension */
  if (req.word) alu_res = `SGNEXT(alu_res, 32, 64);
  /* Output */
  branch_addr = 64'b0;
  take_branch = 1'b0;
  res = '0;
  res.data = alu_res[63:0];
  res.pc = req.pc;
  res.instr = req.instr;
  res.instr_fmt = req.instr_fmt;
  case(req.instr_fmt)
    INSTR_S: begin
      $fatal(1, "Store instruction not supported.");
    end
    INSTR_B: begin
      $fatal(1, "Branch instruction not supported.");
    end
    INSTR_R, INSTR_I: begin
      res.to_reg = 1'b1;
      res.reg_addr = req.rd_addr;
    end
    INSTR_U: begin
      $fatal(1, "Upper immediate instruction not supported.");
    end
    INSTR_J: begin
      $fatal(1, "Jump immediate instruction not supported.");
    end
    INSTR_TRAP: begin
    end
    default:
      $fatal(1, "Invalid instruction format: %d", req.instr_fmt);
  endcase
end


endmodule

`endif
