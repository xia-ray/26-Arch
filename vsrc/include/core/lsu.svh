`ifndef CORE_LSU_SVH
`define CORE_LSU_SVH

`ifdef VERILATOR
`include "include/common.sv"
`include "include/core/exc.svh"
`endif

import common::*;

typedef enum u2 {
  LS_NONE = '0,
  LS_LOAD,
  LS_STORE
} ls_type_t;

typedef struct packed {
  ls_type_t ls_type;
  msize_t size;
  logic sgn;
} ls_op_t;

typedef struct packed {
  addr_t ls_addr;
  word_t ls_data;
  ls_op_t ls_op;
} ls_in_t;

typedef struct packed {
  logic skip;
  word_t ldata;
  logic lflag;
  exc_t exc;
} ls_out_t;

`endif
