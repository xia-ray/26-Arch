`ifndef CORE_CORE_FRONTEND_PKG_SV
`define CORE_CORE_FRONTEND_PKG_SV

`include "include/common.sv"
`include "include/core/core_common_pkg.sv"

package core_frontend_pkg;

  typedef struct packed {
    core_common_pkg::instr_word_t instr_word;
    common::addr_t pc;
  } fetch_packet_t;

endpackage
;

`endif
