`ifndef CORE_CORE_FRONTEND_PKG_SV
`define CORE_CORE_FRONTEND_PKG_SV

`include "include/common.sv"
`include "include/core/core_common_pkg.sv"

package core_frontend_pkg;

  /* Fetch Packet */
  typedef struct packed {
    core_common_pkg::instr_word_t instr_word;
    common::addr_t pc;
    core_common_pkg::br_pred_info_t pred_info;
  } fetch_packet_t;

  /* Decode Packet */
  typedef struct packed {
    core_common_pkg::generic_instr_t generic_instr;
    core_common_pkg::creg_path_t reg_path;
    core_common_pkg::instr_word_t instr_word;
    common::addr_t pc;
  } decode_packet_t;

  typedef struct packed {
    common::addr_t pc;
    core_common_pkg::br_pred_info_t pred_info;
  } pc_packet_t;

  typedef struct packed {
    common::addr_t pc;
    logic ctrl;
    core_common_pkg::br_packet_t ctrl_data;
  } br_pred_req_t;

  typedef struct packed {
    pc_packet_t pc_packet;
    common::addr_t next_pc;
  } br_pred_resp_t;

endpackage
;

`endif
