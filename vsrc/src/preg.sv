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
  input logic stall,
  /* Data IO */
  input T din,
  output T dout
);
  /* Physical Registers */
  T data = DEFAULT;
  assign dout = data;
  always_ff @(posedge clk) begin
    if (rst) begin
      data <= DEFAULT;
    end else if (flush) begin
      data <= DEFAULT;
    end else if (stall) begin
      /* Do nothing. */
    end else begin
      data <= din;
    end
  end

endmodule

`endif