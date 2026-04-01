`ifndef __EXECUTION_UNIT_SV
`define __EXECUTION_UNIT_SV

`ifdef verilator
`include "include/common.sv"
`include "include/core_common.sv"
`endif

import common::*;
import core_common::*;

module execution_unit (
  /* Synchronized Signal */
  input logic clk, rst,
  /* Input */
  input ex_in_t in,
  /* Register File Read */
  output rrbus_req_t rbus_req,
  input rrbus_resp_t rbus_resp,
  /* CSR File Read */
  output csrrbus_req_t csrbus_req,
  input csrrbus_resp_t csrbus_resp,
  /* Forwarding */
  input fwd_t fwd1, fwd2,
  /* Stall */
  output logic stall,
  /* Branch */
  output br_req_t br_req,
  /* Outputs */
  output ex_out_t out,
  output logic except
);

word_t data1, data2;
word_t rdata1, rdata2, csrdata;
data_resolve_unit dru_inst(
  .rs1(in.rs1),
  .rs2(in.rs2),
  .pc(in.pc),
  .imm(in.imm),
  .use_pc(in.ex_op.use_pc),
  .use_imm(in.ex_op.use_imm),
  .use_csr(in.ex_op.use_csr),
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

word_t op1, op2;
logic mul_en, mul_ack, mul_idle, mul_done;
word_t mul_res;
logic div_en, div_ack, div_signed_op, div_idle, div_done;
word_t div_quo, div_rem;
word_t alu_res;
logic alu_done, alu_except;
alu alu_inst(
  .data1 (data1),
  .data2(data2),
  .op(in.ex_op.alu_op),
  .op1 (op1),
  .op2 (op2),
  .mul_en(mul_en),
  .mul_ack(mul_ack),
  .mul_idle(mul_idle),
  .mul_done(mul_done),
  .mul_res(mul_res),
  .div_en(div_en),
  .div_ack(div_ack),
  .div_signed_op(div_signed_op),
  .div_idle(div_idle),
  .div_done(div_done),
  .div_quo(div_quo),
  .div_rem(div_rem),
  .done(alu_done),
  .except(alu_except),
  .res(alu_res)
);

multiplication_unit mul_inst(
  .clk(clk),
  .rst(rst),
  .en(mul_en),
  .ack(mul_ack),
  .idle(mul_idle),
  .op1(op1),
  .op2(op2),
  .done(mul_done),
  .res(mul_res)
);

division_unit div_inst(
  .clk(clk),
  .rst(rst),
  .en(div_en),
  .ack(div_ack),
  .signed_op(div_signed_op),
  .op1(op1),
  .op2(op2),
  .idle(div_idle),
  .done(div_done),
  .quo(div_quo),
  .rem(div_rem)
);

always_comb begin : branch_request_driver
  br_req.dst = alu_res & ~1;
  br_req.rdata1 = rdata1;
  br_req.rdata2 = rdata2;
  br_req.op = in.ex_op.br_op;
end

always_comb begin : output_driver
  stall = !alu_done;
  out = EXDEFAULT;
  except = alu_except;
  if (!stall & !except) begin
    /* Pass on from in. */
    out.ls_op = in.ls_op;
    out.wb_op = in.wb_op;
    out.instr = in.instr;
    out.pc = in.pc;
    out.trap = in.trap;

    /* Results */
    out.ls_addr = alu_res;
    out.wb_data_rf = in.ex_op.use_csr ? csrdata : alu_res;
    out.wb_data_csr = alu_res;
    out.ls_data = rdata2;
    out.skip = (in.ls_op.ls_type != LS_NONE) && (alu_res[31] == 0);
    if (in.ex_op.br_op == BR_JUMP)
        out.wb_data_rf = in.pc + 4;
  end
end

endmodule

`endif
