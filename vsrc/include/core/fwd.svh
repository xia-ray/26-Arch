`ifndef CORE_FWD_SVH
`define CORE_FWD_SVH

`ifdef VERILATOR
`include "include/common.sv"
`endif

import common::*;

typedef struct packed {
  logic overwrite;
  word_t data;
} fwd_t;

`endif
