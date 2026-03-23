`ifndef __DATA_RESOLVE_UNIT_SV
`define __DATA_RESOLVE_UNIT_SV

`ifdef VERILATOR
`include "include/common.sv"
`include "include/core_common.sv"
`endif

import common::*;
import core_common::*;

module data_resolve_unit(
  /* Input */
  input creg_addr_t rs1, rs2,
  input word_t pc,
  input word_t imm,
  input logic use_pc,
  input logic use_imm,
  /* Register File Read Bus */
  output rrbus_req_t rbus_req,
  input rrbus_resp_t rbus_resp,
  /* Forwarding */
  input fwd_t fwd1, fwd2,
  /* Output */
  output word_t data1, data2,
  output word_t rdata1, rdata2
);

word_t rbus_data1, rbus_data2;
always_comb begin: rbus_driver
  rbus_req.addr1 = rs1;
  rbus_req.addr2 = rs2;
  rbus_data1 = rbus_resp.data1;
  rbus_data2 = rbus_resp.data2;
end

always_comb begin: fwd_logic
  if (fwd1.overwrite) rdata1 = fwd1.data;
  else rdata1 = rbus_data1;

  if (fwd2.overwrite) rdata2 = fwd2.data;
  else rdata2 = rbus_data2;
end

always_comb begin: resolve_logic
  data1 = use_pc ? pc : rdata1;
  data2 = use_imm ? imm : rdata2;
end

endmodule

`endif