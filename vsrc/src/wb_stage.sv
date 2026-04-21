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

  assign wb_in = (state_in.valid && !state_in.suppress) ? 
                 '{wb_data_rf: in.wb_data_rf, wb_data_csr: in.wb_data_csr, wb_op: in.wb_op} : WB_NOP;

  write_back_unit wbu_inst (
    .in(wb_in),
    .rwbus_req(rwbus_req),
    .csrwbus_req(csrwbus_req),
    .out(wb_out)
  );

  always_comb begin
    state_out = state_in;
    out = '{
      exc:   in.exc,
      exc_op:in.exc_op,
      pc:    in.pc,
      instr: in.instr,
      wen:   wb_out.wen,
      wdest: wb_out.wdest,
      wdata: wb_out.wdata,
      skip:  in.skip,
      trap:  in.trap
    };
  end

endmodule

`endif
