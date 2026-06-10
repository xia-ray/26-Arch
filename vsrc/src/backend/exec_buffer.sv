`ifndef BACKEND_EXEC_BUFFER_SV
`define BACKEND_EXEC_BUFFER_SV

`include "include/core/core_backend_pkg.sv"
`include "src/uni_com.sv"

module exec_buffer
  import core_backend_pkg::alu_exec_packet_t;
#(
    parameter type exec_packet_t = alu_exec_packet_t
) (
    input logic clk_i,
    input logic rst_i,

    uni_com.dst packet_in_i,
    uni_com.src packet_out_o
);

  logic filled;
  exec_packet_t packet_in;
  exec_packet_t packet_out;
  exec_packet_t packet_out_reg;

  assign packet_in = exec_packet_t'(packet_in_i.data);
  assign packet_out = filled ? packet_out_reg : packet_in;
  assign packet_in_i.ack = !filled | packet_out_o.ack;
  assign packet_out_o.valid = filled | packet_in_i.valid;
  assign packet_out_o.data = packet_out;

  always_ff @(posedge clk_i) begin : latch_logic
    if (rst_i) begin
      filled <= 1'b0;
    end else begin
      if (filled) begin
        if (packet_out_o.ack) begin
          if (packet_in_i.valid) packet_out_reg <= packet_in;
          else filled <= 1'b0;
        end
      end else begin
        if (packet_in_i.valid && !packet_out_o.ack) begin
          packet_out_reg <= packet_in;
          filled <= 1'b1;
        end
      end
    end
  end

endmodule

`endif
