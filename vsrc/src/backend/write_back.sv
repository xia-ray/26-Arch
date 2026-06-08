`ifndef BACKEND_WRITE_BACK_SV
`define BACKEND_WRITE_BACK_SV

`include "include/common.sv"
`include "include/core/core_conf_pkg.sv"
`include "include/core/core_common_pkg.sv"
`include "include/core/core_backend_pkg.sv"
`include "include/core/core_log_pkg.sv"

module write_back (
    input logic clk_i,
    input logic rst_i,
    input logic completion_packet_valid_i,
    input core_backend_pkg::completion_packet_t completion_packet_i,
    output logic completion_packet_ack_o,
    output logic rob_complete_valid_o,
    output core_backend_pkg::completion_packet_t rob_completion_packet_o,
    output core_backend_pkg::preg_wreq_t preg_wreq_o
);

  assign completion_packet_ack_o = 1'b1;
  assign rob_complete_valid_o = completion_packet_valid_i;
  assign rob_completion_packet_o = completion_packet_valid_i ?
      completion_packet_i : '0;
  assign preg_wreq_o = '{
          en: completion_packet_valid_i & completion_packet_i.dst_reg.wen,
          rd: completion_packet_i.dst_reg.rd,
          data: completion_packet_i.dst_data
      };

  /* Log */
  always_ff @(posedge clk_i) begin : log_driver
    core_log_pkg::file_log("write_back", $sformatf(
                           "rst_i=%0b valid=%0b ack=%0b cp.dst_wen=%0b cp.dst=%0d cp.data=%016h cp.rob=%0d preg_wreq_o.en=%0b preg_wreq_o.rd=%0d preg_wreq_o.data=%016h rob_complete=%0b\n",
                           rst_i,
                           completion_packet_valid_i,
                           completion_packet_ack_o,
                           completion_packet_i.dst_reg.wen,
                           completion_packet_i.dst_reg.rd,
                           completion_packet_i.dst_data,
                           completion_packet_i.reorder_buffer_idx,
                           preg_wreq_o.en,
                           preg_wreq_o.rd,
                           preg_wreq_o.data,
                           rob_complete_valid_o
                           ));
  end

endmodule

`endif
