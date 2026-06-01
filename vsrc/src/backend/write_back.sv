`ifndef BACKEND_WRITE_BACK_SV
`define BACKEND_WRITE_BACK_SV

`include "include/common.sv"
`include "include/core/core_conf_pkg.sv"
`include "include/core/core_common_pkg.sv"
`include "include/core/core_backend_pkg.sv"
`include "include/core/core_log_pkg.sv"

module write_back (
  input logic clk, rst,
  input logic completion_packet_valid,
  input core_backend_pkg::completion_packet_t completion_packet,
  output logic completion_packet_ack,
  output logic rob_complete_valid,
  output core_backend_pkg::completion_packet_t rob_completion_packet,
  output core_backend_pkg::preg_wreq_t preg_wreq
);

assign completion_packet_ack = 1'b1;
assign rob_complete_valid = completion_packet_valid;
assign rob_completion_packet = completion_packet_valid ? completion_packet : '0;
assign preg_wreq = '{
  en:   completion_packet_valid & completion_packet.dst_reg.wen,
  rd:   completion_packet.dst_reg.rd,
  data: completion_packet.dst_data
};

/* Log */
always_ff @(posedge clk) begin : log_driver
  core_log_pkg::file_log("write_back", $sformatf(
    "rst=%0b valid=%0b ack=%0b cp.dst_wen=%0b cp.dst=%0d cp.data=%016h cp.rob=%0d preg_wreq.en=%0b preg_wreq.rd=%0d preg_wreq.data=%016h rob_complete=%0b\n",
    rst, completion_packet_valid, completion_packet_ack,
    completion_packet.dst_reg.wen, completion_packet.dst_reg.rd,
    completion_packet.dst_data, completion_packet.reorder_buffer_idx,
    preg_wreq.en, preg_wreq.rd, preg_wreq.data, rob_complete_valid));
end
  
endmodule

`endif
