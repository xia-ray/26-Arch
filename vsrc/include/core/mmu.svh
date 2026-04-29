`ifndef CORE_MMU_SVH
`define CORE_MMU_SVH

`ifdef VERILATOR
`include "include/common.sv"
`include "include/core/isa.svh"
`include "include/core/exc.svh"
`include "include/core/csrf.svh"
`endif

import common::*;

typedef enum u2 {
  MEM_INSTR,
  MEM_LOAD,
  MEM_STORE
} mem_usage_t;

/* Instruction Frontend Interface */
typedef struct packed {
  logic valid;
  addr_t vaddr;
} mmu_ireq_t;

typedef struct packed {
  instr_t instr;
  logic done;
  exc_t exc;
} mmu_iresp_t;

/* Data Frontend Interface */
typedef struct packed {
  logic valid;
  addr_t vaddr;
  word_t data;
  msize_t size;
  strobe_t strobe; // set to 0 for read
} mmu_dreq_t;

typedef struct packed {
  word_t data;
  logic done;
  exc_t exc;
} mmu_dresp_t;

typedef struct packed {
  logic r, w, x, u, a, d;
} pte_perm_t;

/* TLB Interface */
typedef enum u2 {
  TLBE_EMPTY   = 2'b00,
  TLBE_LEVEL0  = 2'b01,
  TLBE_LEVEL1  = 2'b10,
  TLBE_LEVEL2  = 2'b11
} tlb_state_t;
typedef struct packed {
  tlb_state_t state;
  logic [26:0] vpn;
  logic [43:0] ppn;
  pte_perm_t perm;
} tlb_entry_t;

typedef struct packed {
  logic[26:0] vpn;
} tlb_rbus_req_t;
typedef struct packed {
  logic[43:0] ppn;
  pte_perm_t perm;
  tlb_state_t state;
} tlb_rbus_resp_t;
typedef struct packed {
  tlb_state_t state;
  logic[26:0] vpn;
  logic[43:0] ppn;
  pte_perm_t perm;
} tlb_wbus_t;

typedef struct packed {
  addr_t vaddr;
  logic valid;
} tlb_rbus_t;

/* Backend Helper Interfaces */
typedef struct packed {
  logic valid;
  addr_t vaddr;
  mem_usage_t usage;
} ptw_req_t;

typedef struct packed {
  addr_t paddr;
  pte_perm_t perm;
  tlb_state_t state;
  logic done;
  exc_t exc;
} ptw_resp_t;

typedef struct packed {
  logic valid;
  addr_t addr;
  word_t data;
  msize_t size;
  strobe_t strobe;
} pmem_req_t;

typedef struct packed {
  logic done;
  exc_t exc;
  word_t data;
} pmem_resp_t;

`endif
