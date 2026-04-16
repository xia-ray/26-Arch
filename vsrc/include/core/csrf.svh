`ifndef CORE_CSRF_SVH
`define CORE_CSRF_SVH

`ifdef VERILATOR
`include "include/common.sv"
`endif

import common::*;

/* CSR File Bus */
typedef struct packed {
  csr_addr_t addr;
} csr_rbus_req_t;
typedef struct packed {
  word_t data;
} csr_rbus_resp_t;
typedef struct packed {
  logic en;
  word_t data;
  csr_addr_t addr;
} csr_wbus_req_t;
typedef struct packed {
  word_t mtvec, mepc, mstatus, mie, mip;
} csr_trap_rbus_t;
typedef struct packed {
  addr_t pc;
  word_t cause;
  word_t tval;
  logic wen;
} csr_trap_wbus_t;

`endif
