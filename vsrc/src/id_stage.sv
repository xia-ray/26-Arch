`ifndef __ID_STAGE_SV
`define __ID_STAGE_SV

`ifdef VERILATOR
`include "include/common.sv"
`include "include/core.sv"
`endif

import common::*;
import core_pkg::*;

module id_stage (
  input  if_id_t in,
  output id_ex_t out,
  input  instr_state_t state_in,
  output instr_state_t state_out,
  /* Additional IO */
  input  priv_t priv
);

  id_in_t id_in;
  id_out_t id_out;

  /* Decide whether to activate internal module */
  assign id_in = (state_in.valid && !state_in.suppress) ? 
                 '{pc: in.pc, instr: in.instr} : ID_NOP;

  instr_decode_unit idu_inst (
    .in(id_in),
    .priv(priv),
    .out(id_out)
  );

  always_comb begin
    state_out = state_in;
    out = '{
      rs1:    id_out.rs1,
      rs2:    id_out.rs2,
      imm:    id_out.imm,
      pc:     in.pc,
      ex_op:  id_out.ex_op,
      ls_op:  id_out.ls_op,
      wb_op:  id_out.wb_op,
      exc:    in.exc.present ? in.exc : id_out.exc,
      exc_op: id_out.exc_op,
      instr:  in.instr,
      trap:   id_out.trap
    };
  end

endmodule

`endif
