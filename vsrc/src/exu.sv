`ifndef __EXECUTION_UNIT_SV
`define __EXECUTION_UNIT_SV

`ifdef verilator
`include "include/common.sv"
`include "include/core.sv"
`endif

import common::*;
import core_pkg::*;

module execution_unit (
  /* Synchronized Signal */
  input logic clk, rst,
  /* Input */
  input ex_in_t in,
  /* Register File Read */
  output rrbus_req_t rbus_req,
  input rrbus_resp_t rbus_resp,
  /* CSR File Read */
  output csr_rbus_req_t csrbus_req,
  input csr_rbus_resp_t csrbus_resp,
  /* Forwarding */
  input fwd_t fwd1, fwd2,
  /* Stall */
  output logic stall,
  /* Branch */
  output br_req_t br_req,
  /* Outputs */
  output ex_out_t out
);

word_t data1, data2;
word_t rdata1, rdata2, csrdata;
data_resolve_unit dru_inst(
  .rs1(in.rs1),
  .rs2(in.rs2),
  .pc(in.pc),
  .imm(in.imm),
  .dr_op(in.ex_op.dr_op),
  .rbus_req(rbus_req),
  .rbus_resp(rbus_resp),
  .csrbus_req(csrbus_req),
  .csrbus_resp(csrbus_resp),
  .fwd1(fwd1),
  .fwd2(fwd2),
  .data1(data1),
  .data2(data2),
  .rdata1(rdata1),
  .rdata2(rdata2),
  .csrdata(csrdata)
);

mul_req_t mul_req;
mul_resp_t mul_resp;
div_req_t div_req;
div_resp_t div_resp;
alu_in_t alu_in;
alu_out_t alu_out;

always_comb begin
  alu_in.data1 = data1;
  alu_in.data2 = data2;
  alu_in.op = in.ex_op.alu_op;
end

alu alu_inst(
  .in(alu_in),
  .out(alu_out),
  .mul_req(mul_req),
  .mul_resp(mul_resp),
  .div_req(div_req),
  .div_resp(div_resp)
);

multiplication_unit mul_inst(
  .clk(clk),
  .rst(rst),
  .req(mul_req),
  .resp(mul_resp)
);

division_unit div_inst(
  .clk(clk),
  .rst(rst),
  .req(div_req),
  .resp(div_resp)
);

always_comb begin : branch_request_driver
  br_req.dst = alu_out.res & ~1;
  br_req.rdata1 = rdata1;
  br_req.rdata2 = rdata2;
  br_req.op = in.ex_op.br_op;
end

always_comb begin : output_driver
  stall = !alu_out.done;
  out.exc = '0;
  
  /* Results */
  out.ls_addr = alu_out.res;
  out.wb_data_rf = in.ex_op.dr_op.use_csr ? csrdata : alu_out.res;
  out.wb_data_csr = alu_out.res;
  out.ls_data = rdata2;
  
  if (in.ex_op.br_op == BR_JUMP)
    out.wb_data_rf = in.pc + 4;
end

endmodule

`endif
