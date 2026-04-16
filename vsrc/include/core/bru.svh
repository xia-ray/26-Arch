`ifndef CORE_BRU_SVH
`define CORE_BRU_SVH

`ifdef VERILATOR
`include "include/common.sv"
`endif

import common::*;

typedef enum u3 {
  BR_NONE,
  BR_JUMP,
  BR_BEQ,
  BR_BNE,
  BR_BLT,
  BR_BGE,
  BR_BLTU,
  BR_BGEU
} br_op_t;

typedef struct packed {
  addr_t dst;
  word_t rdata1, rdata2;
  br_op_t op;
} br_req_t;

`endif
