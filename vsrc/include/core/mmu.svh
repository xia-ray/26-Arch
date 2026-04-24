`ifndef CORE_MMU_SVH
`define CORE_MMU_SVH

`ifdef VERILATOR
`include "include/common.sv"
`include "include/core/isa.svh"
`include "include/core/exc.svh"
`endif

import common::*;

typedef enum logic {
  MMU_SRC_INSTR,
  MMU_SRC_DATA
} mmu_src_t;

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

/* Shared MMU Transaction Interface */
typedef struct packed {
  logic valid;
  mmu_src_t src;
  addr_t vaddr;
  word_t data;
  msize_t size;
  strobe_t strobe;
} mmu_req_t;

typedef struct packed {
  logic done;
  mmu_src_t src;
  exc_t exc;
  instr_t instr;
  word_t data;
} mmu_resp_t;

/* Backend Helper Interfaces */
typedef struct packed {
  logic valid;
  addr_t vaddr;
} ptw_req_t;

typedef struct packed {
  logic done;
  exc_t exc;
  addr_t paddr;
} ptw_resp_t;

typedef struct packed {
  logic valid;
  mmu_src_t src;
  addr_t addr;
  word_t data;
  msize_t size;
  strobe_t strobe;
} pmem_req_t;

typedef struct packed {
  logic done;
  mmu_src_t src;
  exc_t exc;
  instr_t instr;
  word_t data;
} pmem_resp_t;

`endif
