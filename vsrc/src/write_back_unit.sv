`ifndef __WRITE_BACK_UNIT_SV
`define __WRITE_BACK_UNIT_SV

`ifdef VERILATOR
`include "include/common.sv"
`include "include/core.sv"
`endif

import common::*;
import core_pkg::*;

/**
 * Module responsible for writing back the result from the EXU to registers.
 */
module write_back_unit (
  /* Input */
  input wb_in_t in,
  /* Register File Controls */
  output rwbus_req_t rwbus_req,
  output csr_wbus_req_t csrwbus_req,
  /* Output */
  output wb_out_t out
);

always_comb begin: reg_file_driver
  rwbus_req = '0;
  rwbus_req.en = in.wb_op.rd != '0;
  rwbus_req.data = in.wb_data_rf;
  rwbus_req.addr = in.wb_op.rd;
end

always_comb begin: csr_file_driver
  csrwbus_req.en = in.wb_op.wcsr;
  csrwbus_req.data = in.wb_data_csr;
  csrwbus_req.addr = in.wb_op.csrd;
end

always_comb begin: output_driver
  out.wen = in.wb_op.rd != '0;
  out.wdest = {3'b0, in.wb_op.rd};
  out.wdata = in.wb_data_rf;
  out.exc = '0;
end

endmodule

`endif

