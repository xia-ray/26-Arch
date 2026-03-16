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
  /* Forwarding */
  input fwd_t fwd_ls, fwd_wb,
  /* Branch */
  output logic branch,
  output word_t branch_dst,
  /* Freeze */
  output logic freeze,
  /* Outputs */
  output ex_out_t out,
  output logic except
);

word_t data1, data2;
data_resolve_unit dru_inst(
  .rs1(in.rs1),
  .rs2(in.rs2),
  .imm(in.imm),
  .rbus_req(rbus_req),
  .rbus_resp(rbus_resp),
  .fwd_ls(fwd_ls),
  .fwd_wb(fwd_wb),
  .data1(data1),
  .data2(data2)
);

word_t op1, op2;
word_t alu_res;
alu alu_inst(
  .data1 (data1),
  .data2(data2),
  .op1 (op1),
  .op2 (op2),
  .alu_op(in.alu_op),
  .word_op(in.word_op),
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
  .freeze(freeze),
  .res(alu_res)
);
   
logic mul_en;
logic mul_ack;
logic mul_idle;
logic mul_done;
word_t mul_res;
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

logic div_en, div_ack, div_signed_op, div_idle, div_done;
word_t div_quo, div_rem;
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

always_comb begin : branch_driver
  branch = 1'b0;
  branch_dst = 64'b0;
end

always_comb begin : output_driver
  out = EXDEFAULT;
  except = 1'b0;
  if (!freeze) begin
    /* Pass on from in. */
    out.wmem = in.wmem;
    out.lmem = in.lmem;
    out.wreg = in.wreg;
    out.rd = in.rd;
    out.instr = in.instr;
    out.pc = in.pc;
    out.trap = in.trap;
    out.wen = in.wen;

    out.data = alu_res;
    out.mem_data = '0;
    out.mem_size = '0;
    if (in.wreg) out.wdest = {3'b0, in.rd};
    else if (in.wmem) out.wdest = alu_res[7:0];
    else out.wdest = '0;
    if (in.wreg) out.wdata = alu_res;
    else if (in.wmem) out.wdata = op2;
  end
end


endmodule

`endif
