`ifndef __LOAD_STORE_UNIT_SV
`define __LOAD_STORE_UNIT_SV

`ifdef VERILATOR
`include "include/common.sv"
`include "include/core_common.sv"
`endif

import common::*;
import core_common::*;

/**
 * Does nothing for now.
 */
module load_store_unit (
  /* From EXU */
  input ls_in_t in,
  /* From DBus */
  output dbus_req_t  dreq,
  input  dbus_resp_t dresp,
  /* Output */
  output ls_out_t out,
  output logic except
);

always_comb begin : dbus_driver
  /* Drive the dbus. */
  dreq = '0;
  dreq.valid = in.wmem | in.lmem;
  if (dreq.valid) begin
    $fatal(1, "Store / load instructions are not supported.");
  end
end

always_comb begin : res_driver
  /* Pass from in. */
  out.data = in.data;
  out.wreg = in.wreg;
  out.rd = in.rd;
  out.pc = in.pc;
  out.instr = in.instr;
  out.trap = in.trap;
  out.wen = in.wen;
  out.wdest = in.wdest;
  out.wdata = in.wdata;

  except = 1'b0;
end

endmodule

`endif
