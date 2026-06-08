`ifndef BACKEND_EXEC_BUFFER_SV
`define BACKEND_EXEC_BUFFER_SV

`include "include/core/core_backend_pkg.sv"

module exec_buffer
  import core_backend_pkg::alu_exec_packet_t;
#(
    parameter type exec_packet_t = alu_exec_packet_t
) (
    input logic clk_i,
    input logic rst_i,

    input exec_packet_t packet_in_i,
    input logic valid_i,
    output logic ack_in_o,

    output exec_packet_t packet_out_o,
    output logic ready_o,
    input logic ack_i
);

  logic filled;
  assign ack_in_o = !filled | ack_i;
  assign ready_o = filled | valid_i;
  assign packet_out_o = filled ? packet_out_reg : packet_in_i;
  exec_packet_t packet_out_reg;

  always_ff @(posedge clk_i) begin : latch_logic
    if (rst_i) begin
      filled <= 1'b0;
    end else begin
      if (filled) begin
        if (ack_i) begin
          if (valid_i) packet_out_reg <= packet_in_i;
          else filled <= 1'b0;
        end
      end else begin
        if (valid_i && !ack_i) begin
          packet_out_reg <= packet_in_i;
          filled <= 1'b1;
        end
      end
    end
  end

endmodule

`endif
