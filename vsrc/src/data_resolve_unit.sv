`ifndef __DATA_RESOLVE_UNIT_SV
`define __DATA_RESOLVE_UNIT_SV

`ifdef VERILATOR
`include "include/common.sv"
`include "include/core_common.sv"
`endif

import common::*;
import core_common::*;

module data_resolve_unit(
  /* From Register File */
  input creg_addr_t rs1, rs2,
  /* From Immediate */
  input word_t imm,
  /* Register File Read Bus */
  output rrbus_req_t rbus_req,
  input rrbus_resp_t rbus_resp,
  /* Forwarding */
  input fwd_t fwd_ls, fwd_wb,
  /* Output */
  output word_t data1, data2
);

word_t rdata1, rdata2;
always_comb begin: rbus_driver
  rbus_req.addr1 = rs1;
  rbus_req.addr2 = rs2;
  rdata1 = rbus_resp.data1;
  rdata2 = rbus_resp.data2;
end

always_comb begin: resolve_logic
  data1 = rdata1;
  if (fwd_wb.rs == rs1 && rs1 != 0) data1 = fwd_wb.data;
  if (fwd_ls.rs == rs1 && rs1 != 0) data1 = fwd_ls.data;
  if (rs2 == '0) data2 = imm;
  else begin
    data2 = rdata2;
    if (fwd_wb.rs == rs2 && rs2 != 0) data2 = fwd_wb.data;
    if (fwd_ls.rs == rs2 && rs2 != 0) data2 = fwd_ls.data;
  end
end

endmodule

`endif