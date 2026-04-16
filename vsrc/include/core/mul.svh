`ifndef CORE_MUL_SVH
`define CORE_MUL_SVH

`ifdef VERILATOR
`include "include/common.sv"
`endif

import common::*;

typedef struct packed {
  logic en, ack;
  word_t op1, op2;
} mul_req_t;

typedef struct packed {
  logic idle, done;
  word_t res;
} mul_resp_t;

`endif
