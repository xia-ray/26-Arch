`ifndef CORE_WBU_SVH
`define CORE_WBU_SVH

`ifdef VERILATOR
`include "include/common.sv"
`include "include/core/exc.svh"
`endif

import common::*;

typedef struct packed {
  logic wcsr;
  creg_addr_t rd;
  csr_addr_t csrd;
} wb_op_t;

typedef struct packed {
  word_t wb_data_rf, wb_data_csr;
  wb_op_t wb_op;
} wb_in_t;

typedef struct packed {
  logic wen;
  u8 wdest;
  word_t wdata;
  exc_t exc;
} wb_out_t;

`endif
