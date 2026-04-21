`ifndef __EX_STAGE_SV
`define __EX_STAGE_SV

`ifdef VERILATOR
`include "include/common.sv"
`include "include/core.sv"
`endif

import common::*;
import core_pkg::*;

module ex_stage (
  input  id_ex_t in,
  output ex_ls_t out,
  input  instr_state_t state_in,
  output instr_state_t state_out,
  /* Additional IO */
  input  logic clk, reset,
  output rrbus_req_t rbus_req,
  input  rrbus_resp_t rbus_resp,
  output csr_rbus_req_t csrbus_req,
  input  csr_rbus_resp_t csrbus_resp,
  input  fwd_t fwd1, fwd2,
  output logic stall,
  output br_req_t br_req
);

  ex_in_t ex_in;
  ex_out_t ex_out;

  assign ex_in = (state_in.valid && !state_in.suppress) ? 
                 '{rs1: in.rs1, rs2: in.rs2, imm: in.imm, pc: in.pc, ex_op: in.ex_op} : EX_NOP;

  execution_unit exu_inst (
    .clk(clk),
    .rst(reset),
    .in(ex_in),
    .rbus_req(rbus_req),
    .rbus_resp(rbus_resp),
    .csrbus_req(csrbus_req),
    .csrbus_resp(csrbus_resp),
    .fwd1(fwd1),
    .fwd2(fwd2),
    .stall(stall),
    .br_req(br_req),
    .out(ex_out)
  );

  always_comb begin
    state_out = state_in;
    out = '{
      ls_addr:     ex_out.ls_addr,
      ls_data:     ex_out.ls_data,
      ls_op:       in.ls_op,
      wb_data_rf:  ex_out.wb_data_rf,
      wb_data_csr: ex_out.wb_data_csr,
      wb_op:       in.wb_op,
      exc:         in.exc.present ? in.exc : ex_out.exc,
      exc_op:      in.exc_op,
      pc:          in.pc,
      instr:       in.instr,
      trap:        in.trap
    };
  end

endmodule

`endif
