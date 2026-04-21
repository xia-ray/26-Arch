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

parameter wb_op_t NOP_WB_OP = '{
  wcsr: 1'b0,
  rd:   5'b0,
  csrd: 12'b0
};

typedef struct packed {
  word_t wb_data_rf, wb_data_csr;
  wb_op_t wb_op;
} wb_in_t;

parameter wb_in_t WB_NOP = '{
  wb_data_rf:  '0,
  wb_data_csr: '0,
  wb_op:       NOP_WB_OP
};

typedef struct packed {
  logic wen;
  u8 wdest;
  word_t wdata;
  exc_t exc;
} wb_out_t;

`endif
