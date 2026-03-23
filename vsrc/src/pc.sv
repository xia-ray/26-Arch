`ifndef __PC_SV
`define __PC_SV

`ifdef VERILATOR
`include "include/common.sv"
`include "include/core_common.sv"
`endif

import common::*;
import core_common::*;

module pc (
  input logic clk, rst,
  output addr_t curr_pc,
  input addr_t next_pc,
  input logic stall
);

addr_t pc = PCINIT;
assign curr_pc = pc;
always_ff @(posedge clk) begin
  if (rst) pc <= PCINIT;
  else if (stall) pc <= pc;
  else pc <= next_pc;
end
  
endmodule

`endif