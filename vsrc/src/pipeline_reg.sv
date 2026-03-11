`ifndef __PIPELINE_REG_SV
`define __PIPELINE_REG_SV

module pipeline_register #(
  /* Data Type */
  parameter type T = logic,
  /* Default Value */
  parameter T FLUSH_VAL = '0 
)(
  input logic clk,
  input logic rst,
  /* HZU Control Signals */
  input logic flush,   // 1 = Inject a bubble (NOP)
  input logic stall,   // 1 = Freeze the register
  /* Data IO */
  input T din,
  output T dout
);
  /* Physical Registers */
  T reg_data;
  assign dout = reg_data;
  always_ff @(posedge clk) begin
    if (rst) begin
      reg_data <= FLUSH_VAL;
    end else if (flush) begin
      reg_data <= FLUSH_VAL;
    end else if (stall) begin
      /* Do nothing. */
    end else begin
      reg_data <= din;
    end
  end

endmodule

`endif