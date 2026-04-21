`ifndef CORE_EXU_SVH
`define CORE_EXU_SVH

`ifdef VERILATOR
`include "include/common.sv"
`include "include/core/alu.svh"
`include "include/core/bru.svh"
`include "include/core/dru.svh"
`include "include/core/exc.svh"
`endif

import common::*;

typedef struct packed {
  /* For Data Resolution */
  dr_op_t dr_op;
  alu_op_t alu_op;
  br_op_t br_op;
} ex_op_t;

parameter ex_op_t NOP_EX_OP = '{
  dr_op: '{
    use_imm: 1'b0,
    use_pc:  1'b0,
    use_csr: 1'b0
  },
  alu_op: '{
    op:  ARITH_ADD,
    wd:  1'b0,
    sgn: 1'b0
  },
  br_op: BR_NONE
};

typedef struct packed {
  /* Input */
  creg_addr_t rs1;
  csr_addr_t rs2; // rf / csrf
  word_t imm;
  addr_t pc;
  ex_op_t ex_op;
} ex_in_t;

parameter ex_in_t EX_NOP = '{
  rs1:   '0,
  rs2:   '0,
  imm:   '0,
  pc:    '0,
  ex_op: NOP_EX_OP
};

typedef struct packed {
  /* For LSU */
  addr_t ls_addr;
  word_t ls_data;
  /* For WBU */
  word_t wb_data_rf, wb_data_csr;
  /* For EXC */
  exc_t exc;
} ex_out_t;

`endif
