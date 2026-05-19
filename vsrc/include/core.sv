`ifndef CORE_SV
`define CORE_SV

`include "include/csr.sv"

package core_pkg;

`include "include/core/log.svh"
`include "include/core/isa.svh"

`include "include/core/preg.svh"

`include "include/core/rf.svh"
`include "include/core/csrf.svh"

`include "include/core/ifu.svh"

`include "include/core/idu.svh"

`include "include/core/dru.svh"
`include "include/core/alu.svh"
`include "include/core/mul.svh"
`include "include/core/div.svh"
`include "include/core/exu.svh"

`include "include/core/lsu.svh"

`include "include/core/wbu.svh"

`include "include/core/exc.svh"

`include "include/core/fwd.svh"
`include "include/core/bru.svh"
`include "include/core/mmu.svh"

endpackage

`endif
