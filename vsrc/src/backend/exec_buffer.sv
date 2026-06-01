`ifndef __BACKEND_EXEC_BUFFER_SV
`define __BACKEND_EXEC_BUFFER_SV

`include "include/core/core_backend_pkg.sv"

module exec_buffer
import core_backend_pkg::alu_exec_packet_t;
#(
  parameter type exec_packet_t = alu_exec_packet_t
) (
  input logic clk, rst,

  input exec_packet_t packet_in,
  input logic valid,
  output logic ack_in,

  output exec_packet_t packet_out,
  output logic ready,
  input logic ack
);

logic filled;
assign ack_in = !filled | ack;
assign ready = filled | valid;
assign packet_out = filled ? packet_out_reg : packet_in;
exec_packet_t packet_out_reg;

always_ff @(posedge clk) begin : latch_logic
  if (rst) begin
    filled <= 1'b0;
  end else begin
    if (filled) begin
      if (ack) begin
        if (valid) packet_out_reg <= packet_in;
        else filled <= 1'b0;
      end
    end else begin
      if (valid && !ack) begin
        packet_out_reg <= packet_in;
        filled <= 1'b1;
      end
    end
  end
end
  
endmodule

`endif
