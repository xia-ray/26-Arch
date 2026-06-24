`ifndef CORE_CORE_FRONTEND_PKG_SV
`define CORE_CORE_FRONTEND_PKG_SV

`ifdef VERILATOR
`include "include/common.sv"
`include "include/core/core_common_pkg.sv"
`include "include/core/core_conf_pkg.sv"
`endif

package core_frontend_pkg;

  /* Fetch Packet */
  typedef struct packed {
    core_common_pkg::instr_word_t instr_word;
    common::addr_t pc;
    core_common_pkg::pred_info_t pred_info;
  } fetch_packet_t;

  /* Decode Packet */
  typedef struct packed {
    core_common_pkg::generic_instr_t generic_instr;
    core_common_pkg::creg_path_t reg_path;
    core_common_pkg::instr_word_t instr_word;
    common::addr_t pc;
  } decode_packet_t;

endpackage

`endif
