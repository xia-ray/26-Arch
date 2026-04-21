`ifndef CORE_IDU_SVH
`define CORE_IDU_SVH

`ifdef VERILATOR
`include "include/common.sv"
`include "include/core/isa.svh"
`include "include/core/exu.svh"
`include "include/core/lsu.svh"
`include "include/core/wbu.svh"
`endif

import common::*;

typedef struct packed {
  instr_t instr;
  addr_t pc;
} id_in_t;

parameter id_in_t ID_NOP = '{
  instr: NOP,
  pc:    '0
};

typedef struct packed {
  creg_addr_t rs1;
  csr_addr_t rs2;
  word_t imm;

  ex_op_t ex_op;

  ls_op_t ls_op;

  wb_op_t wb_op;

  exc_t exc;
  exc_op_t exc_op;

  logic trap;
} id_out_t;

`endif
