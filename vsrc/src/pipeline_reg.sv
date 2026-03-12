`ifndef __PIPELINE_REG_SV
`define __PIPELINE_REG_SV

`ifdef VERILATOR
`include "include/common.sv"
`include "include/impl_common.sv"
`endif

import common::*;

module pipeline_reg (
  input logic clk,
  input logic rst,
  /* HZU Control Signals */
  input logic flush,   // 1 = Inject a bubble (NOP)
  input logic stall,   // 1 = Freeze the register
  /* Data IO */
  input T din,
  input logic ein,
  output T dout,
  output logic eout
);
  /* Physical Registers */
  T reg_data = FLUSH_VAL;
  logic except = 1'b0;

  assign dout = reg_data;
  assign eout = except;
  always_ff @(posedge clk) begin
    if (rst) begin
      reg_data <= FLUSH_VAL;
      except <= 1'b0;
    end else if (flush) begin
      reg_data <= FLUSH_VAL;
      except <= 1'b0;
    end else if (stall) begin
      /* Do nothing. */
    end else begin
      reg_data <= din;
      except <= ein;
    end
  end

endmodule

`endif

