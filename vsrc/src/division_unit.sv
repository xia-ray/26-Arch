`ifndef __DIVISION_UNIT_SV
`define __DIVISION_UNIT_SV

`ifdef VERILATOR
`include "include/common.sv"
`include "include/core_common.sv"
`endif

import common::*;
import core_common::*;

module division_unit (
  /* Clock */
  input logic clk, rst,
  /* Input */
  input logic en, ack,
  input logic sgn,
  input word_t op1, op2,
  /* Output */
  output logic idle, done,
  output word_t quo, rem
);

u128 divisor, dividend;
u7 counter;
word_t accumulator;
assign done = (counter == '0) && !idle;

/* Process signed-ness. */
logic op1_is_neg, op2_is_neg;
word_t abs_op1, abs_op2;
always_comb begin
  op1_is_neg = sgn && op1[63];
  op2_is_neg = sgn && op2[63];
  abs_op1 = op1_is_neg ? (~op1 + 1'b1) : op1;
  abs_op2 = op2_is_neg ? (~op2 + 1'b1) : op2;
end
word_t raw_rem;
assign raw_rem = dividend[63:0];
assign rem = op1_is_neg ? (~raw_rem + 1'b1) : raw_rem;
assign quo = (op2 == '0) ? '1 : 
             (op1_is_neg ^ op2_is_neg) ? (~accumulator + 1'b1) : accumulator;

always_ff @(posedge clk) begin: calculation
  if (rst) begin
    divisor <= '0;
    dividend <= '0;
    counter <= '0;
    idle <= 1'b1;
  end else if (ack) begin
    idle <= 1'b1;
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
  end else if (en) begin
    dividend    <= {63'b0, abs_op1, 1'b0};
    divisor     <= {1'b0, abs_op2, 63'b0}; 
    accumulator <= '0;
    counter     <= 7'd64;
    idle        <= 1'b0;
  end  
end

endmodule

`endif