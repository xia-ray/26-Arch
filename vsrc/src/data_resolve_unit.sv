`ifndef __DATA_RESOLVE_UNIT_SV
`define __DATA_RESOLVE_UNIT_SV

`ifdef VERILATOR
`include "include/common.sv"
`include "include/core.sv"
`endif

import common::*;
import core_pkg::*;

module data_resolve_unit(
  /* Input */
  input creg_addr_t rs1,
  input csr_addr_t rs2,
  input word_t pc,
  input word_t imm,
  input dr_op_t dr_op,
  /* Register File Read Bus */
  output rrbus_req_t rbus_req,
  input rrbus_resp_t rbus_resp,
  /* CSR File Read Bus */
  output csr_rbus_req_t csrbus_req,
  input csr_rbus_resp_t csrbus_resp,
  /* Forwarding */
  input fwd_t fwd1, fwd2,
  /* Output */
  output word_t data1, data2,
  output word_t rdata1, rdata2, csrdata
);

word_t rbus_data1, rbus_data2;
always_comb begin: rbus_driver
  rbus_req.addr1 = rs1;
  rbus_req.addr2 = rs2[4:0];
  rbus_data1 = rbus_resp.data1;
  rbus_data2 = rbus_resp.data2;
end

always_comb begin: csrbus_driver
  csrbus_req.addr = rs2;
  csrdata = csrbus_resp.data;
end

always_comb begin: fwd_logic
  if (fwd1.overwrite) rdata1 = fwd1.data;
  else rdata1 = rbus_data1;

  if (fwd2.overwrite) rdata2 = fwd2.data;
  else rdata2 = rbus_data2;
end

always_comb begin: resolve_logic
  if (!dr_op.use_csr) begin
    data1 = dr_op.use_pc ? pc : rdata1;
    data2 = dr_op.use_imm ? imm : rdata2;
  end else begin
    data1 = dr_op.use_imm ? imm : rdata1;
    data2 = csrdata;
  end
end

endmodule

`endif