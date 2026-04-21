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
typedef enum logic {
  RET_M,
  RET_S
} ret_t;

typedef struct packed {
  logic ret;
  ret_t ret_type;
} exc_op_t;

parameter exc_op_t NOP_EXC_OP = '{
  ret:      1'b0,
  ret_type: RET_M
};

`endif
