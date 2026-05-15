`ifndef __WB_STAGE_SV
`define __WB_STAGE_SV

`ifdef VERILATOR
`include "include/common.sv"
`include "include/core.sv"
`endif

import common::*;
import core_pkg::*;

module wb_stage (
  input  ls_wb_t in,
  output wb_cmt_t out,
  input  instr_state_t state_in,
  output instr_state_t state_out,
  /* Additional IO */
  output rwbus_req_t rwbus_req,
  output csr_wbus_req_t csrwbus_req
);

  wb_in_t wb_in;
  wb_out_t wb_out;

  always_comb begin
    wb_in = WB_NOP;
    if (state_in.valid && !state_in.suppress) begin
      wb_in.wb_data_rf = in.wb_data_rf;
      wb_in.wb_data_csr = in.wb_data_csr;
      wb_in.wb_op = in.wb_op;
    end
  end

  write_back_unit wbu_inst (
    .in(wb_in),
    .rwbus_req(rwbus_req),
    .csrwbus_req(csrwbus_req),
    .out(wb_out)
  );

  always_comb begin
    state_out = state_in;
    out = WBDEFAULT;
    out.exc = in.exc;
    out.exc_op = in.exc_op;
    out.pc = in.pc;
    out.instr = in.instr;
    out.wen = wb_out.wen;
    out.wdest = wb_out.wdest;
    out.wdata = wb_out.wdata;
    out.skip = in.skip;
    out.trap = in.trap;
  end

endmodule

`endif
