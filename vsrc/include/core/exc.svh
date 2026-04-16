`ifndef CORE_EXC_SVH
`define CORE_EXC_SVH

`ifdef VERILATOR
`include "include/common.sv"
`endif

import common::*;

/**
 * Exception Data
 */
typedef struct packed {
  logic present;
  word_t cause;
  word_t val;
} exc_t;

/**
 * Exception Operation
 */
typedef struct packed {
  logic ret;
} exc_op_t;

`endif
