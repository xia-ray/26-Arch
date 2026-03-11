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
  input wb_req_t req,
  /* Register File Controls */
  output rwbus_req_t rwbus_req
);

always_comb begin : reg_file_driver
  rwbus_req = '0;
  if (req.en) begin
    rwbus_req.en = 1'b1;
    rwbus_req.data = req.data;
    rwbus_req.addr = req.reg_dst;
  end
end

endmodule

`endif

