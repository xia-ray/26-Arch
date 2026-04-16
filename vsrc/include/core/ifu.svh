`ifndef CORE_IFU_SVH
`define CORE_IFU_SVH

`ifdef VERILATOR
`include "include/common.sv"
`include "include/core/isa.svh"
`include "include/core/exc.svh"
`endif

import common::*;

typedef struct packed {
  instr_t instr;
  addr_t pc;
  exc_t exc;
} if_out_t;

`endif
