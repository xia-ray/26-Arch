`ifndef __LOAD_STORE_UNIT_SV
`define __LOAD_STORE_UNIT_SV

`ifdef VERILATOR
`include "include/common.sv"
`include "include/impl_common.sv"
`endif

import common::*;

module load_store_unit (
  /* From EXU */
  input ls_req_t req,
  /* From DBus */
  output dbus_req_t  dreq,
  input  dbus_resp_t dresp,
  /* Output */
  output ls_res_t res,
  /* Whether the load / store has finished. */
  output logic idle
);

always_comb begin : dbus_driver
  /* Drive the dbus. */
  dreq = '0;
  dreq.valid = req.ram_r | req.ram_w;
  if (dreq.valid) begin
    idle = 1'b0;
    $fatal(1, "Store / load instructions are not supported.");
  end else idle = 1'b1;
end

always_comb begin : res_driver
  /* Register DataFlow */
  res.en = req.to_reg;
  res.data  = req.data;
  res.reg_dst = req.reg_addr;
  /* MetaData */
  res.pc = req.pc;
  res.instr = req.instr;
  res.instr_fmt = req.instr_fmt;
end

endmodule

`endif
