`ifndef CORE_DRU_SVH
`define CORE_DRU_SVH

`ifdef VERILATOR
`include "include/common.sv"
`endif

typedef struct packed {
  logic use_imm;
  logic use_pc;
  logic use_csr;
} dr_op_t;

`endif
