`ifndef CORE_DIV_SVH
`define CORE_DIV_SVH

`ifdef VERILATOR
`include "include/common.sv"
`endif

import common::*;

typedef struct packed {
  logic en, ack;
  logic signed_op;
  word_t op1, op2;
} div_req_t;

typedef struct packed {
  logic idle, done;
  word_t quo, rem;
} div_resp_t;

`endif
