`ifndef __LS_STAGE_SV
`define __LS_STAGE_SV

`ifdef VERILATOR
`include "include/common.sv"
`include "include/core.sv"
`endif

import common::*;
import core_pkg::*;

module ls_stage (
  input  ex_ls_t in,
  output ls_wb_t out,
  input  instr_state_t state_in,
  output instr_state_t state_out,
  /* Additional IO */
  output mmu_dreq_t dreq,
  input  mmu_dresp_t dresp,
  output logic stall
);

  ls_in_t ls_in;
  ls_out_t ls_out;
  exc_t final_exc;

  assign ls_in = (state_in.valid && !state_in.suppress) ? 
                 '{ls_addr: in.ls_addr, ls_data: in.ls_data, ls_op: in.ls_op} : LS_NOP;

  load_store_unit lsu_inst (
    .in(ls_in),
    .dreq(dreq),
    .dresp(dresp),
    .stall(stall),
    .out(ls_out)
  );

  always_comb begin
    final_exc = in.exc.present ? in.exc : ls_out.exc;
  end

  always_comb begin
    state_out = state_in;
    out = '{
      wb_data_rf:  final_exc.present ? '0 : (ls_out.lflag ? ls_out.ldata : in.wb_data_rf),
      wb_data_csr: final_exc.present ? '0 : in.wb_data_csr,
      wb_op:       final_exc.present ? NOP_WB_OP : in.wb_op,
      exc:         final_exc,
      exc_op:      final_exc.present ? NOP_EXC_OP : in.exc_op,
      pc:          in.pc,
      instr:       in.instr,
      skip:        final_exc.present ? 1'b0 : ls_out.skip,
      trap:        final_exc.present ? 1'b0 : in.trap
    };
  end

endmodule

`endif
