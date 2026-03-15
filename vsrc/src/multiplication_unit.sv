`ifndef __MULTIPLICATION_UNIT_SV
`define __MULTIPLICATION_UNIT_SV

`ifdef VERILATOR
`include "include/common.sv"
`include "include/core_common.sv"
`endif

import common::*;
import core_common::*;

module multiplication_unit #(
  parameter u6 CYCLE = 4, 
  parameter int SEG = 64 / {26'b0, CYCLE}
) (
  /* Clock */
  input logic clk, rst,
  /* Input */
  input logic en, ack,
  input word_t op1, word_t op2,
  /* Output */
  output logic idle, done,
  output word_t res
);

u6 remain_cycles;
word_t accumulator;
word_t op1_reg, op2_reg;
logic done_reg;
assign res = accumulator;
assign done = done_reg;
assign idle = (remain_cycles == '0) && !done_reg; // done does not mean idle

always_ff @(posedge clk) begin
  if (rst) begin
    remain_cycles <= '0;
    accumulator <= '0;
    op1_reg <= '0;
    op2_reg <= '0;
    done_reg <= '0;
  end else if (ack) begin
    done_reg <= '0;
  end else if (remain_cycles != '0) begin // prioritize current calculation
    accumulator <= accumulator + op1_reg * op2_reg[SEG - 1 : 0];
    op1_reg <= op1_reg << SEG;
    op2_reg <= op2_reg >> SEG;
    remain_cycles <= remain_cycles - 1;
    if (remain_cycles == 1) done_reg <= 1'b1;
  end else if (en) begin
    accumulator <= op1 * op2[SEG - 1 : 0];
    op1_reg <= op1 << SEG;
    op2_reg <= op2 >> SEG;
    remain_cycles <= CYCLE - 1;
    done_reg <= '0;
  end else begin
    /* Do nothing. */
  end
end
  
endmodule

`endif