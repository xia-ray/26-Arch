`ifndef CORE_CSRF_SVH
`define CORE_CSRF_SVH

`ifdef VERILATOR
`include "include/common.sv"
`include "include/csr.sv"
`endif

import common::*;
import csr_pkg::*;

/* Software Read Bus */
typedef struct packed {
  csr_addr_t addr;
} csr_rbus_req_t;
typedef struct packed {
  word_t data;
} csr_rbus_resp_t;

/* Software Write Bus */
typedef struct packed {
  logic en;
  word_t data;
  csr_addr_t addr;
} csr_wbus_req_t;

/* Interruption Input */
typedef struct packed {
  logic trint;
  logic swint;
  logic exint;
} csr_in_t;

typedef struct packed {
  logic delegate;
  word_t cause;
} interrupt_sig_t;

/* Trap Bus */
typedef struct packed {
  word_t mtvec, mepc, mstatus, mie, mip;
  word_t stvec, sepc, sstatus, sie, sip;
  word_t medeleg, mideleg;
} csr_trap_rbus_t;
typedef struct packed {
  priv_t priv;
  addr_t pc;
  word_t cause;
  word_t tval;
  logic wen;
} csr_trap_wbus_t;

/* MMU Bus */
typedef struct packed {
  priv_t priv;
  satp_t satp;
  mstatus_t mstatus;
} csr_mmu_rbus_t;

/* Priviledge Mode */
typedef u2 priv_t;
parameter priv_t PRIV_U = 2'b00;
parameter priv_t PRIV_S = 2'b01;
parameter priv_t PRIV_M = 2'b11;

`endif
