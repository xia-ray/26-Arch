`ifndef __MULTIPLICATION_UNIT_SV
`define __MULTIPLICATION_UNIT_SV

`ifdef VERILATOR
`include "include/common.sv"
`include "include/core.sv"
`endif

import common::*;
import core_pkg::*;

module multiplication_unit #(
  parameter u6 CYCLE = 4, 
  parameter int SEG = 64 / {26'b0, CYCLE}
) (
  /* Clock */
  input logic clk, rst,
  /* Input */
  input mul_req_t req,
  /* Output */
  output mul_resp_t resp
);

u6 remain_cycles;
word_t op1_reg, op2_reg;

always_ff @(posedge clk) begin
  resp.idle <= (remain_cycles == '0) && !resp.done; // done does not mean idle
  if (rst) begin
    remain_cycles <= '0;
    resp.res <= '0;
    op1_reg <= '0;
    op2_reg <= '0;
    resp.done <= '0;
  end else if (req.ack) begin
    resp.done <= '0;
  end else if (remain_cycles != '0) begin // prioritize current calculation
    resp.res <= resp.res + op1_reg * op2_reg[SEG - 1 : 0];
    op1_reg <= op1_reg << SEG;
    op2_reg <= op2_reg >> SEG;
    remain_cycles <= remain_cycles - 1;
    if (remain_cycles == 1) resp.done <= 1'b1;
  end else if (req.en) begin
    resp.res <= req.op1 * req.op2[SEG - 1 : 0];
    op1_reg <= req.op1 << SEG;
    op2_reg <= req.op2 >> SEG;
    remain_cycles <= CYCLE - 1;
    resp.done <= '0;
  end else begin
    /* Do nothing. */
  end
end
  
endmodule

`endif