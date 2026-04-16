`ifndef __DIVISION_UNIT_SV
`define __DIVISION_UNIT_SV

`ifdef VERILATOR
`include "include/common.sv"
`include "include/common.sv"
`endif

import common::*;
import common::*;

module division_unit (
  /* Clock */
  input logic clk, rst,
  /* Input */
  input div_req_t req,
  /* Output */
  output div_resp_t resp
);

u128 divisor, dividend;
u7 counter;
word_t accumulator;

/* Process signed-ness. */
logic op1_neg, op2_neg;
word_t abs_op1, abs_op2;
logic quo_neg_reg;
logic rem_neg_reg;
always_comb begin
  op1_neg = req.signed_op && req.op1[63];
  op2_neg = req.signed_op && req.op2[63];
  abs_op1 = op1_neg ? (~req.op1 + 1'b1) : req.op1;
  abs_op2 = op2_neg ? (~req.op2 + 1'b1) : req.op2;
end
word_t raw_rem;
assign raw_rem = dividend[63:0];

always_ff @(posedge clk) begin: calculation
  resp.done <= (counter == '0) && !resp.idle;
  resp.quo <= quo_neg_reg ? (~accumulator + 1'b1) : accumulator;
  resp.rem <= rem_neg_reg ? (~raw_rem + 1'b1) : raw_rem;
  if (rst) begin
    divisor <= '0;
    dividend <= '0;
    counter <= '0;
    resp.idle <= 1'b1;
  end else if (req.ack) begin
    resp.idle <= 1'b1;
    accumulator <= '0;
  end else if (counter != '0) begin
    if (dividend >= divisor) begin
      dividend <= dividend - divisor;
      accumulator <= (accumulator << 1) | 64'b1;
    end else begin
      accumulator <= accumulator << 1;
    end
    divisor <= divisor >> 1;
    counter <= counter - 1;
  end else if (req.en) begin
    dividend    <= {64'b0, abs_op1};
    divisor     <= {1'b0, abs_op2, 63'b0}; 
    accumulator <= '0;
    counter     <= 7'd64;
    resp.idle        <= 1'b0;
    quo_neg_reg <= (req.op2 != 0) && (op1_neg ^ op2_neg);
    rem_neg_reg <= op1_neg;
  end  
end

endmodule

`endif