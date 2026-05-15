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

  always_comb begin
    ex_in = EX_NOP;
    if (state_in.valid && !state_in.suppress) begin
      ex_in.rs1 = in.rs1;
      ex_in.rs2 = in.rs2;
      ex_in.imm = in.imm;
      ex_in.pc = in.pc;
      ex_in.ex_op = in.ex_op;
    end
  end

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
    out = EXDEFAULT;
    out.ls_addr = ex_out.ls_addr;
    out.ls_data = ex_out.ls_data;
    out.ls_op = in.ls_op;
    out.wb_data_rf = ex_out.wb_data_rf;
    out.wb_data_csr = ex_out.wb_data_csr;
    out.wb_op = in.wb_op;
    out.exc = in.exc.present ? in.exc : ex_out.exc;
    out.exc_op = in.exc_op;
    out.pc = in.pc;
    out.instr = in.instr;
    out.trap = in.trap;
  end

endmodule

`endif
