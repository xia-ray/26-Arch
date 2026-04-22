`ifndef __PIPELINE_REG_SV
`define __PIPELINE_REG_SV

`ifdef VERILATOR
`include "include/common.sv"
`include "include/core.sv"
`endif

import common::*;
import core_pkg::*;

module pipeline_register #(
  /* Data Type */
  parameter type T = logic,
  /* Default Value */
  parameter T DEFAULT = '0 
)(
  input logic clk,
  input logic rst,
  input logic flush,
  input logic suppress,
  input logic stall,
  /* Instruction State */
  input  instr_state_t state_in,
  output instr_state_t state_out,
  /* Data IO */
  input T din,
  output T dout
);
  /* Physical Registers */
  T data = DEFAULT;
  instr_state_t state = '0;
  assign dout = data;
  assign state_out = state;
  always_ff @(posedge clk) begin
    if (rst) begin
      data <= DEFAULT;
      state <= '0;
    end else if (flush) begin
      state <= '0;
    end else if (suppress) begin
      state.suppress <= 1'b1;
    end else if (stall) begin
      /* Do nothing. */
    end else begin
      data <= din;
      state <= state_in;
    end
  end

endmodule

`endif