`ifndef __WRITE_BACK_UNIT_SV
`define __WRITE_BACK_UNIT_SV

`ifdef VERILATOR
`include "include/common.sv"
`include "include/impl_common.sv"
`endif

import common::*;

/**
 * Module responsible for writing back the result from the EXU to registers.
 */
module write_back_unit (
  /* Input */
  input wb_req_t req,
  /* Register File Controls */
  output rwbus_req_t rwbus_req,
  /* Output */
  wb_resp_t res
);

always_comb begin : reg_file_driver
  rwbus_req = '0;
  if (req.en) begin
    rwbus_req.en = 1'b1;
    rwbus_req.data = req.data;
    rwbus_req.addr = req.reg_dst;
  end
end

always_comb begin: output_driver
  res.valid = req.pc != 64'b0;
  res.wdata = req.data;
  res.wen = req.en;
  res.wdest = req.reg_dst;
  res.instr = req.instr;
  res.pc = req.pc;
  res.instr_fmt = req.instr_fmt;
end

endmodule

`endif

