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
  always_comb begin
    id_in = ID_NOP;
    if (state_in.valid && !state_in.suppress) begin
      id_in.pc = in.pc;
      id_in.instr = in.instr;
    end
  end

  instr_decode_unit idu_inst (
    .in(id_in),
    .priv(priv),
    .out(id_out)
  );

  always_comb begin
    state_out = state_in;
    out = IDDEFAULT;
    out.rs1 = id_out.rs1;
    out.rs2 = id_out.rs2;
    out.imm = id_out.imm;
    out.pc = in.pc;
    out.ex_op = id_out.ex_op;
    out.ls_op = id_out.ls_op;
    out.wb_op = id_out.wb_op;
    out.exc = in.exc.present ? in.exc : id_out.exc;
    out.exc_op = id_out.exc_op;
    out.instr = in.instr;
    out.trap = id_out.trap;
  end

endmodule

`endif
