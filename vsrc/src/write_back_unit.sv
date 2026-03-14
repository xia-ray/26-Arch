`ifndef __WRITE_BACK_UNIT_SV
`define __WRITE_BACK_UNIT_SV

`ifdef VERILATOR
`include "include/common.sv"
`include "include/core_common.sv"
`endif

import common::*;
import core_common::*;

/**
 * Module responsible for writing back the result from the EXU to registers.
 */
module write_back_unit (
  /* Input */
  input wb_in_t in,
  /* Register File Controls */
  output rwbus_req_t rwbus_req,
  /* Output */
  output wb_out_t out,
  output logic except
);

always_comb begin : reg_file_driver
  rwbus_req = '0;
  if (in.wreg) begin
    rwbus_req.en = in.wreg;
    rwbus_req.data = in.data;
    rwbus_req.addr = in.rd;
  end
end

always_comb begin: output_driver
  out.instr = in.instr;
  out.pc = in.pc;
  out.trap = in.trap;
  out.wen = in.wen;
  out.wdest = in.wdest;
  out.wdata = in.wdata;
  
  except = 1'b0;
end

endmodule

`endif

