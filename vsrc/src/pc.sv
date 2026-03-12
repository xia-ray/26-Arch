`ifndef __PC_SV
`define __PC_SV

`ifdef VERILATOR
`include "include/common.sv"
`include "include/impl_common.sv"
`endif

import common::*;

module pc (
  input logic clk, rst,
  output addr_t curr_pc,
  input addr_t next_pc
);

addr_t pc = PCINIT;
assign curr_pc = pc;
always_ff @(posedge clk) begin
  if (rst) pc <= PCINIT;
  else pc <= next_pc;
end
  
endmodule

`endif