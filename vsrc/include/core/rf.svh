`ifndef CORE_RF_SVH
`define CORE_RF_SVH

`ifdef VERILATOR
`include "include/common.sv"
`endif

import common::*;

typedef struct packed {
  creg_addr_t addr1, addr2;
} rrbus_req_t;
typedef struct packed {
  word_t data1, data2;
} rrbus_resp_t;
typedef struct packed {
  logic en;
  word_t data;
  creg_addr_t addr;
} rwbus_req_t;

`endif
