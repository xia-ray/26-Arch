`ifndef __PIPELINE_REG_SV
`define __PIPELINE_REG_SV

module pipeline_register #(
  /* Data Type */
  parameter type T = logic,
  /* Default Value */
  parameter T DEFAULT = '0 
)(
  input logic clk,
  input logic rst,
  input logic flush,
  input logic freeze,
  /* Data IO */
  input T din,
  input logic ein,
  output T dout,
  output logic eout
);
  /* Physical Registers */
  T data;
  logic except;
  assign dout = data;
  assign eout = except;
  always_ff @(posedge clk) begin
    if (rst) begin
      data <= DEFAULT;
      except <= 1'b0;
    end else if (flush) begin
      data <= DEFAULT;
      except <= 1'b0;
    end else if (freeze) begin
      /* Do nothing. */
    end else begin
      data <= din;
      except <= ein;
    end
  end

endmodule

`endif