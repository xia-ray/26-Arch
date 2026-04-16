`ifndef CORE_ISA_SVH
`define CORE_ISA_SVH

`ifdef VERILATOR
`include "include/common.sv"
`endif

import common::*;

typedef u32 instr_t;
parameter instr_t NOP = 32'h0000013;
typedef u12 csr_addr_t;

/**
 * Sign extend the input bits to the desired width.
 */
`define SGNEXT(bits, old_size, new_size) \
  { {(new_size - old_size){bits[old_size - 1]}}, bits[old_size - 1 : 0] }
/**
 * Get the absolute value of the input bits.
 */
`define ABS(bits) \
  ($signed(bits) < 0 ? -bits : bits)

`endif
