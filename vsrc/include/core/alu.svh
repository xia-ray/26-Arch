`ifndef CORE_ALU_SVH
`define CORE_ALU_SVH

`ifdef VERILATOR
`include "include/common.sv"
`include "include/core/mul.svh"
`include "include/core/div.svh"
`endif

import common::*;

typedef enum u4 {
  ARITH_SRC1, // pass operand1
  ARITH_ADD,
  ARITH_SUB,
  ARITH_XOR,
  ARITH_OR,
  ARITH_AND,
  ARITH_ANDN,
  ARITH_MUL,
  ARITH_DIV,
  ARITH_REM,
  ARITH_LT,
  ARITH_SL,
  ARITH_SR
} arith_op_t;

typedef struct packed {
  arith_op_t op;
  logic wd, sgn;
} alu_op_t;

typedef struct packed {
  word_t data1, data2;
  alu_op_t op;
} alu_in_t;

typedef struct packed {
  word_t res;
  logic done;
} alu_out_t;

`endif
